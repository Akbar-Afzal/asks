// End-to-end check of paper Steps 1-6 through the real services and the real
// DbHelper schema. The phone's sqflite is replaced by desktop SQLite (ffi),
// so it runs on the PC without a phone: flutter test test/steps_1_to_6_flow_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/dashboard/services/dashboard_service.dart';
import 'package:asks/features/expenses/services/expense_service.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';
import 'package:asks/features/payments/services/cash_service.dart';
import 'package:asks/features/payments/services/payment_service.dart';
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
    // Own folder: test files run in parallel and must not share asks.db.
    await databaseFactory.setDatabasesPath(
        Directory.systemTemp.createTempSync('asks_steps_').path);
    await databaseFactory
        .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
  });

  test('Step 1: database opens with all tables', () async {
    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'");
    final tables = rows.map((r) => r['name'] as String).toSet();
    expect(
        tables,
        containsAll(<String>[
          'shop',
          'user',
          'customer',
          'product',
          'transaction',
          'transaction_item',
          'payment',
          'cash_ledger',
          'closing',
          'supplier',
          'purchase',
          'purchase_item',
          'expense',
          'audit_log',
          'stock_adjustment',
          'supplier_payment',
        ]));
    expect(await db.getVersion(), 7); // 7 since supplier details
    final fk = await db.rawQuery('PRAGMA foreign_keys');
    expect(fk.first.values.first, 1);
  });

  test('Step 3: register, login (right and wrong PIN)', () async {
    final auth = AuthService();
    expect(await auth.hasRegisteredShop(), isFalse);
    await auth.registerShop(
      shopName: 'Ali Kiryana',
      ownerName: 'Ali',
      language: 'ur',
      pin: '1234',
    );
    expect(await auth.hasRegisteredShop(), isTrue);
    expect(await auth.login(shopName: 'ali kiryana', pin: '9999'), isNull);
    final user = await auth.login(shopName: '  ALI KIRYANA ', pin: '1234');
    expect(user, isNotNull);
    shopId = user!.shopId;
    userId = user.userId;
  });

  test('Step 4: customers and credit limit', () async {
    final customers = CustomerService();
    final id = await customers.addCustomer(
        name: 'Aslam', phone: '03001234567', creditLimitPaisa: 200000);
    await expectLater(
      customers.addCustomer(name: 'aslam', creditLimitPaisa: 0),
      throwsA(isA<CustomerException>()),
    );
    await customers.updateCreditLimit(customerId: id, creditLimitPaisa: 250000);
    final c = await customers.getCustomer(id);
    expect(c.creditLimitPaisa, 250000);
    expect(c.balancePaisa, 0);
  });

  test('Step 5A: products and stock', () async {
    final inv = InventoryService();
    final sugar = await inv.addProduct(
        name: 'Sugar',
        unit: 'kg',
        pricePaisa: 13000,
        lowStockLimit: 5,
        openingStock: 20);
    await inv.stockIn(productId: sugar, quantity: 10);
    await inv.reduceStock(productId: sugar, quantity: 2, reason: 'damaged');
    final p = (await inv.listProducts(search: 'sug')).single;
    expect(p.stockQuantity, 28);
    expect(await inv.damagedList(), hasLength(1));
    await inv.addProduct(
        name: 'Oil',
        unit: 'bottle',
        pricePaisa: 61000,
        lowStockLimit: 3,
        openingStock: 2);
    expect((await inv.lowStockProducts()).map((p) => p.name), ['Oil']);
  });

  test('Step 3 + 6: sale Rs.1,000 = 400 cash + 300 Easypaisa + 300 Udhaar',
      () async {
    await SaleService().saveSale(
      shopId: shopId,
      userId: userId,
      customerName: 'Aslam',
      items: const [
        SaleItemInput(
            name: 'Sugar', quantity: 3, unit: 'kg', unitPricePaisa: 13000),
        SaleItemInput(
            name: 'Oil', quantity: 1, unit: 'bottle', unitPricePaisa: 61000),
      ],
      payments: const {'cash': 40000, 'easypaisa': 30000, 'udhaar': 30000},
    );
    final today = await DashboardService().loadToday(shopId);
    expect(today.sales, 100000);
    expect(today.cash, 40000);
    expect(today.easypaisa, 30000);
    expect(today.udhaar, 30000);

    final aslam =
        (await CustomerService().listCustomers(search: 'Aslam')).single;
    expect(aslam.balancePaisa, 30000);
    expect(await CustomerService().transactionsFor(aslam.id), hasLength(1));
  });

  test('Step 3: wrong sales are rejected and leave nothing behind', () async {
    final sale = SaleService();
    await expectLater(
      sale.saveSale(shopId: shopId, userId: userId, items: const [
        SaleItemInput(
            name: 'Milk', quantity: 1, unit: 'pack', unitPricePaisa: 10000),
      ], payments: const {
        'cash': 5000
      }),
      throwsArgumentError,
    );
    await expectLater(
      sale.saveSale(shopId: shopId, userId: userId, items: const [
        SaleItemInput(
            name: 'Milk', quantity: 1, unit: 'pack', unitPricePaisa: 10000),
      ], payments: const {
        'udhaar': 10000
      }),
      throwsArgumentError,
    );
    expect((await DashboardService().loadToday(shopId)).sales, 100000);
  });

  test(
      'Step 5A: a sale reduces product stock (handoff: saveSale reduces stock)',
      () async {
    // Sugar was 28 kg before the 3 kg sale.
    final sugar =
        (await InventoryService().listProducts(search: 'Sugar')).single;
    expect(sugar.stockQuantity, 25,
        reason: 'stock was not reduced by the sale');
  });

  test('Step 5B: supplier purchase, payment, return', () async {
    final sup = SupplierService();
    final inv = InventoryService();
    final oil = (await inv.listProducts(search: 'Oil')).single;
    final id = await sup.addSupplier(name: 'ABC Wholesale', phone: '0300');

    // 10 bottles at Rs.500 = Rs.5,000; Rs.2,000 paid in cash now.
    await sup.addPurchase(
      supplierId: id,
      lines: [
        PurchaseLineInput(productId: oil.id, quantity: 10, unitCostPaisa: 50000)
      ],
      paidPaisa: 200000,
      method: 'cash',
    );
    expect((await sup.getSupplier(id)).balancePaisa, 300000);
    expect((await inv.listProducts(search: 'Oil')).single.stockQuantity,
        greaterThanOrEqualTo(11));

    await sup.recordPayment(
        supplierId: id,
        amountPaisa: 100000,
        direction: 'paid',
        method: 'easypaisa');
    await sup.recordReturn(
        supplierId: id, productId: oil.id, quantity: 1, valuePaisa: 50000);
    expect((await sup.getSupplier(id)).balancePaisa, 150000);
    expect((await sup.totals()).payablePaisa, 150000);
    expect(await sup.purchases(), hasLength(1));
    expect(await sup.payments(supplierId: id), hasLength(3));
  });

  test('Step 6: customer pays Udhaar', () async {
    final pay = PaymentService();
    final aslam =
        (await CustomerService().listCustomers(search: 'Aslam')).single;

    await expectLater(
      pay.recordCustomerPayment(
          customerId: aslam.id, amountPaisa: 40000, method: 'cash'),
      throwsA(isA<PaymentException>()),
      reason: 'more than the balance must be blocked',
    );
    await expectLater(
      pay.recordCustomerPayment(
          customerId: aslam.id, amountPaisa: 100, method: 'udhaar'),
      throwsA(isA<PaymentException>()),
    );
    await pay.recordCustomerPayment(
        customerId: aslam.id,
        amountPaisa: 20000,
        method: 'cash',
        userId: userId);
    await pay.recordCustomerPayment(
        customerId: aslam.id,
        amountPaisa: 5000,
        method: 'jazzcash',
        userId: userId);

    expect((await CustomerService().getCustomer(aslam.id)).balancePaisa, 5000);
    final history = await CustomerService().transactionsFor(aslam.id);
    expect(history.where((t) => t.type == 'payment'), hasLength(2));

    final o = await pay.todayOverview();
    expect(o.received('cash'), 60000);
    expect(o.received('easypaisa'), 30000);
    expect(o.received('jazzcash'), 5000);
    expect(o.received('bank'), 0);
    expect(o.udhaarGiven, 30000);
    expect(o.udhaarRecovered, 25000);
    expect(o.entries, hasLength(5));

    // Dashboard "Sales" stays sales only.
    expect((await DashboardService().loadToday(shopId)).sales, 100000);
  });

  test('Step 6: expenses', () async {
    final exp = ExpenseService();
    await expectLater(
      exp.addExpense(category: 'party', amountPaisa: 100),
      throwsA(isA<ExpenseException>()),
    );
    await expectLater(
      exp.addExpense(category: 'rent', amountPaisa: 0),
      throwsA(isA<ExpenseException>()),
    );
    await exp.addExpense(
        category: 'rent', amountPaisa: 15000, note: 'October', userId: userId);
    await exp.addExpense(category: 'electricity', amountPaisa: 5000);
    final s = await exp.thisMonth();
    expect(s.todayPaisa, 20000);
    expect(s.monthPaisa, 20000);
    expect(s.monthExpenses.first.categoryLabel, 'Electricity');
  });

  test('Step 6: cash book (opening + in - out = expected)', () async {
    final cash = CashService();
    expect((await cash.today()).openingPaisa, isNull);
    await cash.setOpeningCash(50000);
    await cash.setOpeningCash(60000); // correction, still one opening row
    final b = await cash.today();
    expect(b.openingPaisa, 60000);
    // in: sale 400 + Udhaar payment 200 = 600
    expect(b.cashInPaisa, 60000);
    // out: supplier purchase cash 2,000 + rent 150 + electricity 50 = 2,200
    expect(b.cashOutPaisa, 220000);
    expect(b.expectedPaisa, 60000 + 60000 - 220000);

    final db = await DbHelper.instance.database;
    final openings = await db.rawQuery(
        "SELECT COUNT(*) AS n FROM cash_ledger WHERE direction = 'opening'");
    expect(openings.first['n'], 1);
  });

  test('Step 5A: selling more than the stock leaves 0, sale is not blocked',
      () async {
    // Sugar is 25 kg; sell 30 kg (paid by bank so the cash book is unchanged).
    await SaleService().saveSale(
      shopId: shopId,
      userId: userId,
      items: const [
        SaleItemInput(
            name: 'sugar', quantity: 30, unit: 'kg', unitPricePaisa: 13000),
      ],
      payments: const {'bank': 390000},
    );
    final sugar =
        (await InventoryService().listProducts(search: 'Sugar')).single;
    expect(sugar.stockQuantity, 0);
  });

  test('Step 4: sale context for New Sale from the Customer screen', () async {
    final ctx = await CustomerService().saleContext();
    expect(ctx.shopId, shopId);
    expect(ctx.userId, userId);
  });
}
