import 'package:flutter/material.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/accounting/models/accounting.dart';
import 'package:asks/features/accounting/services/accounting_export.dart';
import 'package:asks/features/accounting/services/accounting_service.dart';
import 'package:asks/features/reports/models/financial_statement.dart';
import 'package:asks/features/reports/models/financials.dart';
import 'package:asks/features/reports/screens/period_chips.dart';
import 'package:asks/features/reports/screens/report_charts.dart';
import 'package:asks/features/reports/screens/reports_screen.dart';
import 'package:asks/features/reports/screens/view_switch.dart';
import 'package:asks/features/reports/services/export_service.dart';
import 'package:asks/features/reports/services/report_service.dart';

/// Paper Screen 10: Formal Financial View (for Owner / Bank / Loan), the
/// full accounting cycle in tabs:
///   Summary | Journal | Ledgers | Trial balance | Closing |
///   Post-closing | Statements        [ Export PDF ] [ Export CSV ]
/// Requirement 19: the same recorded data in a formal format, with the
/// note that it is not automatically accepted by a bank.
class FinancialViewScreen extends StatefulWidget {
  const FinancialViewScreen({super.key, required this.initial});

  final ReportPeriod initial;

  @override
  State<FinancialViewScreen> createState() => _FinancialViewScreenState();
}

const _purple = Color(0xFF8E44AD);
const _red = Color(0xFFD32F2F);

class _FinancialViewScreenState extends State<FinancialViewScreen> {
  final _export = ExportService();
  late ReportPeriod _period = widget.initial;
  AccountingBook? _book;
  String _shopName = '';
  bool _exporting = false;
  String? _error;

  static const _tabs = [
    'Summary',
    'Journal',
    'Ledgers',
    'Trial balance',
    'Closing',
    'Post-closing',
    'Statements',
  ];

  static const _sectionLook = {
    isSection: (Icons.receipt_long_rounded, AppColors.seed),
    oeSection: (Icons.savings_rounded, _purple),
    bsAssetsSection: (Icons.account_balance_wallet_rounded, AppColors.bank),
    bsClaimsSection: (Icons.request_quote_rounded, _red),
    cfSection: (Icons.swap_vert_rounded, AppColors.cash),
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final info = await ReportService().shopInfo();
      final (book, _) = await AccountingService().load(_period);
      if (!mounted) return;
      setState(() {
        _shopName = info.name;
        _book = book;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load: $e');
    }
  }

  Future<void> _exportFile({required bool pdf}) async {
    final b = _book;
    if (b == null) return;
    setState(() {
      _exporting = true;
      _error = null;
    });
    try {
      final name = 'ASKS_accounts_${_period.fromSql}_${_period.toSql}'
          '.${pdf ? 'pdf' : 'csv'}';
      final bytes = pdf
          ? await accountingPdf(b, _shopName)
          : accountingCsvBytes(b, _shopName);
      await _export.share(bytes, name, pdf ? 'application/pdf' : 'text/csv');
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not export: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _toSimple() => Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => ReportsScreen(isOwner: true, initial: _period)));

  // ---------- pieces ----------

  static const _num = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);

  Widget _line(StatementLine l) {
    final negative = l.total && l.paisa < 0;
    final style = _num.copyWith(
      fontSize: l.total ? 16 : (l.indent ? 14 : 15),
      fontWeight: l.total ? FontWeight.w700 : FontWeight.w400,
      color: negative
          ? Colors.red.shade700
          : l.indent
              ? AppColors.muted
              : AppColors.ink,
    );
    return Container(
      padding: EdgeInsets.fromLTRB(l.indent ? 14 : 0, 7, 0, 7),
      decoration: l.total
          ? BoxDecoration(
              border: Border(
                top: BorderSide(color: AppColors.ink, width: 0.8),
                bottom: BorderSide(color: AppColors.ink, width: 2),
              ),
            )
          : BoxDecoration(
              border: Border(
                  bottom: BorderSide(color: Colors.grey.shade200, width: 1))),
      child: Row(children: [
        Expanded(child: Text(l.label, style: style)),
        const SizedBox(width: 8),
        Text(statementAmount(l), style: style),
      ]),
    );
  }

  Widget _kpi(String label, int paisa, IconData icon, Color color) {
    return Expanded(
      child: Card(
        margin: const EdgeInsets.all(4),
        elevation: 1,
        shadowColor: Colors.black12,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconCircle(icon: icon, color: color, size: 34),
              const SizedBox(height: 8),
              Text(label,
                  style: TextStyle(fontSize: 13, color: AppColors.muted)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(formatRupees(paisa),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color:
                            paisa < 0 ? Colors.red.shade700 : AppColors.ink)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _balancedBadge(bool ok, String text) =>
      Pill(ok ? '$text: balanced' : '$text: not balanced',
          color: ok ? AppColors.cash : _red,
          icon: ok ? Icons.verified_rounded : Icons.error_rounded);

  /// A header row + rows of (left text, debit, credit) in a card.
  Widget _drCrTable(List<(String, int, int, bool)> rows,
      {String left = 'Account', bool totalRow = true}) {
    final head = TextStyle(
        fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.muted);
    final dr = rows.fold(0, (s, r) => s + r.$2);
    final cr = rows.fold(0, (s, r) => s + r.$3);
    TableRow row(String a, String d, String c,
            {bool bold = false, bool indent = false, Color? bg}) =>
        TableRow(
          decoration: BoxDecoration(
            color: bg,
            border: Border(
                bottom: BorderSide(color: Colors.grey.shade200, width: 1)),
          ),
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(indent ? 22 : 4, 8, 4, 8),
              child: Text(a,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
            ),
            for (final v in [d, c])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Text(v,
                    textAlign: TextAlign.right,
                    style: _num.copyWith(
                        fontSize: 14,
                        fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
              ),
          ],
        );
    return Table(
      columnWidths: const {
        0: FlexColumnWidth(3),
        1: FlexColumnWidth(1.6),
        2: FlexColumnWidth(1.6),
      },
      children: [
        TableRow(
          decoration: BoxDecoration(
              color: AppColors.seed.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8)),
          children: [
            Padding(
                padding: const EdgeInsets.all(6),
                child: Text(left, style: head)),
            Padding(
                padding: EdgeInsets.all(6),
                child: Text('Debit', textAlign: TextAlign.right, style: head)),
            Padding(
                padding: EdgeInsets.all(6),
                child: Text('Credit', textAlign: TextAlign.right, style: head)),
          ],
        ),
        for (final r in rows)
          row(r.$1, amountOrBlank(r.$2), amountOrBlank(r.$3), indent: r.$4),
        if (totalRow)
          row('Total', formatRupees(dr), formatRupees(cr),
              bold: true, bg: Colors.grey.shade100),
      ],
    );
  }

  Widget _entryCard(JournalEntry e) {
    final color = switch (e.kind) {
      EntryKind.opening => _purple,
      EntryKind.closing => AppColors.udhaar,
      EntryKind.regular => AppColors.seed,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      shadowColor: Colors.black12,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Pill('#${e.no}', color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(e.description,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
              ),
              Text(ReportPeriod.sqlDate(e.date),
                  style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
            ]),
            const SizedBox(height: 6),
            _drCrTable([
              for (final l in e.lines)
                (l.account.name, l.debit, l.credit, l.credit > 0),
            ], totalRow: e.lines.length > 2),
          ],
        ),
      ),
    );
  }

  Widget _list(List<Widget> children) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: children,
      );

  Widget _tabHeader(String title, String sub, IconData icon) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          IconCircle(icon: icon, color: AppColors.seed, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700)),
                Text(sub,
                    style: TextStyle(fontSize: 13, color: AppColors.muted)),
              ],
            ),
          ),
        ]),
      );

  // ---------- tabs ----------

  Widget _summary(BuildContext tabs, AccountingBook b) {
    const steps = [
      ('Journal', Icons.edit_note_rounded),
      ('Ledgers', Icons.menu_book_rounded),
      ('Trial balance', Icons.balance_rounded),
      ('Closing', Icons.lock_clock_rounded),
      ('Post-closing', Icons.fact_check_rounded),
      ('Statements', Icons.description_rounded),
    ];
    final tb = b.trialBalance;
    final post = b.postClosingTrialBalance;
    return _list([
      HeroCard(
        margin: const EdgeInsets.only(bottom: 4),
        label: 'Accounts: ${b.periodLabel}',
        value: _shopName,
        trailing: const Icon(Icons.account_balance_rounded,
            color: Colors.white70, size: 36),
      ),
      Wrap(spacing: 6, runSpacing: 6, children: [
        _balancedBadge(tb.balanced, 'Trial balance'),
        _balancedBadge(b.balanceSheetBalances, 'Balance sheet'),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        _kpi("Owner's capital", b.closingCapitalPaisa, Icons.savings_rounded,
            _purple),
        _kpi(b.netProfitPaisa < 0 ? 'Net loss' : 'Net profit', b.netProfitPaisa,
            Icons.trending_up_rounded, AppColors.cash),
      ]),
      Row(children: [
        _kpi('Total assets', b.totalAssetsPaisa,
            Icons.account_balance_wallet_rounded, AppColors.bank),
        _kpi('Liabilities', b.totalLiabilitiesPaisa,
            Icons.request_quote_rounded, Colors.red.shade600),
      ]),
      Row(children: [
        _kpi('Revenue', b.revenuePaisa, Icons.point_of_sale_rounded,
            AppColors.seed),
        _kpi('Net cash flow', b.netCashFlowPaisa, Icons.swap_vert_rounded,
            AppColors.cash),
      ]),
      SectionCard(
        title: 'Accounting cycle',
        icon: Icons.autorenew_rounded,
        children: [
          for (final (i, s) in steps.indexed)
            InkWell(
              onTap: () => DefaultTabController.of(tabs).animateTo(i + 1),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: AppColors.seed,
                    child: Text('${i + 1}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 10),
                  Icon(s.$2, size: 20, color: AppColors.muted),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(s.$1, style: const TextStyle(fontSize: 15))),
                  Text(
                      switch (i) {
                        0 => '${b.journal.length} entries',
                        1 => '${b.ledgers().length} accounts',
                        2 => formatRupees(tb.totalDebit),
                        3 => '${b.closingEntries.length} entries',
                        4 => formatRupees(post.totalDebit),
                        _ => '4 statements',
                      },
                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                  Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                ]),
              ),
            ),
        ],
      ),
      SectionCard(
        title: 'What the business owns',
        icon: Icons.donut_large_rounded,
        color: AppColors.bank,
        children: [
          DonutWithLegend(centerLabel: 'assets', slices: [
            for (final (i, r) in post.rows
                .where((r) => r.account.type == AccountType.asset)
                .indexed)
              ChartSlice(r.account.name.split(' (').first, r.debit,
                  chartPalette[i % chartPalette.length]),
          ]),
        ],
      ),
      if (b.operatingExpenses.isNotEmpty)
        SectionCard(
          title: 'Where the money was spent',
          icon: Icons.pie_chart_rounded,
          color: Colors.red.shade600,
          children: [
            DonutWithLegend(centerLabel: 'expenses', slices: [
              for (final (i, e) in b.operatingExpenses.indexed)
                ChartSlice(e.key.name, e.value,
                    chartPalette[(i + 3) % chartPalette.length]),
            ]),
          ],
        ),
    ]);
  }

  Widget _journal(AccountingBook b) => _list([
        _tabHeader(
            'General journal',
            '${b.journal.length} entries, oldest first',
            Icons.edit_note_rounded),
        if (b.journal.isEmpty)
          const EmptyState('No entries in this period.')
        else
          for (final e in b.journal) _entryCard(e),
      ]);

  Widget _ledgers(AccountingBook b) {
    final ledgers = b.ledgers(includeClosing: false);
    return _list([
      _tabHeader('Ledgers', 'Every account with its running balance',
          Icons.menu_book_rounded),
      for (final g in ledgers)
        Card(
          margin: const EdgeInsets.only(bottom: 10),
          elevation: 1,
          shadowColor: Colors.black12,
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            shape: const Border(),
            title: Text(g.account.name,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            subtitle: Text(
                '${g.account.code} · ${g.postings.length} posting(s)',
                style: const TextStyle(fontSize: 12.5)),
            trailing: Text(balanceText(g.balance),
                style: _num.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.seed)),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            children: [
              for (final p in g.postings)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                      border: Border(
                          bottom: BorderSide(color: Colors.grey.shade200))),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.description,
                              style: const TextStyle(fontSize: 14)),
                          Text(
                              '#${p.entryNo} · ${ReportPeriod.sqlDate(p.date)}',
                              style: TextStyle(
                                  fontSize: 12, color: AppColors.muted)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                            p.debit > 0
                                ? 'Dr ${formatRupees(p.debit)}'
                                : 'Cr ${formatRupees(p.credit)}',
                            style: _num.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: p.debit > 0
                                    ? AppColors.bank
                                    : AppColors.udhaar)),
                        Text(balanceText(p.balance),
                            style: _num.copyWith(
                                fontSize: 12, color: AppColors.muted)),
                      ],
                    ),
                  ]),
                ),
            ],
          ),
        ),
    ]);
  }

  Widget _tbTab(String title, String sub, TrialBalance t) => _list([
        _tabHeader(title, sub, Icons.balance_rounded),
        Align(
            alignment: Alignment.centerLeft,
            child: _balancedBadge(t.balanced, title)),
        const SizedBox(height: 8),
        Card(
          elevation: 1,
          shadowColor: Colors.black12,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: _drCrTable([
              for (final r in t.rows)
                (
                  '${r.account.code}  ${r.account.name}',
                  r.debit,
                  r.credit,
                  false
                ),
            ]),
          ),
        ),
      ]);

  Widget _closing(AccountingBook b) => _list([
        _tabHeader(
            'Closing entries',
            'Revenue and expenses closed into owner\'s capital',
            Icons.lock_clock_rounded),
        if (b.closingEntries.isEmpty)
          const EmptyState('Nothing to close in this period.')
        else
          for (final e in b.closingEntries) _entryCard(e),
      ]);

  Widget _statements(AccountingBook b) {
    final lines = b.statements;
    final sections = <String>{for (final l in lines) l.section};
    return _list([
      for (final s in sections)
        SectionCard(
          margin: const EdgeInsets.only(bottom: 12),
          title: s,
          icon: _sectionLook[s]?.$1 ?? Icons.article_rounded,
          color: _sectionLook[s]?.$2 ?? AppColors.seed,
          children: [
            for (final l in lines.where((l) => l.section == s)) _line(l),
          ],
        ),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final n in accountingNotes)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('• $n',
                    style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
              ),
          ],
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final b = _book;
    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Formal Financial View'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(58 + 46),
            child: Column(children: [
              ViewSwitch(financial: true, onSwitch: (_) => _toSimple()),
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                indicatorColor: Colors.white,
                indicatorWeight: 3,
                tabs: [for (final t in _tabs) Tab(text: t)],
              ),
            ]),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: (b == null || _exporting)
                      ? null
                      : () => _exportFile(pdf: true),
                  icon: const Icon(Icons.picture_as_pdf_rounded),
                  label: const Text('Export PDF'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: (b == null || _exporting)
                      ? null
                      : () => _exportFile(pdf: false),
                  icon: const Icon(Icons.table_chart_rounded),
                  label: const Text('Export CSV'),
                  style:
                      OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                ),
              ),
            ]),
          ),
        ),
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: PeriodChips(
                selected: _period.label,
                onSelected: (p) {
                  setState(() => _period = p);
                  _load();
                },
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_error!,
                    style: const TextStyle(color: Colors.red, fontSize: 15)),
              ),
            Expanded(
              child: b == null
                  ? (_error == null
                      ? const Center(child: CircularProgressIndicator())
                      : const SizedBox.shrink())
                  : Builder(
                      builder: (context) => TabBarView(children: [
                        _summary(context, b),
                        _journal(b),
                        _ledgers(b),
                        _tbTab('Trial balance', 'Every account before closing',
                            b.trialBalance),
                        _closing(b),
                        _tbTab(
                            'Post-closing trial balance',
                            'Only assets, liabilities and capital remain',
                            b.postClosingTrialBalance),
                        _statements(b),
                      ]),
                    ),
            ),
          ]),
        ),
      ),
    );
  }
}
