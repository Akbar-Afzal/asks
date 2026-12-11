// ASKS — The accounting cycle built from the shop's own records, in
// double entry, for the Formal Financial View (bank / lender):
//   1. General journal   every sale, payment, expense, purchase, supplier
//                        payment and stock loss as Dr / Cr entries, after
//                        an opening entry (balances brought forward)
//   2. Ledgers           every account with its running balance
//   3. Trial balance     debit balances = credit balances
//   4. Closing entries   revenue and expenses closed to the Income Summary,
//                        then to Owner's Capital
//   5. Post-closing TB   only balance-sheet accounts remain
//   6. Statements        income statement, owner's equity, balance sheet
//                        and cash flow, all from the same ledgers.
// Pure Dart; amounts are whole paisa.

import 'package:asks/core/utils/money.dart';
import 'package:asks/features/reports/models/financial_statement.dart'
    show StatementLine;

enum AccountType { asset, liability, equity, revenue, expense }

class Account {
  final String code;
  final String name;
  final AccountType type;
  const Account(this.code, this.name, this.type);

  /// Assets and expenses grow on the debit side.
  bool get debitNormal =>
      type == AccountType.asset || type == AccountType.expense;

  bool get isBalanceSheet =>
      type == AccountType.asset ||
      type == AccountType.liability ||
      type == AccountType.equity;

  String get title => '$code  $name';

  @override
  bool operator ==(Object other) => other is Account && other.code == code;

  @override
  int get hashCode => code.hashCode;
}

class Accounts {
  static const cash = Account('1000', 'Cash in hand', AccountType.asset);
  static const digital = Account('1010',
      'Bank and wallets (Easypaisa, JazzCash, Bank)', AccountType.asset);
  static const receivable =
      Account('1100', 'Accounts receivable (customers)', AccountType.asset);
  static const inventory =
      Account('1200', 'Inventory (stock)', AccountType.asset);
  static const payable =
      Account('2000', 'Accounts payable (suppliers)', AccountType.liability);
  static const capital = Account('3000', "Owner's capital", AccountType.equity);
  static const incomeSummary =
      Account('3900', 'Income summary', AccountType.equity);
  static const sales = Account('4000', 'Sales revenue', AccountType.revenue);
  static const cogs =
      Account('5000', 'Cost of goods sold', AccountType.expense);
  static const stockLoss =
      Account('5100', 'Stock loss (damaged / expired)', AccountType.expense);

  static const _expenseCodes = {
    'rent': '6000',
    'electricity': '6010',
    'transport': '6020',
    'wages': '6030',
    'maintenance': '6040',
    'other': '6090',
  };

  /// "Rent expense" etc.; any other category is filed under 6099.
  static Account expense(String category, String label) => Account(
      _expenseCodes[category] ?? '6099', '$label expense', AccountType.expense);

  /// Payment method -> cash or bank / wallet account.
  static Account forMethod(String method) => method == 'cash' ? cash : digital;
}

class JournalLine {
  final Account account;
  final int debit;
  final int credit;
  const JournalLine.dr(this.account, this.debit) : credit = 0;
  const JournalLine.cr(this.account, this.credit) : debit = 0;

  /// Debit minus credit.
  int get signed => debit - credit;
}

enum EntryKind { opening, regular, closing }

/// What a regular entry is, for the cash flow statement.
enum EntryType {
  opening,
  sale,
  customerPayment,
  expense,
  purchase,
  supplierPayment,
  supplierReceipt,
  supplierReturn,
  stockLoss,
  ownerStock,
  closing,
}

class JournalEntry {
  final int no;
  final DateTime date;
  final String description;
  final List<JournalLine> lines;
  final EntryKind kind;
  final EntryType type;

  const JournalEntry({
    required this.no,
    required this.date,
    required this.description,
    required this.lines,
    required this.kind,
    required this.type,
  });

  int get totalDebit => lines.fold(0, (s, l) => s + l.debit);
  int get totalCredit => lines.fold(0, (s, l) => s + l.credit);
  bool get balanced => totalDebit == totalCredit;

  JournalEntry numbered(int n) => JournalEntry(
      no: n,
      date: date,
      description: description,
      lines: lines,
      kind: kind,
      type: type);
}

/// Lines with a zero amount are dropped; returns null when nothing is left.
JournalEntry? entry(
    DateTime date, String description, EntryType type, List<JournalLine> lines,
    {EntryKind kind = EntryKind.regular}) {
  final kept = lines.where((l) => l.debit != 0 || l.credit != 0).toList();
  if (kept.isEmpty) return null;
  return JournalEntry(
      no: 0,
      date: date,
      description: description,
      lines: kept,
      kind: kind,
      type: type);
}

// ---- One entry per business event ----

/// Sale: Dr Cash / Bank / Receivable for each payment, Cr Sales;
/// Dr Cost of goods sold, Cr Inventory at the purchase cost.
JournalEntry? saleEntry(DateTime date, String? customer, int total,
    Map<String, int> payments, int costPaisa) {
  final dr = <Account, int>{};
  var paid = 0;
  for (final p in payments.entries) {
    final acc =
        p.key == 'udhaar' ? Accounts.receivable : Accounts.forMethod(p.key);
    dr[acc] = (dr[acc] ?? 0) + p.value;
    paid += p.value;
  }
  // Anything not covered by a payment row is still owed.
  if (paid < total) {
    dr[Accounts.receivable] = (dr[Accounts.receivable] ?? 0) + total - paid;
  }
  return entry(
      date, 'Sale${customer == null ? '' : ' to $customer'}', EntryType.sale, [
    for (final e in dr.entries) JournalLine.dr(e.key, e.value),
    JournalLine.cr(Accounts.sales, total),
    JournalLine.dr(Accounts.cogs, costPaisa),
    JournalLine.cr(Accounts.inventory, costPaisa),
  ]);
}

/// Udhaar paid back: Dr Cash / Bank, Cr Receivable.
JournalEntry? customerPaymentEntry(
    DateTime date, String? customer, Map<String, int> payments) {
  final total = payments.values.fold(0, (s, v) => s + v);
  return entry(
      date,
      'Udhaar received${customer == null ? '' : ' from $customer'}',
      EntryType.customerPayment, [
    for (final p in payments.entries)
      JournalLine.dr(Accounts.forMethod(p.key), p.value),
    JournalLine.cr(Accounts.receivable, total),
  ]);
}

/// Expense paid in cash: Dr (category) expense, Cr Cash.
JournalEntry? expenseEntry(DateTime date, String category, String label,
        int amount, String? note) =>
    entry(date, '$label${note == null || note.isEmpty ? '' : ' ($note)'}',
        EntryType.expense, [
      JournalLine.dr(Accounts.expense(category, label), amount),
      JournalLine.cr(Accounts.cash, amount),
    ]);

/// Stock bought on credit: Dr Inventory, Cr Payable (what was paid at the
/// time is a separate supplier payment).
JournalEntry? purchaseEntry(DateTime date, String supplier, int total) =>
    entry(date, 'Stock bought from $supplier', EntryType.purchase, [
      JournalLine.dr(Accounts.inventory, total),
      JournalLine.cr(Accounts.payable, total),
    ]);

/// direction: paid (Dr Payable, Cr Cash/Bank), received (Dr Cash/Bank,
/// Cr Payable) or return (Dr Payable, Cr Inventory).
JournalEntry? supplierEntry(DateTime date, String supplier, String direction,
    String method, int amount) {
  switch (direction) {
    case 'paid':
      return entry(date, 'Paid to $supplier', EntryType.supplierPayment, [
        JournalLine.dr(Accounts.payable, amount),
        JournalLine.cr(Accounts.forMethod(method), amount),
      ]);
    case 'received':
      return entry(date, 'Received from $supplier', EntryType.supplierReceipt, [
        JournalLine.dr(Accounts.forMethod(method), amount),
        JournalLine.cr(Accounts.payable, amount),
      ]);
    case 'return':
      return entry(
          date, 'Goods returned to $supplier', EntryType.supplierReturn, [
        JournalLine.dr(Accounts.payable, amount),
        JournalLine.cr(Accounts.inventory, amount),
      ]);
  }
  return null;
}

/// Damaged / expired: Dr Stock loss, Cr Inventory.
JournalEntry? stockLossEntry(
        DateTime date, String product, String reason, int value) =>
    entry(date, '$product ${reason == 'expired' ? 'expired' : 'damaged'}',
        EntryType.stockLoss, [
      JournalLine.dr(Accounts.stockLoss, value),
      JournalLine.cr(Accounts.inventory, value),
    ]);

/// Stock added without a purchase (opening stock, stock in, correction):
/// treated as stock brought in (or taken out) by the owner.
JournalEntry? ownerStockEntry(DateTime date, String product, int value) =>
    value >= 0
        ? entry(date, '$product stock added by owner', EntryType.ownerStock, [
            JournalLine.dr(Accounts.inventory, value),
            JournalLine.cr(Accounts.capital, value),
          ])
        : entry(date, '$product stock corrected (less)', EntryType.ownerStock, [
            JournalLine.dr(Accounts.capital, -value),
            JournalLine.cr(Accounts.inventory, -value),
          ]);

/// Balances at the end of the period (today), from the shop's records.
class ClosingBalances {
  final int cash;
  final int digital;
  final int receivable;
  final int inventory;

  /// Owed to suppliers less advances paid to them.
  final int payable;

  const ClosingBalances({
    required this.cash,
    required this.digital,
    required this.receivable,
    required this.inventory,
    required this.payable,
  });

  /// Signed (debit - credit) balance of each balance-sheet account.
  Map<Account, int> get signed => {
        Accounts.cash: cash,
        Accounts.digital: digital,
        Accounts.receivable: receivable,
        Accounts.inventory: inventory,
        Accounts.payable: -payable,
      };
}

class LedgerPosting {
  final DateTime date;
  final int entryNo;
  final String description;
  final int debit;
  final int credit;

  /// Debit - credit after this posting.
  final int balance;

  const LedgerPosting(this.date, this.entryNo, this.description, this.debit,
      this.credit, this.balance);
}

class Ledger {
  final Account account;
  final List<LedgerPosting> postings;
  const Ledger(this.account, this.postings);

  int get totalDebit => postings.fold(0, (s, p) => s + p.debit);
  int get totalCredit => postings.fold(0, (s, p) => s + p.credit);
  int get balance => totalDebit - totalCredit;
}

class TrialBalanceRow {
  final Account account;
  final int debit;
  final int credit;
  const TrialBalanceRow(this.account, this.debit, this.credit);
}

class TrialBalance {
  final List<TrialBalanceRow> rows;
  const TrialBalance(this.rows);

  int get totalDebit => rows.fold(0, (s, r) => s + r.debit);
  int get totalCredit => rows.fold(0, (s, r) => s + r.credit);
  bool get balanced => totalDebit == totalCredit;
}

int _codeOrder(Account a, Account b) => a.code.compareTo(b.code);

/// Section names of the statements tab.
const isSection = 'Income statement';
const oeSection = "Statement of owner's equity";
const bsAssetsSection = 'Balance sheet: assets';
const bsClaimsSection = 'Balance sheet: liabilities and equity';
const cfSection = 'Cash flow statement';

/// The whole cycle for one period.
class AccountingBook {
  final String periodLabel;
  final DateTime from;
  final DateTime to;

  /// Opening entry + every regular entry, numbered, oldest first.
  final List<JournalEntry> journal;
  final List<JournalEntry> closingEntries;

  AccountingBook._(
      this.periodLabel, this.from, this.to, this.journal, this.closingEntries);

  /// [regular] in any order; the opening entry brings forward the balances
  /// the shop had before the period (closing balances less the period's
  /// movements), with Owner's capital as the balancing figure.
  factory AccountingBook.build({
    required String periodLabel,
    required DateTime from,
    required DateTime to,
    required List<JournalEntry> regular,
    required ClosingBalances closing,
  }) {
    final sorted = [...regular]..sort((a, b) => a.date.compareTo(b.date));
    final movement = <Account, int>{};
    for (final e in sorted) {
      for (final l in e.lines) {
        movement[l.account] = (movement[l.account] ?? 0) + l.signed;
      }
    }
    final openLines = <JournalLine>[];
    var net = 0;
    for (final b in closing.signed.entries) {
      final open = b.value - (movement[b.key] ?? 0);
      net += open;
      if (open > 0) openLines.add(JournalLine.dr(b.key, open));
      if (open < 0) openLines.add(JournalLine.cr(b.key, -open));
    }
    if (net > 0) openLines.add(JournalLine.cr(Accounts.capital, net));
    if (net < 0) openLines.add(JournalLine.dr(Accounts.capital, -net));
    final opening = entry(
        from, 'Opening balances brought forward', EntryType.opening, openLines,
        kind: EntryKind.opening);
    final journal = <JournalEntry>[];
    var n = 1;
    if (opening != null) journal.add(opening.numbered(n++));
    for (final e in sorted) {
      journal.add(e.numbered(n++));
    }

    // Closing entries from the trial balance.
    final bal = _balances(journal);
    final revenue = bal.entries
        .where((e) => e.key.type == AccountType.revenue && e.value != 0)
        .toList()
      ..sort((a, b) => _codeOrder(a.key, b.key));
    final expenses = bal.entries
        .where((e) => e.key.type == AccountType.expense && e.value != 0)
        .toList()
      ..sort((a, b) => _codeOrder(a.key, b.key));
    final totalRevenue = revenue.fold(0, (s, e) => s - e.value);
    final totalExpenses = expenses.fold(0, (s, e) => s + e.value);
    final profit = totalRevenue - totalExpenses;
    final closingEntries = <JournalEntry?>[
      entry(
          to,
          'Close revenue to income summary',
          EntryType.closing,
          [
            for (final e in revenue) JournalLine.dr(e.key, -e.value),
            JournalLine.cr(Accounts.incomeSummary, totalRevenue),
          ],
          kind: EntryKind.closing),
      entry(
          to,
          'Close expenses to income summary',
          EntryType.closing,
          [
            JournalLine.dr(Accounts.incomeSummary, totalExpenses),
            for (final e in expenses) JournalLine.cr(e.key, e.value),
          ],
          kind: EntryKind.closing),
      entry(
          to,
          profit >= 0
              ? "Close net profit to owner's capital"
              : "Close net loss to owner's capital",
          EntryType.closing,
          profit >= 0
              ? [
                  JournalLine.dr(Accounts.incomeSummary, profit),
                  JournalLine.cr(Accounts.capital, profit),
                ]
              : [
                  JournalLine.dr(Accounts.capital, -profit),
                  JournalLine.cr(Accounts.incomeSummary, -profit),
                ],
          kind: EntryKind.closing),
    ].whereType<JournalEntry>().toList();
    return AccountingBook._(periodLabel, from, to, journal, [
      for (final (i, e) in closingEntries.indexed)
        e.numbered(journal.length + i + 1),
    ]);
  }

  static Map<Account, int> _balances(Iterable<JournalEntry> entries) {
    final out = <Account, int>{};
    for (final e in entries) {
      for (final l in e.lines) {
        out[l.account] = (out[l.account] ?? 0) + l.signed;
      }
    }
    return out;
  }

  List<JournalEntry> get regular =>
      journal.where((e) => e.kind == EntryKind.regular).toList();

  JournalEntry? get openingEntry =>
      journal.where((e) => e.kind == EntryKind.opening).firstOrNull;

  /// Every account used in the journal (closing entries included), each
  /// with its postings and running balance.
  List<Ledger> ledgers({bool includeClosing = true}) {
    final all = [...journal, if (includeClosing) ...closingEntries];
    final byAccount = <Account, List<LedgerPosting>>{};
    final running = <Account, int>{};
    for (final e in all) {
      for (final l in e.lines) {
        final b = (running[l.account] ?? 0) + l.signed;
        running[l.account] = b;
        (byAccount[l.account] ??= []).add(
            LedgerPosting(e.date, e.no, e.description, l.debit, l.credit, b));
      }
    }
    final keys = byAccount.keys.toList()..sort(_codeOrder);
    return [for (final a in keys) Ledger(a, byAccount[a]!)];
  }

  static TrialBalance _tb(Map<Account, int> bal) {
    final keys = bal.keys.where((a) => bal[a] != 0).toList()..sort(_codeOrder);
    return TrialBalance([
      for (final a in keys)
        TrialBalanceRow(
            a, bal[a]! > 0 ? bal[a]! : 0, bal[a]! < 0 ? -bal[a]! : 0),
    ]);
  }

  /// Before closing: every account.
  TrialBalance get trialBalance => _tb(_balances(journal));

  /// After closing: only assets, liabilities and capital.
  TrialBalance get postClosingTrialBalance =>
      _tb(_balances([...journal, ...closingEntries]));

  Map<Account, int> get _preClosing => _balances(journal);

  int _bal(Account a) => _preClosing[a] ?? 0;

  int get revenuePaisa => -_preClosing.entries
      .where((e) => e.key.type == AccountType.revenue)
      .fold(0, (s, e) => s + e.value);

  int get cogsPaisa => _bal(Accounts.cogs);
  int get grossProfitPaisa => revenuePaisa - cogsPaisa;

  /// Operating expenses (everything but cost of goods sold), by account.
  List<MapEntry<Account, int>> get operatingExpenses => _preClosing.entries
      .where((e) =>
          e.key.type == AccountType.expense &&
          e.key != Accounts.cogs &&
          e.value != 0)
      .toList()
    ..sort((a, b) => _codeOrder(a.key, b.key));

  int get operatingExpensesPaisa =>
      operatingExpenses.fold(0, (s, e) => s + e.value);

  int get netProfitPaisa => grossProfitPaisa - operatingExpensesPaisa;

  int _openingSigned(Account a) =>
      openingEntry?.lines
          .where((l) => l.account == a)
          .fold<int>(0, (s, l) => s + l.signed) ??
      0;

  int get openingCapitalPaisa => -_openingSigned(Accounts.capital);

  /// Stock brought in (+) or taken out (-) by the owner in the period.
  int get ownerStockPaisa => -regular
      .expand((e) => e.lines)
      .where((l) => l.account == Accounts.capital)
      .fold(0, (s, l) => s + l.signed);

  int get closingCapitalPaisa =>
      openingCapitalPaisa + ownerStockPaisa + netProfitPaisa;

  Map<Account, int> get _post => _balances([...journal, ...closingEntries]);

  int get totalAssetsPaisa => _post.entries
      .where((e) => e.key.type == AccountType.asset)
      .fold(0, (s, e) => s + e.value);

  int get totalLiabilitiesPaisa => -_post.entries
      .where((e) => e.key.type == AccountType.liability)
      .fold(0, (s, e) => s + e.value);

  int _cash(Iterable<JournalLine> lines) => lines
      .where((l) => l.account == Accounts.cash || l.account == Accounts.digital)
      .fold(0, (s, l) => s + l.signed);

  int get openingCashPaisa =>
      openingEntry == null ? 0 : _cash(openingEntry!.lines);

  /// Money in (+) / out (-) of cash and bank per kind of entry.
  Map<EntryType, int> get cashByType {
    final out = <EntryType, int>{};
    for (final e in regular) {
      final c = _cash(e.lines);
      if (c != 0) out[e.type] = (out[e.type] ?? 0) + c;
    }
    return out;
  }

  int get netCashFlowPaisa => cashByType.values.fold(0, (s, v) => s + v);

  /// The four statements as lines (same layout as the summary screen).
  List<StatementLine> get statements {
    final cf = cashByType;
    const cfLabels = {
      EntryType.sale: 'Cash received from sales',
      EntryType.customerPayment: 'Udhaar collected from customers',
      EntryType.supplierReceipt: 'Received from suppliers',
      EntryType.expense: 'Expenses paid',
      EntryType.supplierPayment: 'Paid to suppliers',
    };
    final post = _post;
    final assets = post.entries
        .where((e) => e.key.type == AccountType.asset)
        .toList()
      ..sort((a, b) => _codeOrder(a.key, b.key));
    final payable = -(post[Accounts.payable] ?? 0);
    return [
      StatementLine(isSection, 'Sales revenue', revenuePaisa),
      StatementLine(isSection, 'Cost of goods sold', cogsPaisa, minus: true),
      StatementLine(isSection, 'Gross profit', grossProfitPaisa, total: true),
      for (final e in operatingExpenses)
        StatementLine(isSection, e.key.name, e.value,
            minus: true, indent: true),
      StatementLine(
          isSection, 'Total operating expenses', operatingExpensesPaisa,
          minus: true),
      StatementLine(isSection, netProfitPaisa < 0 ? 'Net loss' : 'Net profit',
          netProfitPaisa,
          total: true),
      StatementLine(oeSection, 'Capital at start', openingCapitalPaisa),
      if (ownerStockPaisa != 0)
        StatementLine(oeSection, 'Stock brought in by owner', ownerStockPaisa),
      StatementLine(
          oeSection,
          netProfitPaisa < 0 ? 'Less net loss' : 'Add net profit',
          netProfitPaisa.abs(),
          minus: netProfitPaisa < 0),
      StatementLine(oeSection, 'Capital at end', closingCapitalPaisa,
          total: true),
      for (final e in assets)
        StatementLine(bsAssetsSection, e.key.name, e.value),
      StatementLine(bsAssetsSection, 'Total assets', totalAssetsPaisa,
          total: true),
      StatementLine(bsClaimsSection, Accounts.payable.name, payable),
      StatementLine(bsClaimsSection, 'Total liabilities', totalLiabilitiesPaisa,
          total: true),
      StatementLine(bsClaimsSection, "Owner's capital", closingCapitalPaisa),
      StatementLine(bsClaimsSection, 'Total liabilities and equity',
          totalLiabilitiesPaisa + closingCapitalPaisa,
          total: true),
      for (final t in cfLabels.keys)
        if (cf[t] != null)
          StatementLine(cfSection, cfLabels[t]!, cf[t]!.abs(),
              minus: cf[t]! < 0, indent: true),
      StatementLine(cfSection, 'Net cash from operations', netCashFlowPaisa,
          total: true),
      StatementLine(cfSection, 'Cash and bank at start', openingCashPaisa),
      StatementLine(cfSection, 'Cash and bank at end',
          openingCashPaisa + netCashFlowPaisa,
          total: true),
    ];
  }

  /// Assets = liabilities + capital after closing.
  bool get balanceSheetBalances =>
      totalAssetsPaisa == totalLiabilitiesPaisa + closingCapitalPaisa;
}

/// "Rs. 1,000" or "" for zero (journal / ledger columns).
String amountOrBlank(int paisa) => paisa == 0 ? '' : formatRupees(paisa);

/// A balance with its side: "Rs. 500 Dr" / "Rs. 200 Cr".
String balanceText(int signed) => signed == 0
    ? formatRupees(0)
    : '${formatRupees(signed.abs())} ${signed > 0 ? 'Dr' : 'Cr'}';

/// The accounting notes for the bank.
const accountingNotes = [
  'Prepared from the shop\'s own records in ASKS by double entry. Not audited.',
  'This report is not automatically accepted by any bank or lender.',
  'Opening balances are brought forward from the balances on record, less '
      'the movements of the period; Owner\'s capital is the balancing figure.',
  'Cost of goods sold and stock losses use each product\'s latest purchase '
      'cost (sale price when none is recorded).',
  'Owner withdrawals and loans are not recorded in ASKS.',
];
