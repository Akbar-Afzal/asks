// Paper Step 12: roles, permissions and the Audit Trail.
// The pure parts (permission sets, PBKDF2 PIN hashing) and the services on
// the real schema (several people per shop, switched off, wrong-PIN lock,
// staff changes, reversal, audit rows). Desktop SQLite, no phone needed:
//   flutter test test/step_12_roles_test.dart

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/session/session.dart';
import 'package:asks/features/audit/models/audit_entry.dart';
import 'package:asks/features/audit/services/audit_service.dart';
import 'package:asks/features/auth/models/permissions.dart';
import 'package:asks/features/auth/models/user_model.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/auth/services/pin_hasher.dart';
import 'package:asks/features/closing/services/closing_service.dart';
import 'package:asks/features/closing/services/day_lock.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';
import 'package:asks/features/payments/services/cash_service.dart';
import 'package:asks/features/payments/services/payment_service.dart';
import 'package:asks/features/staff/services/staff_service.dart';
import 'package:asks/features/transactions/models/sale_item_input.dart';
import 'package:asks/features/transactions/services/reversal_service.dart';
import 'package:asks/features/transactions/services/sale_service.dart';

String _hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

// SHA-256 of '5555': how PINs were stored before Step 12.
const _legacy5555 =
    'c1f330d0aff31c1c87403f1e4347bcc21aff7c179908723535f2b31723702525';

void main() {
  group('pure', () {
    test('role defaults (paper section 8)', () {
      expect(Permission.defaultsFor('owner'), Permission.labels.keys.toSet());
      expect(Permission.defaultsFor('shopkeeper'), {
        Permission.sales,
        Permission.khata,
        Permission.payments,
        Permission.inventory,
        Permission.suppliers,
        Permission.dukaanBand,
      });
      expect(Permission.defaultsFor('staff'), {Permission.sales});
      // Credit override is a tick the Owner gives (paper 7.2).
      expect(Permission.defaultsFor('shopkeeper'),
          isNot(contains(Permission.creditOverride)));
    });

    test('stored permissions: NULL = defaults, unknown dropped, owner = all',
        () {
      expect(Permission.parse(null, 'staff'), {Permission.sales});
      expect(Permission.parse('khata, nonsense,reports', 'staff'),
          {Permission.khata, Permission.reports});
      expect(Permission.parse('', 'staff'), isEmpty);
      expect(Permission.parse('', 'owner'), Permission.labels.keys.toSet());
      expect(Permission.serialize({Permission.reports, Permission.sales}),
          'sales,reports');
      final u = UserModel(
          userId: 'u', shopId: 's', name: 'B', pinHash: 'x', role: 'staff');
      expect(u.can(Permission.sales), isTrue);
      expect(u.can(Permission.khata), isFalse);
      expect(u.toMap()['permissions'], 'sales');
    });

    test('PBKDF2-HMAC-SHA256 known answers (RFC 7914 / RFC 6070 style)', () {
      final p = utf8.encode('password');
      final s = utf8.encode('salt');
      expect(_hex(PinHasher.pbkdf2(p, s, 1, 32)),
          '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b');
      expect(_hex(PinHasher.pbkdf2(p, s, 2, 32)),
          'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43');
    });

    test('hash: salted, verifies, old SHA-256 still verifies', () {
      final a = PinHasher.hash('1234');
      final b = PinHasher.hash('1234');
      expect(a, startsWith('pbkdf2\$${PinHasher.iterations}\$'));
      expect(a, isNot(b), reason: 'random salt per person');
      expect(PinHasher.verify('1234', a), isTrue);
      expect(PinHasher.verify('1235', a), isFalse);
      expect(PinHasher.isLegacy(_legacy5555), isTrue);
      expect(PinHasher.verify('5555', _legacy5555), isTrue);
      expect(PinHasher.verify('5556', _legacy5555), isFalse);
      expect(PinHasher.verify('1234', 'pbkdf2\$x\$00\$00'), isFalse);
    });

    test('audit action labels', () {
      expect(AuditAction.label('transaction_reversal'), 'Transaction reversed');
      expect(AuditAction.label('something_new'), 'something_new');
    });
  });

  group('services', () {
    late String shopId;
    late UserModel owner;
    late String aslamId;
    late String sugarId;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await databaseFactory.setDatabasesPath(
          Directory.systemTemp.createTempSync('asks_step12_').path);
      await databaseFactory
          .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
      final shop = await AuthService().registerShop(
          shopName: 'Ali Kiryana',
          ownerName: 'Ali',
          language: 'roman_ur',
          pin: '1234');
      shopId = shop.shopId;
      owner =
          (await AuthService().login(shopName: 'Ali Kiryana', pin: '1234'))!;
      Session.current = owner;
      sugarId = await InventoryService().addProduct(
          name: 'Sugar', unit: 'kg', pricePaisa: 13000, openingStock: 20);
      aslamId = await CustomerService()
          .addCustomer(name: 'Aslam', creditLimitPaisa: 500000);
    });

    setUp(AuthService.resetAttempts);

    Future<Map<String, Object?>> one(String sql, [List<Object?>? args]) async {
      final db = await DbHelper.instance.database;
      return (await db.rawQuery(sql, args)).first;
    }

    test('new PINs are PBKDF2; an old SHA-256 PIN logs in and is upgraded',
        () async {
      final o =
          await one('SELECT pin_hash FROM user WHERE role = ?', ['owner']);
      expect(o['pin_hash'], startsWith('pbkdf2\$'));

      final db = await DbHelper.instance.database;
      await db.insert('user', {
        'user_id': 'old-1',
        'shop_id': shopId,
        'name': 'Old',
        'pin_hash': _legacy5555,
        'role': 'staff',
      });
      final old =
          await AuthService().login(shopName: 'ali kiryana', pin: '5555');
      expect(old?.userId, 'old-1');
      expect(old?.permissions, {Permission.sales}, reason: 'NULL = defaults');
      final row =
          await one('SELECT pin_hash FROM user WHERE user_id = ?', ['old-1']);
      expect(row['pin_hash'], startsWith('pbkdf2\$'));
      expect(PinHasher.verify('5555', row['pin_hash'] as String), isTrue);
      await db.delete('user', where: 'user_id = ?', whereArgs: ['old-1']);
    });

    test('Owner adds Staff with own PIN; PIN must be unique; audited',
        () async {
      final staff = StaffService();
      final id =
          await staff.add(by: owner, name: 'Bilal', role: 'staff', pin: '5555');
      await expectLater(
          staff.add(by: owner, name: 'Zaid', role: 'staff', pin: '1234'),
          throwsA(isA<StaffException>()),
          reason: "the Owner's PIN");
      await expectLater(
          staff.add(by: owner, name: 'Zaid', role: 'staff', pin: '55'),
          throwsA(isA<StaffException>()));
      await expectLater(
          staff.add(by: owner, name: 'Zaid', role: 'owner', pin: '7777'),
          throwsA(isA<StaffException>()));

      final bilal =
          (await AuthService().login(shopName: 'Ali Kiryana', pin: '5555'))!;
      expect(bilal.userId, id);
      expect(bilal.role, 'staff');
      expect(bilal.permissions, {Permission.sales});
      await expectLater(
          staff.add(by: bilal, name: 'Zaid', role: 'staff', pin: '7777'),
          throwsA(isA<StaffException>()),
          reason: 'only the Owner');

      final a = await one("SELECT user_id, entity_id, reason FROM audit_log "
          "WHERE action = 'permission_change' ORDER BY rowid DESC LIMIT 1");
      expect(a['user_id'], owner.userId);
      expect(a['entity_id'], id);
      expect(a['reason'], 'Added Bilal as Staff: Sales');
    });

    test('permissions change, switch off / on, new PIN; owner untouchable',
        () async {
      final staff = StaffService();
      final bilal =
          (await AuthService().login(shopName: 'Ali Kiryana', pin: '5555'))!;
      await staff.setPermissions(
          by: owner,
          userId: bilal.userId,
          permissions: {Permission.sales, Permission.khata});
      expect((await AuthService().userWithPin('5555'))!.permissions,
          {Permission.sales, Permission.khata});
      final a = await one(
          "SELECT reason FROM audit_log WHERE action = 'permission_change' "
          'ORDER BY rowid DESC LIMIT 1');
      expect(a['reason'], 'Bilal: allowed Khata');

      await expectLater(
          staff.setPermissions(
              by: owner, userId: owner.userId, permissions: const {}),
          throwsA(isA<StaffException>()));

      await staff.switchOff(by: owner, userId: bilal.userId);
      expect(await AuthService().login(shopName: 'Ali Kiryana', pin: '5555'),
          isNull,
          reason: 'switched off cannot log in');
      await expectLater(
          staff.switchOn(by: owner, userId: bilal.userId, pin: '1234'),
          throwsA(isA<StaffException>()),
          reason: 'PIN in use');
      await staff.switchOn(by: owner, userId: bilal.userId, pin: '6666');
      expect(
          (await AuthService().login(shopName: 'Ali Kiryana', pin: '6666'))
              ?.userId,
          bilal.userId);

      await staff.resetPin(by: owner, userId: bilal.userId, pin: '5555');
      expect(await AuthService().userWithPin('6666'), isNull);
      expect((await AuthService().userWithPin('5555'))?.userId, bilal.userId);
      final r =
          await one("SELECT reason FROM audit_log WHERE action = 'pin_reset'");
      expect(r['reason'], 'New PIN for Bilal');
    });

    test('override needs the permission; reopen needs the Owner', () async {
      final auth = AuthService();
      expect(await auth.authorizeCreditOverride('5555'), isNull);
      expect(await auth.authorizeOwner('5555'), isNull);
      final bilal = (await auth.userWithPin('5555'))!;
      await StaffService().setPermissions(
          by: owner,
          userId: bilal.userId,
          permissions: {...bilal.permissions, Permission.creditOverride});
      expect(
          (await auth.authorizeCreditOverride('5555'))?.userId, bilal.userId);
      expect(await auth.authorizeOwner('5555'), isNull);
      expect((await auth.authorizeOwner('1234'))?.userId, owner.userId);
    });

    test('5 wrong PINs lock the login for 30 s', () async {
      final auth = AuthService();
      for (var i = 0; i < AuthService.maxWrongPins; i++) {
        expect(await auth.login(shopName: 'Ali Kiryana', pin: '0000'), isNull);
      }
      await expectLater(auth.login(shopName: 'Ali Kiryana', pin: '1234'),
          throwsA(isA<LoginLockedException>()),
          reason: 'even the right PIN waits');
      AuthService.resetAttempts();
      expect(await auth.login(shopName: 'Ali Kiryana', pin: '1234'), isNotNull);
    });

    test('limit change, stock adjustment and opening-cash fix are audited',
        () async {
      await CustomerService()
          .updateCreditLimit(customerId: aslamId, creditLimitPaisa: 300000);
      await CustomerService()
          .updateCreditLimit(customerId: aslamId, creditLimitPaisa: 300000);
      final db = await DbHelper.instance.database;
      final limits = await db.rawQuery(
          "SELECT user_id, reason FROM audit_log WHERE action = 'credit_limit_change'");
      expect(limits, hasLength(1), reason: 'no change = no row');
      expect(limits.first['user_id'], owner.userId);
      expect(limits.first['reason'], 'Aslam: Rs. 5,000 -> Rs. 3,000');

      await InventoryService().stockIn(productId: sugarId, quantity: 5);
      await InventoryService().reduceStock(
          productId: sugarId, quantity: 2, reason: 'damaged', note: 'wet');
      final stock = await db.rawQuery(
          "SELECT reason FROM audit_log WHERE action = 'stock_adjustment'");
      expect(stock.map((r) => r['reason']), ['Sugar damaged -2 | wet'],
          reason: 'stock in is not an adjustment');

      await CashService().setOpeningCash(50000);
      await CashService().setOpeningCash(60000);
      final cash = await one(
          "SELECT reason FROM audit_log WHERE action = 'opening_cash_change'");
      expect(cash['reason'], 'Rs. 500 -> Rs. 600');
    });

    test('reversal: sale with cash + Udhaar, then a payment', () async {
      Future<int> balance() async => ((await one(
              'SELECT current_balance b FROM customer WHERE customer_id = ?',
              [aslamId]))['b'] as num)
          .toInt();
      Future<double> stock() async => ((await one(
              'SELECT stock_quantity q FROM product WHERE product_id = ?',
              [sugarId]))['q'] as num)
          .toDouble();
      Future<int> expectedCash() async =>
          (await CashService().today()).expectedPaisa;

      final stockBefore = await stock();
      final cashBefore = await expectedCash();
      final saleId = await SaleService().saveSale(
        shopId: shopId,
        userId: owner.userId,
        customerName: 'Aslam',
        items: const [
          SaleItemInput(
              name: 'Sugar', quantity: 4, unit: 'kg', unitPricePaisa: 13000)
        ],
        payments: const {'cash': 22000, 'easypaisa': 10000, 'udhaar': 20000},
      );
      expect(await balance(), 20000);
      expect(await stock(), stockBefore - 4);
      expect(await expectedCash(), cashBefore + 22000);

      final bilal = (await AuthService().userWithPin('5555'))!;
      await expectLater(
          ReversalService()
              .reverse(transactionId: saleId, owner: bilal, reason: 'x'),
          throwsA(isA<ReversalException>()));
      await expectLater(
          ReversalService()
              .reverse(transactionId: saleId, owner: owner, reason: '  '),
          throwsA(isA<ReversalException>()));

      await ReversalService().reverse(
          transactionId: saleId, owner: owner, reason: 'Wrong customer');
      expect(await balance(), 0);
      expect(await stock(), stockBefore);
      expect(await expectedCash(), cashBefore);
      final t = await one(
          'SELECT status FROM "transaction" WHERE transaction_id = ?',
          [saleId]);
      expect(t['status'], 'reversed', reason: 'never deleted');
      final a = await one("SELECT user_id, entity_id, reason FROM audit_log "
          "WHERE action = 'transaction_reversal'");
      expect(a['user_id'], owner.userId);
      expect(a['entity_id'], saleId);
      expect(
          a['reason'],
          'Wrong customer | Sale Rs. 520 (Aslam) | '
          'give back outside the app: easypaisa Rs. 100');
      await expectLater(
          ReversalService()
              .reverse(transactionId: saleId, owner: owner, reason: 'again'),
          throwsA(isA<ReversalException>()));
      final today = (await PaymentService().todayOverview()).entries;
      expect(today.where((e) => e.transactionId == saleId), isEmpty);

      // A cash Udhaar payment back on the balance.
      await SaleService().saveSale(
        shopId: shopId,
        userId: owner.userId,
        customerName: 'Aslam',
        items: const [
          SaleItemInput(
              name: 'Sugar', quantity: 1, unit: 'kg', unitPricePaisa: 13000)
        ],
        payments: const {'udhaar': 13000},
      );
      final payId = await PaymentService().recordCustomerPayment(
          customerId: aslamId,
          amountPaisa: 5000,
          method: 'cash',
          userId: owner.userId);
      expect(await balance(), 8000);
      final cashMid = await expectedCash();
      await ReversalService()
          .reverse(transactionId: payId, owner: owner, reason: 'Counted twice');
      expect(await balance(), 13000);
      expect(await expectedCash(), cashMid - 5000);
    });

    test('Audit Trail list: newest first, names, filter', () async {
      final all = await AuditService().list();
      expect(all.first.action, AuditAction.transactionReversal);
      expect(all.first.userName, 'Ali');
      expect(
          all.map((e) => e.action).toSet(),
          containsAll([
            AuditAction.permissionChange,
            AuditAction.pinReset,
            AuditAction.creditLimitChange,
            AuditAction.stockAdjustment,
            AuditAction.openingCashChange,
            AuditAction.transactionReversal,
          ]));
      final only = await AuditService().list(action: AuditAction.pinReset);
      expect(only.map((e) => e.action).toSet(), {AuditAction.pinReset});
      expect(only.first.time.difference(DateTime.now()).inMinutes.abs(),
          lessThan(5),
          reason: 'UTC stored, shown in local time');
    });

    test('closed day: no reversal', () async {
      final sale = await SaleService().saveSale(
        shopId: shopId,
        userId: owner.userId,
        items: const [
          SaleItemInput(
              name: 'Sugar', quantity: 1, unit: 'kg', unitPricePaisa: 13000)
        ],
        payments: const {'cash': 13000},
      );
      await ClosingService().closeToday(
          actualCashPaisa: (await CashService().today()).expectedPaisa);
      await expectLater(
          ReversalService()
              .reverse(transactionId: sale, owner: owner, reason: 'late'),
          throwsA(isA<DayClosedException>()));
      final t = await one(
          'SELECT status FROM "transaction" WHERE transaction_id = ?', [sale]);
      expect(t['status'], 'active');
    });
  });
}
