// Edit / remove / restore for Customers, Products and Suppliers (DB v6):
// no history -> deleted; history -> archived (hidden, history kept,
// restorable); refused while money or stock is open; a sale by name brings
// an archived customer / product back; every change is in the Audit Trail.
//   flutter test test/crud_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/database/removal.dart';
import 'package:asks/core/session/session.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';
import 'package:asks/features/payments/services/payment_service.dart';
import 'package:asks/features/reports/models/financials.dart';
import 'package:asks/features/reports/services/report_service.dart';
import 'package:asks/features/suppliers/models/purchase_model.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';
import 'package:asks/features/transactions/models/sale_item_input.dart';
import 'package:asks/features/transactions/services/sale_service.dart';

void main() {
  late String shopId;
  late String userId;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await databaseFactory.setDatabasesPath(
        Directory.systemTemp.createTempSync('asks_crud_').path);
    await databaseFactory
        .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
    final shop = await AuthService().registerShop(
        shopName: 'Ali', ownerName: 'Ali', language: 'en', pin: '1234');
    final owner = (await AuthService().login(shopName: 'Ali', pin: '1234'))!;
    Session.current = owner;
    shopId = shop.shopId;
    userId = owner.userId;
  });

  Future<List<String>> auditActions() async {
    final db = await DbHelper.instance.database;
    return [
      for (final r
          in await db.rawQuery('SELECT action FROM audit_log ORDER BY rowid'))
        r['action'] as String
    ];
  }

  Future<void> sale(String? customer, String item, Map<String, int> pay) =>
      SaleService().saveSale(
        shopId: shopId,
        userId: userId,
        customerName: customer,
        items: [
          SaleItemInput(
              name: item,
              quantity: 1,
              unit: 'kg',
              unitPricePaisa: pay.values.fold(0, (s, v) => s + v))
        ],
        payments: pay,
      );

  group('customers', () {
    final svc = CustomerService();

    test('no history -> deleted for good', () async {
      final id = await svc.addCustomer(name: 'Temp', creditLimitPaisa: 0);
      expect(await svc.deleteCustomer(id), RemoveResult.deleted);
      expect((await svc.listCustomers()).map((c) => c.name),
          isNot(contains('Temp')));
      expect(await svc.listCustomers(archived: true), isEmpty);
      expect(await auditActions(), contains('record_delete'));
    });

    test('owes money -> refused; paid up -> archived; restore', () async {
      final id = await svc.addCustomer(name: 'Aslam', creditLimitPaisa: 0);
      await sale('Aslam', 'Sugar', {'udhaar': 39000});
      await expectLater(
          svc.deleteCustomer(id),
          throwsA(isA<CustomerException>().having((e) => e.message, 'message',
              'Aslam still owes Rs. 390. Record the payment first.')));

      await PaymentService().recordCustomerPayment(
          customerId: id, amountPaisa: 39000, method: 'cash');
      expect(await svc.deleteCustomer(id), RemoveResult.archived);
      expect((await svc.listCustomers()).map((c) => c.name),
          isNot(contains('Aslam')));
      final archived = await svc.listCustomers(archived: true);
      expect(archived.single.name, 'Aslam');
      expect(archived.single.archived, isTrue);
      // History kept.
      expect((await svc.transactionsFor(id)).length, 2);
      // The name is taken: restore instead of adding again.
      await expectLater(
          svc.addCustomer(name: 'aslam', creditLimitPaisa: 0),
          throwsA(isA<CustomerException>()
              .having((e) => e.message, 'message', contains('archived'))));

      await svc.restoreCustomer(id);
      expect((await svc.listCustomers()).map((c) => c.name), contains('Aslam'));
      expect(await auditActions(),
          containsAllInOrder(['record_archive', 'record_restore']));
    });

    test('a sale by name brings an archived customer back', () async {
      final id = await svc.addCustomer(name: 'Bilal', creditLimitPaisa: 0);
      await sale('Bilal', 'Tea', {'cash': 10000});
      expect(await svc.deleteCustomer(id), RemoveResult.archived);
      await sale('bilal', 'Tea', {'cash': 10000});
      final b = await svc.getCustomer(id);
      expect(b.archived, isFalse);
    });

    test('edit name / phone / limit', () async {
      final id = await svc.addCustomer(name: 'Kashif', creditLimitPaisa: 0);
      await svc.updateCustomer(
          customerId: id,
          name: 'Kashif Ali',
          phone: '03001234567',
          creditLimitPaisa: 500000);
      final k = await svc.getCustomer(id);
      expect(k.name, 'Kashif Ali');
      expect(k.phone, '03001234567');
      expect(k.creditLimitPaisa, 500000);
    });
  });

  group('products', () {
    final inv = InventoryService();

    test('never used -> deleted', () async {
      final id =
          await inv.addProduct(name: 'Soap', unit: 'piece', pricePaisa: 8000);
      expect(await inv.deleteProduct(id), RemoveResult.deleted);
      expect((await inv.listProducts()).map((p) => p.name),
          isNot(contains('Soap')));
    });

    test('stock left -> asks; cleared -> archived, out of reports', () async {
      final id = await inv.addProduct(
          name: 'Rice',
          unit: 'kg',
          pricePaisa: 30000,
          openingStock: 5,
          lowStockLimit: 10);
      await expectLater(
          inv.deleteProduct(id),
          throwsA(isA<StockLeftException>().having(
              (e) => e.message, 'message', 'Rice still has 5 kg in stock.')));
      expect(
          await inv.deleteProduct(id, clearStock: true), RemoveResult.archived);
      final p = (await inv.listProducts(archived: true)).single;
      expect(p.name, 'Rice');
      expect(p.stockQuantity, 0);
      // The correction to 0 is in the history.
      expect((await inv.historyFor(id)).first.reason, 'correction');
      // Not in stock lists, not counted as low stock.
      final r = await ReportService().forPeriod(ReportPeriod.today());
      expect(r.stockItems.map((s) => s.name), isNot(contains('Rice')));
      expect((await inv.lowStockProducts()).map((p) => p.name),
          isNot(contains('Rice')));

      await inv.restoreProduct(id);
      expect((await inv.listProducts()).map((p) => p.name), contains('Rice'));
    });
  });

  group('suppliers', () {
    final sup = SupplierService();

    test('edit name and phone; duplicate refused', () async {
      final a = await sup.addSupplier(name: 'ABC');
      await sup.addSupplier(name: 'XYZ');
      await sup.updateSupplier(
          supplierId: a, name: 'ABC Wholesale', phone: '0421234567');
      final s = await sup.getSupplier(a);
      expect(s.name, 'ABC Wholesale');
      expect(s.phone, '0421234567');
      await expectLater(sup.updateSupplier(supplierId: a, name: 'xyz'),
          throwsA(isA<SupplierException>()));
      expect(await auditActions(), contains('record_edit'));
    });

    test('balance open -> refused; settled -> archived; none -> deleted',
        () async {
      final abc = (await sup.listSuppliers())
          .firstWhere((s) => s.name == 'ABC Wholesale')
          .id;
      final sugar = (await InventoryService().listProducts())
          .firstWhere((p) => p.name == 'Sugar')
          .id;
      await sup.addPurchase(supplierId: abc, lines: [
        PurchaseLineInput(productId: sugar, quantity: 2, unitCostPaisa: 10000),
      ]);
      await expectLater(
          sup.deleteSupplier(abc),
          throwsA(isA<SupplierException>().having((e) => e.message, 'message',
              'You still owe ABC Wholesale Rs. 200. Pay it first.')));
      await sup.recordPayment(
          supplierId: abc,
          amountPaisa: 20000,
          direction: 'paid',
          method: 'cash');
      expect(await sup.deleteSupplier(abc), RemoveResult.archived);
      expect((await sup.listSuppliers(archived: true)).single.name,
          'ABC Wholesale');

      final xyz =
          (await sup.listSuppliers()).firstWhere((s) => s.name == 'XYZ').id;
      expect(await sup.deleteSupplier(xyz), RemoveResult.deleted);

      await sup.restoreSupplier(abc);
      expect((await sup.listSuppliers()).map((s) => s.name),
          contains('ABC Wholesale'));
    });
  });
}
