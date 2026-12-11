import 'package:flutter/material.dart';

import 'package:asks/core/i18n/tr.dart';
import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/closing/screens/day_entries_screen.dart';
import 'package:asks/features/insights/models/business_history.dart';
import 'package:asks/features/insights/screens/history_widgets.dart';
import 'package:asks/features/insights/screens/product_history_screen.dart';
import 'package:asks/features/insights/services/business_history_service.dart';
import 'package:asks/features/reports/screens/report_charts.dart';

/// Dashboard "History": the business over yesterday, 7 / 30 days, this /
/// last month, this / last year, 12 months, or any month or year picked,
/// against the period before. Shows the ups and
/// downs, the best and slowest days, and what to buy more or less of.
class BusinessHistoryScreen extends StatefulWidget {
  const BusinessHistoryScreen({super.key});

  @override
  State<BusinessHistoryScreen> createState() => _BusinessHistoryScreenState();
}

enum _ProductView { top, rising, falling, restock, slow }

const _productViewLabels = {
  _ProductView.top: 'Top sellers',
  _ProductView.rising: 'Rising',
  _ProductView.falling: 'Falling',
  _ProductView.restock: 'Restock',
  _ProductView.slow: 'Not selling',
};

/// Tabs along the top. One more tab after these opens a month / year
/// picker.
const _rangeLabels = {
  HistoryRangeKind.yesterday: 'Yesterday',
  HistoryRangeKind.week: '7 days',
  HistoryRangeKind.month: '30 days',
  HistoryRangeKind.thisMonth: 'This month',
  HistoryRangeKind.lastMonth: 'Last month',
  HistoryRangeKind.thisYear: 'This year',
  HistoryRangeKind.lastYear: 'Last year',
  HistoryRangeKind.year: '12 months',
};

/// The "pick" tab stands for both a picked month and a picked year.
const _pickTab = HistoryRangeKind.pickedMonth;

const _monthShort = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

class _BusinessHistoryScreenState extends State<BusinessHistoryScreen> {
  HistoryRangeKind _kind = HistoryRangeKind.month;
  _ProductView _view = _ProductView.top;
  BusinessHistory? _data;
  String? _error;
  bool _allInsights = false;

  /// Set when the user picked a month (month 1-12) or a whole year
  /// (month null) in the picker.
  ({int year, int? month})? _picked;

  @override
  void initState() {
    super.initState();
    _load();
  }

  HistoryRange get _range {
    final p = _picked;
    if (p == null) return HistoryRange.of(_kind);
    return p.month == null
        ? HistoryRange.ofYear(p.year)
        : HistoryRange.ofMonth(p.year, p.month!);
  }

  /// Pick any year, then one month of it or the whole year.
  Future<void> _pickPeriod() async {
    final now = DateTime.now();
    int first;
    try {
      first = await BusinessHistoryService().firstSaleYear() ?? now.year;
    } catch (_) {
      first = now.year;
    }
    if (!mounted) return;
    final minYear = first < now.year - 20 ? now.year - 20 : first - 1;
    var year = _picked?.year ?? now.year;
    final chosen = await showModalBottomSheet<({int year, int? month})>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('See history of'.tr,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                Row(children: [
                  IconButton.filledTonal(
                    tooltip: 'Previous year',
                    onPressed:
                        year > minYear ? () => setSheet(() => year--) : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Center(
                      child: Text('$year',
                          key: const Key('picker-year'),
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Next year',
                    onPressed:
                        year < now.year ? () => setSheet(() => year++) : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ]),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.8,
                  children: [
                    for (var m = 1; m <= 12; m++)
                      _monthButton(ctx, year, m,
                          future: year == now.year && m > now.month,
                          on: _picked?.year == year && _picked?.month == m),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 50,
                  child: FilledButton.tonalIcon(
                    onPressed: () =>
                        Navigator.pop(ctx, (year: year, month: null)),
                    icon: const Icon(Icons.calendar_month_rounded),
                    label: Text('Whole year $year'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _picked = chosen;
      _allInsights = false;
      _data = null;
    });
    _load();
  }

  Widget _monthButton(BuildContext ctx, int year, int m,
      {required bool future, required bool on}) {
    final pick =
        future ? null : () => Navigator.pop(ctx, (year: year, month: m));
    final label = Text(_monthShort[m - 1]);
    final style =
        ButtonStyle(padding: WidgetStateProperty.all(EdgeInsets.zero));
    return on
        ? FilledButton(style: style, onPressed: pick, child: label)
        : OutlinedButton(style: style, onPressed: pick, child: label);
  }

  String get _pickLabel {
    final p = _picked;
    if (p == null) return 'Pick month / year'.tr;
    return p.month == null
        ? 'Year ${p.year}'
        : '${_monthShort[p.month! - 1]} ${p.year}';
  }

  String _rangeDates(HistoryRange r) {
    String d(DateTime t) => '${t.day} ${_monthShort[t.month - 1]} ${t.year}';
    return r.days <= 1 ? d(r.from) : '${d(r.from)}  –  ${d(r.to)}';
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await BusinessHistoryService().load(_range);
      if (!mounted) return;
      setState(() => _data = d);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load: $e');
    }
  }

  void _openProduct(String? id) {
    final d = _data;
    if (id == null || d == null) return;
    final p = d.products.where((p) => p.productId == id).firstOrNull;
    if (p == null) return;
    Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => ProductHistoryScreen(product: p, range: d.range)));
  }

  static List<ProductTrend> _products(BusinessHistory d, _ProductView v) =>
      switch (v) {
        _ProductView.top => d.topSellers,
        _ProductView.rising => d.rising,
        _ProductView.falling => d.falling,
        _ProductView.restock => d.restock,
        _ProductView.slow => d.slow,
      };

  /// Opens the tabbed detail (Summary, Entries, Udhaar, Products, Stock,
  /// Suppliers) of [from] .. [to].
  void _openDetail(DateTime from, DateTime to, String title) {
    Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => DayEntriesScreen(from: from, to: to, title: title)));
  }

  /// App bar 📅: any one day.
  Future<void> _pickDay() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year - 10),
      lastDate: now,
      helpText: 'Open the detail of a day'.tr,
    );
    if (day == null || !mounted) return;
    _openDetail(day, day, dayTitle(day));
  }

  /// A best / slowest bar of the chart: that day, or that whole month.
  void _openBucket(BusinessHistory d, HistoryBucket b) {
    if (d.range.monthly) {
      final from = DateTime(b.start.year, b.start.month, 1);
      final last = DateTime(b.start.year, b.start.month + 1, 0);
      final now = DateTime.now();
      final to =
          last.isAfter(now) ? DateTime(now.year, now.month, now.day) : last;
      _openDetail(from, to, monthTitle(b.start.year, b.start.month));
    } else {
      _openDetail(b.start, b.start, dayTitle(b.start));
    }
  }

  Widget _highlight(
      String label, String value, String sub, IconData icon, Color color,
      {VoidCallback? onTap}) {
    return Expanded(
      child: Card(
        margin: const EdgeInsets.all(4),
        elevation: 1,
        shadowColor: Colors.black12,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(height: 6),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                ),
                Text(sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: color)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _bucketName(BusinessHistory d, HistoryBucket b) => d.range.monthly
      ? '${b.label} ${b.start.year}'
      : '${weekdayNames[b.start.weekday - 1].substring(0, 3)} '
          '${shortDate(b.start)}';

  List<Widget> _body(BusinessHistory d) {
    final r = d.range;
    final insights = d.insights;
    final shownInsights = _allInsights ? insights : insights.take(4).toList();
    final products = _products(d, _view);
    final best = d.best;
    final worst = d.worst;
    final wd = d.bestWeekday;
    return [
      HeroCard(
        margin: const EdgeInsets.fromLTRB(0, 8, 0, 4),
        label: '${r.label} · sales',
        value: formatRupees(d.now.salesPaisa),
        trailing: ChangeBadge(
            changePercent(d.now.salesPaisa, d.before.salesPaisa),
            onDark: true),
        stats: [
          HeroStat('Net profit', formatRupees(d.now.netProfitPaisa),
              Icons.trending_up_rounded),
          HeroStat('Sales', '${d.now.saleCount}', Icons.receipt_rounded),
          HeroStat('Per day', formatRupees(d.averagePerDayPaisa),
              Icons.calendar_today_rounded),
        ],
      ),
      // The same period in tabs: what was sold, Udhaar, stock, suppliers.
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: FilledButton.tonalIcon(
          key: const Key('historyDetail'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () {
            final now = DateTime.now();
            final today = DateTime(now.year, now.month, now.day);
            _openDetail(
                r.from, r.to.isAfter(today) ? today : r.to, _rangeDates(r));
          },
          icon: const Icon(Icons.view_list_rounded),
          label: Text('Full detail of this period'.tr),
        ),
      ),
      SectionCard(
        title: 'Ups and downs'.tr,
        icon: Icons.show_chart_rounded,
        trailing: Pill('vs ${r.previousLabel}', color: AppColors.muted),
        children: [
          UpsDownsChart(now: d.buckets, before: d.prevBuckets),
        ],
      ),
      const SizedBox(height: 8),
      Row(children: [
        _highlight(
            'Best ${r.bucketWord}',
            best == null ? '-' : formatRupees(best.salesPaisa),
            best == null ? '' : _bucketName(d, best),
            Icons.emoji_events_rounded,
            upColor,
            onTap: best == null ? null : () => _openBucket(d, best)),
        _highlight(
            'Slowest ${r.bucketWord}',
            worst == null ? '-' : formatRupees(worst.salesPaisa),
            worst == null ? '' : _bucketName(d, worst),
            Icons.south_east_rounded,
            downColor,
            onTap: worst == null ? null : () => _openBucket(d, worst)),
        _highlight(
            'Busiest day',
            wd == null ? '-' : weekdayNames[wd],
            wd == null ? '' : '~${compactRupees(d.weekdayAveragePaisa[wd])}',
            Icons.event_available_rounded,
            AppColors.bank),
      ]),
      DayHeader('Compared with before'.tr),
      Row(children: [
        Expanded(
            child: ChangeTile(
                label: 'Sales',
                now: d.now.salesPaisa,
                before: d.before.salesPaisa,
                icon: Icons.point_of_sale_rounded,
                color: AppColors.seed)),
        Expanded(
            child: ChangeTile(
                label: 'Net profit',
                now: d.now.netProfitPaisa,
                before: d.before.netProfitPaisa,
                icon: Icons.savings_rounded,
                color: const Color(0xFF8E44AD))),
      ]),
      Row(children: [
        Expanded(
            child: ChangeTile(
                label: 'Expenses',
                now: d.now.expensesPaisa,
                before: d.before.expensesPaisa,
                icon: Icons.money_off_rounded,
                color: Colors.red.shade600,
                lowerIsBetter: true)),
        Expanded(
            child: ChangeTile(
                label: 'Udhaar given',
                now: d.now.udhaarGivenPaisa,
                before: d.before.udhaarGivenPaisa,
                icon: Icons.menu_book_rounded,
                color: AppColors.udhaar,
                lowerIsBetter: true)),
      ]),
      Row(children: [
        Expanded(
            child: ChangeTile(
                label: 'Average sale',
                now: d.now.averageSalePaisa,
                before: d.before.averageSalePaisa,
                icon: Icons.shopping_basket_rounded,
                color: AppColors.bank)),
        Expanded(
            child: ChangeTile(
                label: 'Bought from suppliers',
                now: d.now.purchasedPaisa,
                before: d.before.purchasedPaisa,
                icon: Icons.local_shipping_rounded,
                color: const Color(0xFF8D6E63))),
      ]),
      SectionCard(
        title: 'Smart suggestions'.tr,
        icon: Icons.auto_awesome_rounded,
        color: const Color(0xFF3949AB),
        trailing: Pill('${insights.length}', color: const Color(0xFF3949AB)),
        children: [
          for (final i in shownInsights)
            InsightTile(i,
                onTap: i.productId == null
                    ? null
                    : () => _openProduct(i.productId)),
          if (insights.length > 4)
            TextButton(
              onPressed: () => setState(() => _allInsights = !_allInsights),
              child: Text(
                  _allInsights ? 'Show less' : 'Show all ${insights.length}'),
            ),
        ],
      ),
      if (d.topSellers.isNotEmpty)
        SectionCard(
          title: 'Top products'.tr,
          icon: Icons.leaderboard_rounded,
          color: AppColors.bank,
          children: [
            HBars(bars: [
              for (final (i, p) in d.topSellers.take(6).indexed)
                ChartSlice(p.name, p.amountPaisa,
                    chartPalette[i % chartPalette.length]),
            ]),
          ],
        ),
      DayHeader('Product demand'.tr),
      FilterChips<_ProductView>(
        values: _ProductView.values,
        labels: {
          for (final v in _ProductView.values)
            v: '${_productViewLabels[v]} (${_products(d, v).length})',
        },
        selected: _view,
        onSelected: (v) => setState(() => _view = v),
      ),
      const SizedBox(height: 6),
      if (products.isEmpty)
        const EmptyState('No products here.', icon: Icons.inventory_2_rounded)
      else
        for (final p in products)
          ProductTrendCard(p, onTap: () => _openProduct(p.productId)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(
        title: Text('Business History'.tr),
        actions: [
          IconButton(
            key: const Key('historyPickDay'),
            tooltip: 'Open the detail of a day'.tr,
            icon: const Icon(Icons.event_rounded),
            onPressed: _pickDay,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              FilterChips<HistoryRangeKind>(
                values: [..._rangeLabels.keys, _pickTab],
                labels: {
                  for (final e in _rangeLabels.entries) e.key: e.value.tr,
                  _pickTab: _pickLabel,
                },
                selected: _picked == null ? _kind : _pickTab,
                onSelected: (k) {
                  if (k == _pickTab) {
                    _pickPeriod();
                    return;
                  }
                  setState(() {
                    _kind = k;
                    _picked = null;
                    _allInsights = false;
                  });
                  _load();
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                child: Row(children: [
                  Icon(Icons.date_range_rounded,
                      size: 16, color: AppColors.muted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(_rangeDates(_range),
                        style: TextStyle(fontSize: 13, color: AppColors.muted)),
                  ),
                  TextButton.icon(
                    onPressed: _pickPeriod,
                    icon: const Icon(Icons.edit_calendar_rounded, size: 18),
                    label: Text('Choose'.tr),
                  ),
                ]),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!,
                      style: const TextStyle(color: Colors.red, fontSize: 16)),
                ),
              if (d == null && _error == null)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (d != null) ..._body(d),
            ],
          ),
        ),
      ),
    );
  }
}
