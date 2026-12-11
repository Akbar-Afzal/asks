// Paper Step 10: Dukaan Band closing, Reports and the Formal Financial View.
// The pure figures (cost of sales, stock value, statement, CSV, spoken
// summary, "Dukaan Band" command) and the services on the real schema
// (report numbers, CONFIRM & CLOSE, the day lock, Owner reopen + Audit Log).
// Desktop SQLite, no phone needed:
//   flutter test test/step_10_reports_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/features/ai/nlu/commands.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/closing/models/closing_summary.dart';
import 'package:asks/features/closing/services/closing_service.dart';
import 'package:asks/features/closing/services/day_lock.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/expenses/services/expense_service.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';
import 'package:asks/features/payments/services/cash_service.dart';
import 'package:asks/features/payments/services/payment_service.dart';
import 'package:asks/features/reports/models/financial_statement.dart';
import 'package:asks/features/reports/models/financials.dart';
import 'package:asks/features/reports/services/report_service.dart';
import 'package:asks/features/suppliers/models/purchase_model.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';
import 'package:asks/features/transactions/models/sale_item_input.dart';
import 'package:asks/features/transactions/services/sale_service.dart';

ReportData _data({
  int sales = 100000,
  int cost = 30000,
  int withoutCost = 0,
  int expenses = 15000,
  int atPrice = 0,
}) =>
    ReportData(
      period: ReportPeriod.today(DateTime(2026, 11, 4)),
      salesPaisa: sales,
      saleCount: 2,
      salesByMethod: const {},
      receivedByMethod: const {'cash': 39000, 'easypaisa': 20000},
      udhaarGivenPaisa: 61000,
      udhaarRecoveredPaisa: 20000,
      expensesPaisa: expenses,
      expensesByCategory: const {},
      cashInPaisa: 39000,
      cashOutPaisa: 15000,
      cost: CostOfSales(cost, withoutCost),
      receivablesPaisa: 41000,
      payablesPaisa: 100000,
      stock: StockValue(514000, atPrice),
      lowStockCount: 0,
      topCustomers: const [],
      topSuppliers: const [],
    );

void main() {
  group('pure figures', () {
    test('cost of sales: latest purchase cost; no cost listed apart', () {
      final c = costOfSales([
        const SoldLine('sugar', 3, 39000),
        const SoldLine('oil', 1, 61000),
      ], {
        'sugar': 10000
      });
      expect(c.costPaisa, 30000);
      expect(c.revenueWithoutCostPaisa, 61000);
    });

    test('stock value: at cost, else sale price (counted); none = 0', () {
      final v = stockValue([
        const StockLine('sugar', 27, 13000),
        const StockLine('oil', 4, 61000),
        const StockLine('milk', 0, 5000),
      ], {
        'sugar': 10000
      });
      expect(v.valuePaisa, 27 * 10000 + 4 * 61000);
      expect(v.atSalePriceCount, 1);
    });

    test('periods are local days, both ends included', () {
      final now = DateTime(2026, 11, 4, 22, 30);
      expect(ReportPeriod.today(now).range, '2026-11-04');
      expect(ReportPeriod.week(now).fromSql, '2026-10-29');
      expect(ReportPeriod.month(now).range, '2026-11-01 to 2026-11-04');
    });

    test('Screen 10 statement: gross and net profit', () {
      final d = _data();
      final lines = {for (final l in statementLines(d)) l.label: l.paisa};
      expect(lines['Sales revenue'], 100000);
      expect(lines['Gross profit'], 70000);
      expect(lines['Net profit'], 55000);
      expect(lines['Stock value'], 514000);
    });

    test('notes: no bank-acceptance claim (Req. 19); unknown cost flagged', () {
      expect(
          statementNotes(_data()),
          contains(
              'This report is not automatically accepted by any bank or lender.'));
      expect(statementNotes(_data(withoutCost: 61000, atPrice: 1)).join(' '),
          allOf(contains('Rs. 610 of sales'), contains('1 product(s)')));
    });

    test('CSV: rupees with 2 decimals, minus for costs, quoting', () {
      final csv = statementCsv(_data(), 'Ali "Best", Kiryana');
      expect(csv, startsWith('Shop,"Ali ""Best"", Kiryana"\r\n'));
      expect(csv, contains('Income statement,Cost of sales,-300.00\r\n'));
      expect(csv, contains('Income statement,Net profit,550.00\r\n'));
    });

    test('spoken summary (Req. 20) with shortage', () {
      final s = ClosingSummary(day: _data(), openingPaisa: 50000);
      expect(s.expectedPaisa, 74000);
      expect(s.differenceFor(70000), -4000);
      final roman = closingSentence(s, 70000, 'roman_ur');
      expect(roman, startsWith('Din ka khulasa. Aaj ki sale 1000 rupay.'));
      expect(roman, contains('Galle mein hone chahiye 740 rupay.'));
      expect(roman, contains('Gine 700, kami 40 rupay.'));
      expect(closingSentence(s, null, 'en'), isNot(contains('Counted')));
      expect(differenceLabel(-4000, formatRupees), 'Shortage Rs. 40');
      expect(differenceLabel(2000, formatRupees), 'Surplus Rs. 20');
      expect(differenceLabel(0, formatRupees), 'Matches');
    });

    test('"Dukaan Band" spoken command', () {
      for (final t in [
        'Dukaan band',
        'dukan band karo',
        'Dukaan bandh',
        'dokan band',
        'دکان بند کرو',
        'close the shop',
        'close day',
        'day summary',
        'Din ka khulasa',
        'دن کا خلاصہ',
      ]) {
        expect(isDukaanBandCommand(t), isTrue, reason: t);
      }
      for (final t in ['Aslam ko cheeni', 'band aid', 'dukaan ka kiraya']) {
        expect(isDukaanBandCommand(t), isFalse, reason: t);
      }
    });
  });

  group('services on the real schema', () {
    late String shopId;
    late String userId;
    late String sugarId;
    late String oilId;
    late String aslamId;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await databaseFactory.setDatabasesPath(
          Directory.systemTemp.createTempSync('asks_step10_').path);
      await databaseFactory
          .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
      final shop = await AuthService().registerShop(
          shopName: 'Ali Kiryana',
          ownerName: 'Ali',
          language: 'roman_ur',
          pin: '1234');
      shopId = shop.shopId;
      userId =
          (await AuthService().login(shopName: 'Ali Kiryana', pin: '1234'))!
              .userId;
      final inv = InventoryService();
      sugarId = await inv.addProduct(
          name: 'Sugar', unit: 'kg', pricePaisa: 13000, openingStock: 20);
      oilId = await inv.addProduct(
          name: 'Oil', unit: 'bottle', pricePaisa: 61000, openingStock: 5);
      aslamId = await CustomerService()
          .addCustomer(name: 'Aslam', creditLimitPaisa: 200000);

      // Sugar bought at Rs. 100/kg on credit -> payable Rs. 1,000. Oil is
      // never bought, so it has no known cost.
      final sup = SupplierService();
      final abc = await sup.addSupplier(name: 'ABC Wholesale');
      await sup.addPurchase(supplierId: abc, lines: [
        PurchaseLineInput(
            productId: sugarId, quantity: 10, unitCostPaisa: 10000),
      ]);

      await CashService().setOpeningCash(50000);
      await SaleService().saveSale(
        shopId: shopId,
        userId: userId,
        items: const [
          SaleItemInput(
              name: 'Sugar', quantity: 3, unit: 'kg', unitPricePaisa: 13000)
        ],
        payments: const {'cash': 39000},
      );
      await SaleService().saveSale(
        shopId: shopId,
        userId: userId,
        customerName: 'Aslam',
        items: const [
          SaleItemInput(
              name: 'Oil', quantity: 1, unit: 'bottle', unitPricePaisa: 61000)
        ],
        payments: const {'udhaar': 61000},
      );
      await PaymentService().recordCustomerPayment(
          customerId: aslamId,
          amountPaisa: 20000,
          method: 'easypaisa',
          userId: userId);
      await ExpenseService()
          .addExpense(category: 'rent', amountPaisa: 15000, userId: userId);
    });

    Future<Map<String, Object?>> one(String sql) async {
      final db = await DbHelper.instance.database;
      return (await db.rawQuery(sql)).first;
    }

    test('Requirement 17 report for today', () async {
      final d = await ReportService().forPeriod(ReportPeriod.today());
      expect(d.salesPaisa, 100000);
      expect(d.saleCount, 2);
      expect(d.salesByMethod, {'cash': 39000, 'udhaar': 61000});
      expect(d.receivedByMethod, {'cash': 39000, 'easypaisa': 20000});
      expect(d.udhaarGivenPaisa, 61000);
      expect(d.udhaarRecoveredPaisa, 20000);
      expect(d.expensesByCategory, {'rent': 15000});
      expect(d.cashInPaisa, 39000);
      expect(d.cashOutPaisa, 15000);
      expect(d.cost.costPaisa, 30000, reason: '3 kg x Rs. 100');
      expect(d.cost.revenueWithoutCostPaisa, 61000, reason: 'Oil, no cost');
      expect(d.grossProfitPaisa, 70000);
      expect(d.netProfitPaisa, 55000);
      expect(d.receivablesPaisa, 41000);
      expect(d.payablesPaisa, 100000);
      // Sugar 20 + 10 - 3 = 27 kg x Rs. 100; Oil 4 x Rs. 610 (sale price).
      expect(d.stock.valuePaisa, 270000 + 244000);
      expect(d.stock.atSalePriceCount, 1);
      expect(d.topCustomers.single.key, 'Aslam');
      expect(d.topCustomers.single.value, 41000);
    });

    test('Dukaan Band summary: expected = opening + cash in - out', () async {
      final s = await ClosingService().todaySummary();
      expect(s.openingPaisa, 50000);
      expect(s.expectedPaisa, 50000 + 39000 - 15000);
    });

    test('CONFIRM & CLOSE saves one CLOSING row and an audit line', () async {
      final r = await ClosingService()
          .closeToday(actualCashPaisa: 70000, userId: userId);
      expect(r.confirmed, isTrue);
      expect(r.totalSalesPaisa, 100000);
      expect(r.openingPaisa, 50000);
      expect(r.expectedPaisa, 74000);
      expect(r.actualPaisa, 70000);
      expect(r.differencePaisa, -4000);
      expect(r.newUdhaarPaisa, 61000);
      expect(r.udhaarRecoveredPaisa, 20000);
      expect(r.expensesPaisa, 15000);
      expect(r.date, ReportPeriod.today().fromSql);
      final audit = await one(
          "SELECT action, user_id, reason FROM audit_log WHERE action = 'day_close'");
      expect(audit['user_id'], userId);
      expect(
          audit['reason'], 'Expected Rs. 740, actual Rs. 700, Shortage Rs. 40');
      await expectLater(ClosingService().closeToday(actualCashPaisa: 70000),
          throwsA(isA<ClosingException>()));
    });

    test('closed day: every money / stock entry is refused', () async {
      final closed = throwsA(isA<DayClosedException>());
      await expectLater(
          SaleService().saveSale(
            shopId: shopId,
            userId: userId,
            items: const [
              SaleItemInput(
                  name: 'Sugar', quantity: 1, unit: 'kg', unitPricePaisa: 13000)
            ],
            payments: const {'cash': 13000},
          ),
          closed);
      await expectLater(
          PaymentService().recordCustomerPayment(
              customerId: aslamId, amountPaisa: 100, method: 'cash'),
          closed);
      await expectLater(
          ExpenseService().addExpense(category: 'other', amountPaisa: 100),
          closed);
      await expectLater(CashService().setOpeningCash(1), closed);
      await expectLater(
          InventoryService().stockIn(productId: sugarId, quantity: 1), closed);
      final abc = (await SupplierService().listSuppliers()).single.id;
      await expectLater(
          SupplierService().recordPayment(
              supplierId: abc,
              amountPaisa: 100,
              direction: 'paid',
              method: 'cash'),
          closed);
      await expectLater(
          SupplierService().addPurchase(supplierId: abc, lines: [
            PurchaseLineInput(
                productId: oilId, quantity: 1, unitCostPaisa: 100),
          ]),
          closed);
      // Nothing was added.
      expect((await one('SELECT COUNT(*) n FROM "transaction"'))['n'], 3);
      expect((await one('SELECT COUNT(*) n FROM expense'))['n'], 1);
      // Not money: a customer and a credit limit can still be changed.
      await CustomerService()
          .updateCreditLimit(customerId: aslamId, creditLimitPaisa: 300000);
    });

    test('reopen: Owner PIN only, old figures kept in the Audit Log', () async {
      final db = await DbHelper.instance.database;
      await db.insert('user', {
        'user_id': 'shopkeeper-1',
        'shop_id': shopId,
        'name': 'Bilal',
        // SHA-256 of '5555'.
        'pin_hash':
            'c1f330d0aff31c1c87403f1e4347bcc21aff7c179908723535f2b31723702525',
        'role': 'shopkeeper',
      });
      expect(await ClosingService().reopenToday(pin: '5555'), isFalse,
          reason: 'a Shopkeeper cannot reopen');
      expect(await ClosingService().reopenToday(pin: '0000'), isFalse);
      expect(await ClosingService().isClosedToday(), isTrue);

      expect(
          await ClosingService()
              .reopenToday(pin: '1234', reason: 'Forgot a sale'),
          isTrue);
      expect(await ClosingService().isClosedToday(), isFalse);
      final audit = await one(
          "SELECT user_id, reason FROM audit_log WHERE action = 'day_reopen'");
      expect(audit['user_id'], userId);
      expect(
          audit['reason'],
          'Forgot a sale | Was closed with expected Rs. 740, actual Rs. 700, '
          'Shortage Rs. 40');

      // The forgotten cash sale, then close again: same row, new figures.
      await SaleService().saveSale(
        shopId: shopId,
        userId: userId,
        items: const [
          SaleItemInput(
              name: 'Sugar', quantity: 3, unit: 'kg', unitPricePaisa: 13000)
        ],
        payments: const {'cash': 39000},
      );
      final r = await ClosingService().closeToday(actualCashPaisa: 113000);
      expect(r.expectedPaisa, 113000);
      expect(r.differencePaisa, 0);
      expect((await one('SELECT COUNT(*) n FROM closing'))['n'], 1);
      expect((await ClosingService().recentClosings()).single.totalSalesPaisa,
          139000);
    });
  });
}
