import 'package:flutter/material.dart';

import 'package:asks/core/i18n/tr.dart';
import 'package:asks/core/session/session.dart';
import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/closing/models/stock_changes.dart';
import 'package:asks/features/closing/screens/day_widgets.dart';
import 'package:asks/features/closing/services/day_export.dart';
import 'package:asks/features/inventory/models/product_model.dart'
    show formatQty;
import 'package:asks/features/inventory/services/inventory_service.dart';
import 'package:asks/features/reports/services/export_service.dart';
import 'package:asks/features/reports/models/financials.dart';
import 'package:asks/features/reports/services/report_service.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/features/expenses/models/expense_model.dart';
import 'package:asks/features/expenses/services/expense_service.dart';
import 'package:asks/features/payments/models/payments_overview.dart';
import 'package:asks/features/payments/services/payment_service.dart';
import 'package:asks/features/suppliers/models/purchase_model.dart';
import 'package:asks/features/suppliers/models/supplier_payment.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';
import 'package:asks/features/transactions/screens/reversal_dialog.dart';

/// "VIEW FULL DAY" on paper Screen 11, and History's "any day / month"
/// view ([from] .. [to]; both null = today). Tabs:
///   Summary   the day / month in simple words: sales, Udhaar, expenses,
///             goods bought and from whom, profit
///   Entries   every sale / Udhaar payment (per method), every expense and
///             damaged / expired stock, newest first
///   Udhaar    who was given Udhaar and who paid it back
///   Products  every product sold
///   Stock     stock in / sold / damaged / expired (+ stock left, today)
///   Suppliers which supplier, what was bought, paid and received
/// Export (app bar): the whole period as PDF or CSV.
/// Step 12: the Owner can reverse a sale / payment.
class DayEntriesScreen extends StatefulWidget {
  const DayEntriesScreen({super.key, this.from, this.to, this.title});

  /// First and last local day shown (both included). Null = today.
  final DateTime? from;
  final DateTime? to;

  /// App bar title, e.g. "5 Nov 2026" or "Oct 2026". Null = "Full Day".
  final String? title;

  @override
  State<DayEntriesScreen> createState() => _DayEntriesScreenState();
}

const _monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "5 Nov 2026"
String dayTitle(DateTime d) => '${d.day} ${_monthNames[d.month - 1]} ${d.year}';

/// "Nov 2026"
String monthTitle(int year, int month) => '${_monthNames[month - 1]} $year';

class _DayEntriesScreenState extends State<DayEntriesScreen> {
  List<PaymentEntry> _money = const [];
  List<Expense> _expenses = const [];
  List<Purchase> _purchases = const [];
  List<SupplierPayment> _supplierMoney = const [];
  ReportData? _day;
  StockChanges _changes = StockChanges.from(const []);
  bool _loading = true;
  bool _exporting = false;
  String? _error;

  late final DateTime _from;
  late final DateTime _to;

  bool get _isToday {
    final now = DateTime.now();
    final t = DateTime(now.year, now.month, now.day);
    return _from == t && _to == t;
  }

  bool get _oneDay => _from == _to;

  /// "today" / "this day" / "this month": the words under the cards.
  String get _when =>
      _isToday ? 'today' : (_oneDay ? 'on this day' : 'in this period');

  String get _title =>
      widget.title ?? (_isToday ? 'Full Day' : dayTitle(_from));

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime day(DateTime? d) =>
        d == null ? today : DateTime(d.year, d.month, d.day);
    _from = day(widget.from);
    _to = day(widget.to ?? widget.from);
    _load();
  }

  bool _inRange(DateTime t) {
    final l = t.toLocal();
    final d = DateTime(l.year, l.month, l.day);
    return !d.isBefore(_from) && !d.isAfter(_to);
  }

  Future<void> _load() async {
    try {
      final period = ReportPeriod(_isToday ? 'Today' : _title, _from, _to);
      final day = await ReportService().forPeriod(period);
      final money = await PaymentService().history(from: _from, to: _to);
      final expenses = await ExpenseService().between(_from, _to);
      final moves = await InventoryService().movements(from: _from, to: _to);
      final suppliers = SupplierService();
      final purchases = await suppliers.purchases();
      final supplierMoney = await suppliers.payments();
      if (!mounted) return;
      setState(() {
        _day = day;
        _changes = StockChanges.from(moves);
        _money = money.entries;
        _expenses = expenses;
        _purchases = purchases.where((p) => _inRange(p.time)).toList();
        _supplierMoney = supplierMoney.where((p) => _inRange(p.time)).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _reverse(PaymentEntry e) async {
    final id = e.transactionId;
    if (id == null || !Session.isOwner) return;
    final done = await showReversalDialog(context,
        transactionId: id,
        label: '${e.typeLabel}'
            '${e.customerName == null ? '' : ': ${e.customerName}'}');
    if (!done || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Reversed')));
    await _load();
  }

  Future<void> _exportDay({required bool pdf}) async {
    final d = _day;
    if (d == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final shop = (await ReportService().shopInfo()).name;
      final date = d.period.range;
      final rows = fullDayRows(
          d: d, money: _money, expenses: _expenses, changes: _changes);
      final name = 'ASKS_full_day_${date.replaceAll(' ', '_')}'
          '.${pdf ? 'pdf' : 'csv'}';
      final bytes = pdf
          ? await fullDayPdf(rows, shop, date)
          : fullDayCsvBytes(rows, shop, date);
      await ExportService()
          .share(bytes, name, pdf ? 'application/pdf' : 'text/csv');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not export: $e')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// Time of an entry: the clock for one day, date + clock for longer.
  String _when2(DateTime t) {
    final l = t.toLocal();
    return _oneDay
        ? clockText(l)
        : '${l.day} ${_monthNames[l.month - 1]}, ${clockText(l)}';
  }

  // ---- Summary tab -------------------------------------------------------

  /// Supplier names with what they brought, from this period's purchases.
  Map<String, List<Purchase>> get _bySupplier {
    final out = <String, List<Purchase>>{};
    for (final p in _purchases) {
      out.putIfAbsent(p.supplierName, () => []).add(p);
    }
    return out;
  }

  Widget _line(IconData icon, Color color, String text, {String? amount}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 15.5))),
          if (amount != null) ...[
            const SizedBox(width: 8),
            Text(amount,
                style: TextStyle(
                    fontSize: 15.5, fontWeight: FontWeight.w700, color: color)),
          ],
        ]),
      );

  Widget _summaryTab(ReportData d) {
    final m = d.salesByMethod;
    int by(String k) => m[k] ?? 0;
    final digital = by('easypaisa') + by('jazzcash') + by('bank');
    final udhaarTo = _money
        .where((e) => !e.isReversed && e.type == 'sale' && e.method == 'udhaar')
        .toList();
    final paidBack =
        _money.where((e) => !e.isReversed && e.type == 'payment').toList();
    final top = d.productsSold.take(3).toList();
    final suppliers = _bySupplier;
    final paidSuppliers =
        _supplierMoney.where((p) => p.direction == 'paid').toList();

    String names(List<PaymentEntry> es) {
      final n =
          <String>{for (final e in es) e.customerName ?? 'Walk-in'}.toList();
      return n.length <= 3
          ? n.join(', ')
          : '${n.take(3).join(', ')} +${n.length - 3}';
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        HeroCard(
          label: '$_title · Sales',
          value: formatRupees(d.salesPaisa),
          stats: [
            HeroStat('Udhaar given', formatRupees(d.udhaarGivenPaisa),
                Icons.menu_book_rounded),
            HeroStat('Expenses', formatRupees(d.expensesPaisa),
                Icons.receipt_long_rounded),
            HeroStat('Net profit', formatRupees(d.netProfitPaisa),
                Icons.trending_up_rounded),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SectionCard(
            title: 'In simple words',
            icon: Icons.lightbulb_outline_rounded,
            children: [
              _line(
                  Icons.point_of_sale_rounded,
                  AppColors.seed,
                  d.saleCount == 0
                      ? 'No sale $_when.'
                      : '${d.saleCount} sale(s) $_when.',
                  amount: formatRupees(d.salesPaisa)),
              if (d.saleCount > 0) ...[
                _line(Icons.payments_rounded, AppColors.cash, 'Paid in cash',
                    amount: formatRupees(by('cash'))),
                _line(Icons.phone_android_rounded, AppColors.bank,
                    'Paid by Easypaisa / JazzCash / Bank',
                    amount: formatRupees(digital)),
              ],
              const Divider(),
              _line(
                  Icons.menu_book_rounded,
                  AppColors.udhaar,
                  udhaarTo.isEmpty
                      ? 'No Udhaar given.'
                      : 'Udhaar given to ${names(udhaarTo)}.',
                  amount: formatRupees(d.udhaarGivenPaisa)),
              _line(
                  Icons.call_received_rounded,
                  AppColors.cash,
                  paidBack.isEmpty
                      ? 'No Udhaar paid back.'
                      : 'Udhaar paid back by ${names(paidBack)}.',
                  amount: formatRupees(d.udhaarRecoveredPaisa)),
              const Divider(),
              if (suppliers.isEmpty)
                _line(Icons.local_shipping_rounded, AppColors.bank,
                    'No goods bought from suppliers.')
              else
                for (final s in suppliers.entries)
                  _line(
                      Icons.local_shipping_rounded,
                      AppColors.bank,
                      'Goods from ${s.key}: '
                      '${{
                        for (final p in s.value)
                          for (final i in p.items) i.productName
                      }.join(', ')}',
                      amount: formatRupees(
                          s.value.fold<int>(0, (a, p) => a + p.totalPaisa))),
              if (paidSuppliers.isNotEmpty)
                _line(
                    Icons.outbox_rounded,
                    Colors.red.shade600,
                    'Paid to suppliers: '
                    '${{
                      for (final p in paidSuppliers) p.supplierName
                    }.join(', ')}',
                    amount: formatRupees(d.paidToSuppliersPaisa)),
              _line(
                  Icons.receipt_long_rounded,
                  Colors.red.shade600,
                  _expenses.isEmpty
                      ? 'No expenses.'
                      : '${_expenses.length} expense(s).',
                  amount: formatRupees(d.expensesPaisa)),
              const Divider(),
              if (top.isNotEmpty)
                _line(
                    Icons.star_rounded,
                    AppColors.damaged,
                    'Sold most: ${top.map((p) => '${p.name} '
                        '(${formatQty(p.quantity)} ${p.unit})').join(', ')}'),
              _line(
                  d.netProfitPaisa >= 0
                      ? Icons.trending_up_rounded
                      : Icons.trending_down_rounded,
                  d.netProfitPaisa >= 0 ? AppColors.cash : Colors.red.shade700,
                  d.netProfitPaisa >= 0
                      ? 'Profit after expenses'
                      : 'Loss after expenses',
                  amount: formatRupees(d.netProfitPaisa.abs())),
            ],
          ),
        ),
      ],
    );
  }

  // ---- Entries tab -------------------------------------------------------

  Widget _moneyCard(PaymentEntry e) {
    final isSale = e.type == 'sale';
    final color = AppColors.method[e.method] ?? AppColors.seed;
    return StripeCard(
      color: color,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: GestureDetector(
        onLongPress: Session.isOwner ? () => _reverse(e) : null,
        child: Row(children: [
          IconCircle(
              icon: isSale
                  ? Icons.shopping_bag_rounded
                  : Icons.call_received_rounded,
              color: color,
              size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${isSale ? 'Sale' : 'Udhaar payment'}'
                  '${e.customerName == null ? '' : ': ${e.customerName}'}',
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Wrap(spacing: 6, children: [
                  Pill(paymentMethodLabel(e.method), color: color),
                  Text(_when2(e.time),
                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ]),
              ],
            ),
          ),
          Text(formatRupees(e.amountPaisa),
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          if (Session.isOwner && e.transactionId != null)
            IconButton(
              tooltip: 'Reverse',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.undo_rounded, color: AppColors.muted),
              onPressed: () => _reverse(e),
            ),
        ]),
      ),
    );
  }

  Widget _expenseCard(Expense e) {
    final color = Colors.red.shade600;
    return StripeCard(
      color: color,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(children: [
        IconCircle(icon: Icons.receipt_long_rounded, color: color, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(expenseCategoryLabel(e.category),
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w700)),
              Text(
                  '${_when2(e.time)}'
                  '${e.note == null ? '' : ' · ${e.note}'}',
                  style: TextStyle(fontSize: 13, color: AppColors.muted)),
            ],
          ),
        ),
        Text(formatRupees(e.amountPaisa),
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: color)),
      ]),
    );
  }

  Widget _entriesTab() {
    final d = _day;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(_error!,
                style: const TextStyle(color: Colors.red, fontSize: 16)),
          ),
        if (d != null)
          HeroCard(
            label: _isToday ? 'Today' : _title,
            value: formatRupees(d.salesPaisa),
            stats: [
              HeroStat('Udhaar given', formatRupees(d.udhaarGivenPaisa),
                  Icons.menu_book_rounded),
              HeroStat('Recovered', formatRupees(d.udhaarRecoveredPaisa),
                  Icons.call_received_rounded),
              HeroStat('Expenses', formatRupees(d.expensesPaisa),
                  Icons.receipt_long_rounded),
            ],
          ),
        const DayHeader('Sales and payments'),
        if (_money.isEmpty)
          EmptyState(_isToday ? 'Nothing today.' : 'Nothing $_when.',
              icon: Icons.point_of_sale)
        else
          for (final e in _money) _moneyCard(e),
        const DayHeader('Expenses'),
        if (_expenses.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Text(_isToday ? 'No expenses today.' : 'No expenses $_when.',
                style: TextStyle(color: AppColors.muted)),
          )
        else
          for (final e in _expenses) _expenseCard(e),
        if (!_changes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _stockChanges(),
          ),
      ],
    );
  }

  // ---- Udhaar tab --------------------------------------------------------

  Widget _udhaarTab(ReportData d) {
    final given =
        _money.where((e) => e.type == 'sale' && e.method == 'udhaar').toList();
    final back = _money.where((e) => e.type == 'payment').toList();
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: UdhaarDayCard(d: d),
        ),
        const DayHeader('Udhaar given'),
        if (given.isEmpty)
          EmptyState('No Udhaar given $_when.', icon: Icons.menu_book_rounded)
        else
          for (final e in given) _moneyCard(e),
        const DayHeader('Udhaar paid back'),
        if (back.isEmpty)
          EmptyState('No Udhaar paid back $_when.',
              icon: Icons.call_received_rounded)
        else
          for (final e in back) _moneyCard(e),
      ],
    );
  }

  // ---- Stock / Suppliers tabs -------------------------------------------

  Widget _stockChanges() => StockChangesCard(
        changes: _changes,
        title: _isToday ? 'Stock changes today' : 'Stock changes',
        emptyText:
            _isToday ? 'No stock changes today.' : 'No stock changes $_when.',
      );

  Widget _purchaseCard(Purchase p) {
    return StripeCard(
      color: AppColors.bank,
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconCircle(
              icon: Icons.local_shipping_rounded,
              color: AppColors.bank,
              size: 40),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.supplierName,
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w700)),
              Text(_when2(p.time),
                  style: TextStyle(fontSize: 13, color: AppColors.muted)),
            ]),
          ),
          Text(formatRupees(p.totalPaisa),
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 6),
        for (final i in p.items)
          Text('• ${i.productName}: ${formatQty(i.quantity)} ${i.unit}'
              '  (${formatRupees(i.lineTotalPaisa)})'),
        if (p.totalPaisa > p.paidPaisa)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Pill(
                'Still to pay: ${formatRupees(p.totalPaisa - p.paidPaisa)}',
                color: Colors.red.shade700),
          ),
      ]),
    );
  }

  Widget _supplierMoneyCard(SupplierPayment p) {
    final (label, color) = switch (p.direction) {
      'paid' => ('Paid to', Colors.red.shade600),
      'received' => ('Received from', AppColors.cash),
      _ => ('Goods returned to', AppColors.damagedDark),
    };
    return StripeCard(
      color: color,
      margin: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$label ${p.supplierName}',
                style: const TextStyle(
                    fontSize: 15.5, fontWeight: FontWeight.w700)),
            Text(
                [
                  _when2(p.time),
                  if (p.method != null) supplierMethodLabel(p.method!),
                  if (p.productName != null)
                    '${p.productName} ${p.quantity == null ? '' : formatQty(p.quantity!)} ${p.unit ?? ''}'
                        .trim(),
                ].join(' · '),
                style: TextStyle(fontSize: 13, color: AppColors.muted)),
          ]),
        ),
        Text(formatRupees(p.amountPaisa),
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: color)),
      ]),
    );
  }

  Widget _suppliersTab(ReportData d) => _padded([
        SuppliersDayCard(d: d),
        const SizedBox(height: 8),
        Text('Goods bought'.tr,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        if (_purchases.isEmpty)
          Text('No goods bought $_when.',
              style: TextStyle(color: AppColors.muted))
        else
          for (final p in _purchases) _purchaseCard(p),
        if (_supplierMoney.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Money and returns'.tr,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          for (final p in _supplierMoney) _supplierMoneyCard(p),
        ],
      ]);

  Widget _padded(List<Widget> children) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: children,
      );

  @override
  Widget build(BuildContext context) {
    final d = _day;
    Widget tab(Widget Function(ReportData d) build) =>
        d == null ? const SizedBox.shrink() : build(d);
    return DefaultTabController(
      length: 6,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_title),
          actions: [
            PopupMenuButton<bool>(
              tooltip: 'Export',
              enabled: d != null && !_exporting,
              icon: _exporting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.5, color: Colors.white))
                  : const Icon(Icons.ios_share_rounded),
              onSelected: (pdf) => _exportDay(pdf: pdf),
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: true,
                    child: ListTile(
                        leading: Icon(Icons.picture_as_pdf_rounded),
                        title: Text('Export PDF'))),
                PopupMenuItem(
                    value: false,
                    child: ListTile(
                        leading: Icon(Icons.table_chart_rounded),
                        title: Text('Export CSV'))),
              ],
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            indicatorWeight: 3,
            tabs: [
              Tab(text: 'Summary'),
              Tab(text: 'Entries'),
              Tab(text: 'Udhaar'),
              Tab(text: 'Products'),
              Tab(text: 'Stock'),
              Tab(text: 'Suppliers'),
            ],
          ),
        ),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(children: [
                  d == null ? _entriesTab() : _summaryTab(d),
                  _entriesTab(),
                  tab(_udhaarTab),
                  tab((d) => _padded([ProductsSoldCard(d: d)])),
                  tab((d) => _padded([
                        _stockChanges(),
                        // "Stock left" is the stock now: only for today.
                        if (_isToday) StockLeftCard(d: d, limit: 1000),
                      ])),
                  tab(_suppliersTab),
                ]),
        ),
      ),
    );
  }
}
