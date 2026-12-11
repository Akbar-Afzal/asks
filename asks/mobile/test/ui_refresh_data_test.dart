// ASKS — Data behind the redesigned screens: products in customer
// history, sales in inventory history, damaged / expired with reasons,
// report charts, Dukaan Band day cards and the balance sheet.
// flutter test test/ui_refresh_data_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/closing/models/stock_changes.dart';
import 'package:asks/features/closing/services/day_export.dart';
import 'package:asks/features/customers/models/customer_transaction.dart'
    show isSameLocalDay;
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/expenses/services/expense_service.dart';
import 'package:asks/features/inventory/screens/stock_widgets.dart';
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

void main() {
  test('damaged is yellow, expired is red', () {
    expect(movementLook('damaged').color, AppColors.damaged);
    expect(movementLook('expired').color, AppColors.expired);
    expect(AppColors.damaged, isNot(AppColors.expired));
  });

  group('shop day', () {
    late String sugarId;
    late String aslamId;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await databaseFactory.setDatabasesPath(
          Directory.systemTemp.createTempSync('asks_refresh_').path);
      await databaseFactory
          .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
      final shop = await AuthService().registerShop(
          shopName: 'Ali Kiryana',
          ownerName: 'Ali',
          language: 'en',
          pin: '1234');
      final userId =
          (await AuthService().login(shopName: 'Ali Kiryana', pin: '1234'))!
              .userId;
      final inv = InventoryService();
      sugarId = await inv.addProduct(
          name: 'Sugar', unit: 'kg', pricePaisa: 13000, openingStock: 20);
      await inv.addProduct(
          name: 'Oil', unit: 'bottle', pricePaisa: 61000, openingStock: 5);
      aslamId = await CustomerService()
          .addCustomer(name: 'Aslam', creditLimitPaisa: 200000);

      final sup = SupplierService();
      final abc = await sup.addSupplier(name: 'ABC Wholesale');
      await sup.addPurchase(supplierId: abc, lines: [
        PurchaseLineInput(
            productId: sugarId, quantity: 10, unitCostPaisa: 10000),
      ]);

      await CashService().setOpeningCash(50000);
      await SaleService().saveSale(
        shopId: shop.shopId,
        userId: userId,
        items: const [
          SaleItemInput(
              name: 'Sugar', quantity: 3, unit: 'kg', unitPricePaisa: 13000)
        ],
        payments: const {'cash': 39000},
      );
      await SaleService().saveSale(
        shopId: shop.shopId,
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
      await inv.reduceStock(
          productId: sugarId, quantity: 2, reason: 'damaged', note: 'Wet');
    });

    test('customer history lists the products of each sale', () async {
      final list = await CustomerService().transactionsFor(aslamId);
      final sale = list.firstWhere((t) => t.type == 'sale');
      expect(sale.items, hasLength(1));
      expect(sale.items.single.productName, 'Oil');
      expect(sale.items.single.qtyText, '1 bottle');
      expect(sale.items.single.lineTotalPaisa, 61000);
      expect(list.firstWhere((t) => t.type == 'payment').items, isEmpty);
    });

    test('inventory history has sales, purchases and losses', () async {
      final inv = InventoryService();
      final all = await inv.movements();
      expect(all.map((m) => m.reason).toSet(),
          containsAll(['sale', 'purchase', 'damaged']));
      final sales = await inv.movements(reason: 'sale');
      expect(sales, hasLength(2));
      final oil = sales.firstWhere((m) => m.productName == 'Oil');
      expect(oil.customerName, 'Aslam');
      expect(oil.quantityChange, -1);
      expect(oil.amountPaisa, 61000);
      final sugar = await inv.movements(productId: sugarId);
      expect(sugar.every((m) => m.productName == 'Sugar'), isTrue);
      final damaged = sugar.firstWhere((m) => m.reason == 'damaged');
      expect(damaged.note, 'Wet');
      expect(damaged.isLoss, isTrue);
    });

    test('report: trend, products sold, stock left, losses', () async {
      final d = await ReportService().forPeriod(ReportPeriod.today());
      expect(d.trend.fold<int>(0, (s, p) => s + p.salesPaisa), 100000);
      expect(d.productsSold.map((p) => p.name), ['Oil', 'Sugar']);
      expect(d.itemsSoldCount, 4);
      final sugar = d.stockItems.firstWhere((i) => i.name == 'Sugar');
      expect(sugar.quantity, 25); // 20 + 10 bought - 3 sold - 2 damaged
      expect(d.losses.single.note, 'Wet');
      expect(d.losses.single.reason, 'damaged');
      expect(d.purchasedPaisa, 100000);
    });

    test('balance sheet: assets - liabilities = owner\'s capital', () async {
      final d = await ReportService().forPeriod(ReportPeriod.today());
      expect(d.cashInHandPaisa, 50000 + 39000 - 15000);
      expect(d.digitalBalancePaisa, 20000);
      expect(d.receivablesPaisa, 41000);
      expect(d.stock.valuePaisa, 25 * 10000 + 4 * 61000);
      expect(
          d.totalAssetsPaisa, 74000 + 20000 + 41000 + 25 * 10000 + 4 * 61000);
      expect(d.totalLiabilitiesPaisa, 100000);
      expect(d.ownersCapitalPaisa, d.totalAssetsPaisa - 100000);

      final lines = statementLines(d);
      final byLabel = {for (final l in lines) '${l.section}|${l.label}': l};
      expect(byLabel['$assetsSection|Total assets']!.paisa, d.totalAssetsPaisa);
      expect(byLabel["$capitalSection|Owner's capital (net worth)"]!.paisa,
          d.ownersCapitalPaisa);
      expect(byLabel['$incomeSection|Expenses']!.paisa, 15000);
      final rent = byLabel['$expensesSection|Rent (100% of expenses)']!;
      expect(rent.paisa, 15000);
      expect(rent.indent, isTrue);
      expect(byLabel['$expensesSection|Total expenses']!.paisa, 15000);
      expect(byLabel['$expensesSection|Expenses are 15.0% of sales revenue'],
          isNotNull);
      expect(statementCsv(d, 'Ali'), contains("Owner's capital"));
    });

    test('cash flow and owner\'s equity statements', () async {
      final d = await ReportService().forPeriod(ReportPeriod.today());
      final byLabel = {
        for (final l in statementLines(d)) '${l.section}|${l.label}': l
      };
      // Rs. 390 cash sale, Rs. 610 on Udhaar, Rs. 200 collected, Rs. 150 rent.
      expect(
          byLabel['$cashFlowSection|Sales paid at once (cash + digital)']!
              .paisa,
          39000);
      expect(byLabel['$cashFlowSection|Udhaar collected']!.paisa, 20000);
      expect(byLabel['$cashFlowSection|Total money in']!.paisa, 59000);
      expect(byLabel['$cashFlowSection|Expenses paid']!.paisa, 15000);
      expect(byLabel['$cashFlowSection|Net cash flow']!.paisa,
          59000 - 15000 - d.paidToSuppliersPaisa);
      expect(byLabel['$equitySection|Capital at end of period']!.paisa,
          d.ownersCapitalPaisa);
      expect(
          byLabel['$equitySection|Capital at start of period']!.paisa +
              d.netProfitPaisa,
          d.ownersCapitalPaisa);
      for (final group in statementGroups.values) {
        for (final s in group) {
          expect(byLabel.keys.any((k) => k.startsWith('$s|')), isTrue,
              reason: s);
        }
      }
    });

    test('full day: stock changes and export', () async {
      final now = DateTime.now();
      final moves = (await InventoryService().movements())
          .where((m) => isSameLocalDay(m.time, now))
          .toList();
      final c = StockChanges.from(moves);
      final sugar = c.products.firstWhere((p) => p.name == 'Sugar');
      expect(sugar.byKind['in'], 30); // 20 opening + 10 bought
      expect(sugar.byKind['sold'], 3);
      expect(sugar.byKind['damaged'], 2);
      expect(sugar.notes, ['Wet']);
      expect(sugar.netChange, 25);
      expect(c.products.firstWhere((p) => p.name == 'Oil').byKind['sold'], 1);
      expect(c.productCounts['sold'], 2);
      expect(c.productCounts['damaged'], 1);
      expect(c.productCounts['expired'], 0);

      final d = await ReportService().forPeriod(ReportPeriod.today());
      final rows =
          fullDayRows(d: d, money: const [], expenses: const [], changes: c);
      final csv = fullDayCsv(rows, 'Ali Kiryana', '2026-11-05');
      expect(csv, contains('Stock changes,Sugar,-2 kg damaged (Wet),'));
      expect(csv, contains('Stock changes,Sugar,+30 kg stock in,'));
      expect(csv, contains('Products sold,Oil,1 bottle,610.00'));
      expect(csv, contains('Summary,Sales,2 sale(s),1000.00'));
      expect((await fullDayPdf(rows, 'Ali Kiryana', '2026-11-05')).length,
          greaterThan(500));
    });
  });
}
