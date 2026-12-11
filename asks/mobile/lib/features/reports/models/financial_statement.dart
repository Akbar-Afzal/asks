// ASKS — Formal Financial View lines (paper Screen 10, Requirement 19).
// One list used by the screen, the PDF and the CSV, so all three show the
// same numbers. Pure Dart.

import 'package:asks/core/utils/money.dart';
import 'package:asks/features/expenses/models/expense_model.dart'
    show expenseCategoryLabel;
import 'package:asks/features/reports/models/financials.dart';

class StatementLine {
  final String section;
  final String label;
  final int paisa;
  final bool total;

  /// Shown in brackets: an amount taken away (cost, expenses).
  final bool minus;

  /// A detail line under a total (e.g. one expense category).
  final bool indent;

  const StatementLine(this.section, this.label, this.paisa,
      {this.total = false, this.minus = false, this.indent = false});
}

const incomeSection = 'Income statement';
const expensesSection = 'Expenses schedule';
const assetsSection = 'Balance sheet: assets';
const liabilitiesSection = 'Balance sheet: liabilities';
const capitalSection = "Balance sheet: owner's capital";
const cashFlowSection = 'Cash flow statement';
const equitySection = "Statement of owner's equity";

/// The statements a shopkeeper can pick on the screen, each with its
/// sections in order.
const statementGroups = <String, List<String>>{
  'Income statement': [incomeSection, expensesSection],
  'Balance sheet': [assetsSection, liabilitiesSection, capitalSection],
  'Cash flow': [cashFlowSection],
  "Owner's equity": [equitySection],
};

/// Sales paid at once (cash + digital), i.e. not given on Udhaar.
int paidSalesPaisa(ReportData d) => d.salesPaisa - d.udhaarGivenPaisa;

int moneyInPaisa(ReportData d) =>
    paidSalesPaisa(d) + d.udhaarRecoveredPaisa + d.receivedFromSuppliersPaisa;

int moneyOutPaisa(ReportData d) => d.paidToSuppliersPaisa + d.expensesPaisa;

int netCashFlowPaisa(ReportData d) => moneyInPaisa(d) - moneyOutPaisa(d);

/// "Rent (60% of expenses)"
String _share(int part, int whole) =>
    whole <= 0 ? '' : ' (${(part * 100 / whole).round()}% of expenses)';

/// A real statement in two parts:
///   Income statement: Sales revenue - Cost of sales = Gross profit
///     - Expenses = Net profit; Expenses schedule (each category, share)
///   Balance sheet (today): Assets (cash, digital, receivables, supplier
///     advances, stock) - Liabilities (payables) = Owner's capital.
List<StatementLine> statementLines(ReportData d) => [
      StatementLine(incomeSection, 'Sales revenue', d.salesPaisa),
      StatementLine(incomeSection, 'Cost of sales', d.cost.costPaisa,
          minus: true),
      StatementLine(incomeSection, 'Gross profit', d.grossProfitPaisa,
          total: true),
      StatementLine(incomeSection, 'Expenses', d.expensesPaisa, minus: true),
      StatementLine(incomeSection, 'Net profit', d.netProfitPaisa, total: true),
      // Expenses in detail, largest first, with each one's share.
      for (final e
          in (d.expensesByCategory.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value))))
        StatementLine(
            expensesSection,
            '${expenseCategoryLabel(e.key)}${_share(e.value, d.expensesPaisa)}',
            e.value,
            indent: true),
      StatementLine(expensesSection, 'Total expenses', d.expensesPaisa,
          total: true),
      if (d.salesPaisa > 0)
        StatementLine(
            expensesSection,
            'Expenses are ${(d.expensesPaisa * 100 / d.salesPaisa).toStringAsFixed(1)}% '
            'of sales revenue',
            d.expensesPaisa,
            indent: true),
      StatementLine(assetsSection, 'Cash in hand', d.cashInHandPaisa),
      StatementLine(assetsSection, 'Digital (Easypaisa, JazzCash, Bank)',
          d.digitalBalancePaisa),
      StatementLine(
          assetsSection, 'Receivables (customer Udhaar)', d.receivablesPaisa),
      if (d.supplierAdvancesPaisa > 0)
        StatementLine(assetsSection, 'Supplier advances (owed to shop)',
            d.supplierAdvancesPaisa),
      StatementLine(assetsSection, 'Stock value', d.stock.valuePaisa),
      StatementLine(assetsSection, 'Total assets', d.totalAssetsPaisa,
          total: true),
      StatementLine(
          liabilitiesSection, 'Payables (owed to suppliers)', d.payablesPaisa),
      StatementLine(
          liabilitiesSection, 'Total liabilities', d.totalLiabilitiesPaisa,
          total: true),
      StatementLine(capitalSection, 'Total assets', d.totalAssetsPaisa),
      StatementLine(
          capitalSection, 'Less total liabilities', d.totalLiabilitiesPaisa,
          minus: true),
      StatementLine(
          capitalSection, "Owner's capital (net worth)", d.ownersCapitalPaisa,
          total: true),
      // Cash flow: money that really came in and went out in the period.
      StatementLine(cashFlowSection, 'Sales paid at once (cash + digital)',
          paidSalesPaisa(d)),
      StatementLine(
          cashFlowSection, 'Udhaar collected', d.udhaarRecoveredPaisa),
      if (d.receivedFromSuppliersPaisa > 0)
        StatementLine(cashFlowSection, 'Received from suppliers',
            d.receivedFromSuppliersPaisa),
      StatementLine(cashFlowSection, 'Total money in', moneyInPaisa(d),
          total: true),
      StatementLine(
          cashFlowSection, 'Paid to suppliers', d.paidToSuppliersPaisa,
          minus: true),
      StatementLine(cashFlowSection, 'Expenses paid', d.expensesPaisa,
          minus: true),
      StatementLine(cashFlowSection, 'Total money out', moneyOutPaisa(d),
          total: true, minus: true),
      StatementLine(cashFlowSection, 'Net cash flow', netCashFlowPaisa(d),
          total: true),
      // Owner's equity: start + profit = end (withdrawals not recorded).
      StatementLine(equitySection, 'Capital at start of period',
          d.ownersCapitalPaisa - d.netProfitPaisa),
      StatementLine(
          equitySection,
          d.netProfitPaisa < 0
              ? 'Net loss of the period'
              : 'Net profit of the period',
          d.netProfitPaisa),
      StatementLine(
          equitySection, 'Capital at end of period', d.ownersCapitalPaisa,
          total: true),
    ];

/// Requirement 19: "The system will not claim that a generated report is
/// automatically accepted by a bank." Plus how the numbers were made.
List<String> statementNotes(ReportData d) => [
      'Prepared from the shop\'s own records in ASKS. Not audited.',
      'This report is not automatically accepted by any bank or lender.',
      'Cost of sales uses each product\'s latest purchase cost.',
      'Cash in hand = today\'s opening cash (or the last Day Summary count) '
          '+ cash in - cash out today. Digital = money received in '
          'Easypaisa, JazzCash and Bank less supplier payments from them; '
          'personal withdrawals are not recorded.',
      "Owner's capital = total assets - total liabilities.",
      'Cash flow and owner\'s equity do not include owner withdrawals or '
          'loans, as these are not recorded.',
      if (d.cost.revenueWithoutCostPaisa > 0)
        '${formatRupees(d.cost.revenueWithoutCostPaisa)} of sales are of '
            'products with no purchase cost; their cost is not included, so '
            'the real profit may be lower.',
      if (d.stock.atSalePriceCount > 0)
        '${d.stock.atSalePriceCount} product(s) have no purchase cost and '
            'are valued at sale price.',
    ];

/// "(Rs. 1,000)" for an amount taken away; negative totals keep "-".
String statementAmount(StatementLine l) =>
    l.minus ? '(${formatRupees(l.paisa)})' : formatRupees(l.paisa);

String _csvField(String v) =>
    RegExp(r'[",\n]').hasMatch(v) ? '"${v.replaceAll('"', '""')}"' : v;

/// Paper Screen 10 "Export CSV": plain numbers in rupees (2 decimals) so a
/// spreadsheet can add them up.
String statementCsv(ReportData d, String shopName) {
  String rupees(int paisa) => (paisa / 100).toStringAsFixed(2);
  final rows = <List<String>>[
    ['Shop', shopName],
    ['Period', '${d.period.label} (${d.period.range})'],
    [],
    ['Section', 'Item', 'Amount (Rs.)'],
    for (final l in statementLines(d))
      [l.section, l.label, rupees(l.minus ? -l.paisa : l.paisa)],
    [],
    for (final n in statementNotes(d)) ['Note', n],
  ];
  return '${rows.map((r) => r.map(_csvField).join(',')).join('\r\n')}\r\n';
}
