// ASKS — Accounting cycle: journal, ledgers, trial balance, closing
// entries, post-closing trial balance and statements all agree.
// flutter test test/accounting_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/features/accounting/models/accounting.dart';
import 'package:asks/features/accounting/services/accounting_export.dart';
import 'package:asks/features/accounting/services/accounting_service.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/expenses/services/expense_service.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';
import 'package:asks/features/payments/services/cash_service.dart';
import 'package:asks/features/payments/services/payment_service.dart';
import 'package:asks/features/reports/models/financials.dart';
import 'package:asks/features/suppliers/models/purchase_model.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';
import 'package:asks/features/transactions/models/sale_item_input.dart';
import 'package:asks/features/transactions/services/sale_service.dart';

final _day = DateTime(2026, 11, 5);

void main() {
  test('each entry balances', () {
    final sale = saleEntry(_day, 'Aslam', 100000,
        {'cash': 40000, 'easypaisa': 10000, 'udhaar': 50000}, 60000)!;
    expect(sale.balanced, isTrue);
    expect(sale.totalDebit, 160000);
    expect(sale.lines.firstWhere((l) => l.account == Accounts.receivable).debit,
        50000);
    expect(sale.lines.firstWhere((l) => l.account == Accounts.digital).debit,
        10000);
    for (final e in [
      customerPaymentEntry(_day, 'Aslam', {'cash': 20000})!,
      expenseEntry(_day, 'rent', 'Rent', 15000, null)!,
      purchaseEntry(_day, 'ABC', 90000)!,
      supplierEntry(_day, 'ABC', 'paid', 'bank', 30000)!,
      supplierEntry(_day, 'ABC', 'return', 'none', 5000)!,
      stockLossEntry(_day, 'Sugar', 'expired', 2000)!,
      ownerStockEntry(_day, 'Oil', -3000)!,
    ]) {
      expect(e.balanced, isTrue, reason: e.description);
    }
    expect(expenseEntry(_day, 'rent', 'Rent', 0, null), isNull);
  });

  test('book: opening derived, closing entries, statements agree', () {
    final book = AccountingBook.build(
      periodLabel: 'Today',
      from: _day,
      to: _day,
      regular: [
        saleEntry(_day, null, 50000, {'cash': 50000}, 30000)!,
        saleEntry(_day, 'Aslam', 20000, {'udhaar': 20000}, 12000)!,
        expenseEntry(_day, 'rent', 'Rent', 5000, null)!,
        stockLossEntry(_day, 'Sugar', 'damaged', 1000)!,
      ],
      closing: const ClosingBalances(
          cash: 145000,
          digital: 0,
          receivable: 20000,
          inventory: 57000,
          payable: 40000),
    );
    final open = book.openingEntry!;
    expect(open.balanced, isTrue);
    // Cash before = 145000 - 50000 + 5000.
    expect(
        open.lines.firstWhere((l) => l.account == Accounts.cash).debit, 100000);
    expect(open.lines.firstWhere((l) => l.account == Accounts.inventory).debit,
        100000);
    expect(book.openingCapitalPaisa, 100000 + 100000 - 40000);

    expect(book.trialBalance.balanced, isTrue);
    expect(book.journal.map((e) => e.no), [1, 2, 3, 4, 5]);
    expect(book.closingEntries, hasLength(3));
    expect(book.closingEntries.every((e) => e.balanced), isTrue);

    final post = book.postClosingTrialBalance;
    expect(post.balanced, isTrue);
    expect(post.rows.every((r) => r.account.isBalanceSheet), isTrue);
    expect(post.rows.any((r) => r.account == Accounts.incomeSummary), isFalse);

    expect(book.revenuePaisa, 70000);
    expect(book.cogsPaisa, 42000);
    expect(book.netProfitPaisa, 70000 - 42000 - 5000 - 1000);
    expect(book.closingCapitalPaisa, 160000 + 22000);
    expect(book.balanceSheetBalances, isTrue);
    expect(book.totalAssetsPaisa, 145000 + 20000 + 57000);

    final capitalLedger =
        book.ledgers().firstWhere((g) => g.account == Accounts.capital);
    expect(capitalLedger.balance, -book.closingCapitalPaisa);

    expect(book.netCashFlowPaisa, 50000 - 5000);
    final byLabel = {
      for (final l in book.statements) '${l.section}|${l.label}': l
    };
    expect(byLabel['$isSection|Net profit']!.paisa, 22000);
    expect(byLabel['$cfSection|Cash and bank at end']!.paisa, 145000);
    expect(byLabel['$bsClaimsSection|Total liabilities and equity']!.paisa,
        byLabel['$bsAssetsSection|Total assets']!.paisa);
    expect(byLabel['$oeSection|Capital at end']!.paisa, 182000);

    final csv = accountingCsv(book, 'Ali Kiryana');
    expect(csv, contains('GENERAL JOURNAL'));
    expect(csv, contains('POST-CLOSING TRIAL BALANCE'));
    expect(csv, contains('Income statement,Net profit,220.00'));
  });

  test('a loss closes to capital on the debit side', () {
    final book = AccountingBook.build(
      periodLabel: 'Today',
      from: _day,
      to: _day,
      regular: [expenseEntry(_day, 'rent', 'Rent', 5000, null)!],
      closing: const ClosingBalances(
          cash: 0, digital: 0, receivable: 0, inventory: 0, payable: 0),
    );
    expect(book.netProfitPaisa, -5000);
    final last = book.closingEntries.last;
    expect(last.lines.first.account, Accounts.capital);
    expect(last.lines.first.debit, 5000);
    expect(book.postClosingTrialBalance.balanced, isTrue);
    expect(book.balanceSheetBalances, isTrue);
  });

  group('on the real schema', () {
    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await databaseFactory.setDatabasesPath(
          Directory.systemTemp.createTempSync('asks_accounts_').path);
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
      final sugar = await inv.addProduct(
          name: 'Sugar', unit: 'kg', pricePaisa: 13000, openingStock: 20);
      final aslam = await CustomerService()
          .addCustomer(name: 'Aslam', creditLimitPaisa: 500000);
      final sup = SupplierService();
      final abc = await sup.addSupplier(name: 'ABC Wholesale');
      await sup.addPurchase(supplierId: abc, lines: [
        PurchaseLineInput(productId: sugar, quantity: 10, unitCostPaisa: 10000),
      ]);
      await CashService().setOpeningCash(50000);
      await SaleService().saveSale(
        shopId: shop.shopId,
        userId: userId,
        customerName: 'Aslam',
        items: const [
          SaleItemInput(
              name: 'Sugar', quantity: 3, unit: 'kg', unitPricePaisa: 13000)
        ],
        payments: const {'cash': 19000, 'udhaar': 20000},
      );
      await PaymentService().recordCustomerPayment(
          customerId: aslam,
          amountPaisa: 5000,
          method: 'easypaisa',
          userId: userId);
      await ExpenseService()
          .addExpense(category: 'rent', amountPaisa: 15000, userId: userId);
      await inv.reduceStock(
          productId: sugar, quantity: 1, reason: 'damaged', note: 'Wet');
    });

    test('the books from the records balance', () async {
      final (book, report) =
          await AccountingService().load(ReportPeriod.today());
      expect(book.journal.every((e) => e.balanced), isTrue);
      expect(book.trialBalance.balanced, isTrue);
      expect(book.postClosingTrialBalance.balanced, isTrue);
      expect(book.balanceSheetBalances, isTrue);
      expect(book.revenuePaisa, 39000);
      expect(book.cogsPaisa, 30000);
      final types = book.regular.map((e) => e.type).toSet();
      expect(
          types,
          containsAll([
            EntryType.sale,
            EntryType.customerPayment,
            EntryType.expense,
            EntryType.purchase,
            EntryType.stockLoss,
            EntryType.ownerStock,
          ]));
      expect(book.totalAssetsPaisa, report.totalAssetsPaisa);
      expect(
          (await accountingPdf(book, 'Ali Kiryana')).length, greaterThan(1000));
    });

    test('Khata: edit a customer', () async {
      final s = CustomerService();
      final id = (await s.listCustomers()).single.id;
      await s.updateCustomer(
          customerId: id,
          name: 'Aslam Khan',
          phone: '03001234567',
          creditLimitPaisa: 300000);
      final c = await s.getCustomer(id);
      expect(c.name, 'Aslam Khan');
      expect(c.phone, '03001234567');
      expect(c.creditLimitPaisa, 300000);
      expect(c.balancePaisa, 15000);
      await s.addCustomer(name: 'Bilal', creditLimitPaisa: 0);
      expect(
          () => s.updateCustomer(
              customerId: id, name: 'bilal', creditLimitPaisa: 0),
          throwsA(isA<CustomerException>()));
    });
  });
}
