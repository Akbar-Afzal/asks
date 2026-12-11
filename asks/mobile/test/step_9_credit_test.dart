// Paper Step 9: credit engine. The pure rule (limit, warning, block,
// explanation) and the services on the real schema (block in SaleService,
// override written to AUDIT_LOG in the same database transaction, who may
// override). Desktop SQLite, no phone needed:
//   flutter test test/step_9_credit_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/features/ai/nlu/summary.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/customers/models/credit_check.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/transactions/models/sale_item_input.dart';
import 'package:asks/features/transactions/services/sale_service.dart';

CreditCheck _c(int balance, int limit, int udhaar, {bool known = true}) =>
    CreditCheck(
      customerName: 'Aslam',
      knownCustomer: known,
      balancePaisa: balance * 100,
      limitPaisa: limit * 100,
      newUdhaarPaisa: udhaar * 100,
    );

void main() {
  group('credit rule (paper 7.2)', () {
    test('within limit, below half -> allowed', () {
      expect(_c(0, 2000, 300).decision, CreditDecision.allowed);
      expect(_c(500, 2000, 499).decision, CreditDecision.allowed);
    });

    test('half the limit up to the limit -> warning, still allowed', () {
      expect(_c(500, 2000, 500).decision, CreditDecision.warning);
      expect(_c(1200, 2000, 800).decision, CreditDecision.warning,
          reason: 'exactly at the limit is within it');
      expect(_c(1200, 2000, 800).isBlocked, isFalse);
    });

    test('above the limit -> blocked, with how much over', () {
      final c = _c(1200, 2000, 900);
      expect(c.decision, CreditDecision.blocked);
      expect(c.newBalancePaisa, 210000);
      expect(c.overByPaisa, 10000);
      expect(_c(2000, 2000, 1).isBlocked, isTrue,
          reason: 'limit reached: any new Udhaar is blocked');
    });

    test('no limit set -> allowed with a note', () {
      expect(_c(5000, 0, 900).decision, CreditDecision.noLimit);
      expect(_c(0, 0, 300, known: false).explanation, contains('is new'));
    });

    test('explanation (paper contribution 3)', () {
      expect(
          _c(1200, 2000, 900).explanation,
          'Blocked: Aslam owes Rs. 1,200 + Rs. 900 = Rs. 2,100. '
          'That is Rs. 100 over the Rs. 2,000 limit. '
          'New Udhaar needs an Owner / Shopkeeper override.');
      expect(_c(1200, 2000, 300).explanation, contains('75% of the Rs. 2,000'));
    });

    test('spoken warning / block in the shop language', () {
      expect(creditSentence(_c(1200, 2000, 900), 'roman_ur'),
          contains('limit se 100 rupay zyada. Naya Udhaar block hai.'));
      expect(creditSentence(_c(1200, 2000, 300), 'en'),
          startsWith('Warning: Aslam will owe Rs. 1500'));
      expect(creditSentence(_c(0, 2000, 300), 'ur'), isEmpty);
      expect(verifyQuestion('roman_ur', complete: false, blocked: true),
          'OVERRIDE ya EDIT dabayein.');
    });
  });

  group('services on the real schema', () {
    late String shopId;
    late String ownerId;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await databaseFactory.setDatabasesPath(
          Directory.systemTemp.createTempSync('asks_step9_').path);
      await databaseFactory
          .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
      final shop = await AuthService().registerShop(
        shopName: 'Ali Kiryana',
        ownerName: 'Ali',
        language: 'roman_ur',
        pin: '1234',
      );
      shopId = shop.shopId;
      ownerId =
          (await AuthService().login(shopName: 'Ali Kiryana', pin: '1234'))!
              .userId;
      await CustomerService()
          .addCustomer(name: 'Aslam', creditLimitPaisa: 200000);
    });

    Future<Map<String, Object?>> one(String sql) async {
      final db = await DbHelper.instance.database;
      return (await db.rawQuery(sql)).first;
    }

    Future<String> sale(int udhaarRupees, {CreditOverride? override}) =>
        SaleService().saveSale(
          shopId: shopId,
          userId: ownerId,
          customerName: 'aslam', // name matched ignoring case
          items: [
            SaleItemInput(
                name: 'Sugar',
                quantity: 1,
                unit: 'kg',
                unitPricePaisa: udhaarRupees * 100),
          ],
          payments: {'udhaar': udhaarRupees * 100},
          creditOverride: override,
        );

    test('within limit saves normally, no audit row', () async {
      await sale(1200);
      expect(
          (await one("SELECT current_balance b FROM customer"))['b'], 120000);
      expect((await one('SELECT COUNT(*) n FROM audit_log'))['n'], 0);
    });

    test('above the limit is blocked and NOTHING is saved', () async {
      await expectLater(
        sale(900),
        throwsA(isA<CreditBlockedException>()
            .having((e) => e.check.overByPaisa, 'over by', 10000)),
      );
      expect((await one('SELECT COUNT(*) n FROM "transaction"'))['n'], 1);
      expect(
          (await one("SELECT current_balance b FROM customer"))['b'], 120000);
    });

    test('override saves the sale and its AUDIT_LOG row together', () async {
      final txId = await sale(900,
          override: CreditOverride(userId: ownerId, reason: 'Old customer'));
      expect(
          (await one("SELECT current_balance b FROM customer"))['b'], 210000);
      final audit = await one('SELECT * FROM audit_log');
      expect(audit['action'], 'credit_override');
      expect(audit['entity_type'], 'transaction');
      expect(audit['entity_id'], txId);
      expect(audit['user_id'], ownerId);
      expect(audit['shop_id'], shopId);
      expect(audit['reason'], startsWith('Old customer | Blocked: Aslam owes'));
    });

    test('who may override: Owner / Shopkeeper PIN yes, Staff and wrong PIN no',
        () async {
      final auth = AuthService();
      expect((await auth.authorizeCreditOverride('1234'))?.role, 'owner');
      expect(await auth.authorizeCreditOverride('9999'), isNull);

      // A Staff account (staff screens come with roles, paper Step 12).
      final db = await DbHelper.instance.database;
      await db.insert('user', {
        'user_id': 'staff-1',
        'shop_id': shopId,
        'name': 'Bilal',
        // SHA-256 of '5555', same hashing as AuthService.
        'pin_hash':
            'c1f330d0aff31c1c87403f1e4347bcc21aff7c179908723535f2b31723702525',
        'role': 'staff',
      });
      expect(await auth.authorizeCreditOverride('5555'), isNull);
    });
  });
}
