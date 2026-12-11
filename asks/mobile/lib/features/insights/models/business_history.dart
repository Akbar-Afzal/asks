// ASKS — Business History: sales over a week / month / year compared with
// the period before, the ups and downs, and what each product's demand
// says (rising, falling, restock soon, slow). Pure Dart, so the advice can
// be tested without a phone.

import 'dart:math' as math;

import 'package:asks/core/utils/money.dart';
import 'package:asks/features/inventory/models/product_model.dart'
    show formatQty;

enum HistoryRangeKind {
  yesterday,
  week,
  month,
  thisMonth,
  lastMonth,
  thisYear,
  lastYear,
  year,

  /// One month the user picked (any year).
  pickedMonth,

  /// One whole year the user picked.
  pickedYear,
}

/// A range and the range of the same length just before it.
class HistoryRange {
  final HistoryRangeKind kind;
  final String label;
  final DateTime from;
  final DateTime to;
  final DateTime prevFrom;
  final DateTime prevTo;
  final String _previousLabel;

  const HistoryRange(
      this.kind, this.label, this.from, this.to, this.prevFrom, this.prevTo,
      [this._previousLabel = 'the period before']);

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static String monthYear(int year, int month) =>
      '${_monthNames[month - 1]} $year';

  /// A whole calendar month against the month before it. A month that is
  /// still running stops at [now].
  factory HistoryRange.ofMonth(int year, int month,
      {DateTime? now, HistoryRangeKind kind = HistoryRangeKind.pickedMonth}) {
    final t = _day(now ?? DateTime.now());
    final from = DateTime(year, month, 1);
    var to = DateTime(year, month + 1, 0);
    if (to.isAfter(t)) to = t;
    return HistoryRange(
        kind,
        kind == HistoryRangeKind.lastMonth
            ? 'Last month (${monthYear(year, month)})'
            : monthYear(year, month),
        from,
        to,
        DateTime(year, month - 1, 1),
        DateTime(year, month, 0),
        monthYear(
            DateTime(year, month - 1).year, DateTime(year, month - 1).month));
  }

  /// A whole calendar year against the year before it. The running year
  /// stops at [now].
  factory HistoryRange.ofYear(int year,
      {DateTime? now, HistoryRangeKind kind = HistoryRangeKind.pickedYear}) {
    final t = _day(now ?? DateTime.now());
    final from = DateTime(year, 1, 1);
    var to = DateTime(year, 12, 31);
    if (to.isAfter(t)) to = t;
    return HistoryRange(
        kind,
        kind == HistoryRangeKind.lastYear ? 'Last year ($year)' : '$year',
        from,
        to,
        DateTime(year - 1, 1, 1),
        DateTime(year - 1, 12, 31),
        'year ${year - 1}');
  }

  factory HistoryRange.of(HistoryRangeKind kind, [DateTime? now]) {
    final t = _day(now ?? DateTime.now());
    switch (kind) {
      case HistoryRangeKind.yesterday:
        final y = DateTime(t.year, t.month, t.day - 1);
        return HistoryRange(
            kind,
            'Yesterday',
            y,
            y,
            DateTime(y.year, y.month, y.day - 1),
            DateTime(y.year, y.month, y.day - 1),
            'the day before');
      case HistoryRangeKind.week:
      case HistoryRangeKind.month:
        final n = kind == HistoryRangeKind.week ? 7 : 30;
        final from = DateTime(t.year, t.month, t.day - (n - 1));
        return HistoryRange(
            kind,
            kind == HistoryRangeKind.week ? 'Last 7 days' : 'Last 30 days',
            from,
            t,
            DateTime(from.year, from.month, from.day - n),
            DateTime(from.year, from.month, from.day - 1),
            kind == HistoryRangeKind.week
                ? 'previous 7 days'
                : 'previous 30 days');
      case HistoryRangeKind.thisMonth:
        final from = DateTime(t.year, t.month, 1);
        final prevFrom = DateTime(t.year, t.month - 1, 1);
        final prevEnd = DateTime(t.year, t.month, 0);
        // Same number of days of last month (or all of it if shorter).
        final prevTo = t.day >= prevEnd.day
            ? prevEnd
            : DateTime(prevFrom.year, prevFrom.month, t.day);
        return HistoryRange(kind, 'This month', from, t, prevFrom, prevTo,
            'same days last month');
      case HistoryRangeKind.lastMonth:
        final m = DateTime(t.year, t.month - 1, 1);
        return HistoryRange.ofMonth(m.year, m.month,
            now: t, kind: HistoryRangeKind.lastMonth);
      case HistoryRangeKind.lastYear:
        return HistoryRange.ofYear(t.year - 1,
            now: t, kind: HistoryRangeKind.lastYear);
      case HistoryRangeKind.year:
        final from = DateTime(t.year, t.month - 11, 1);
        return HistoryRange(
            kind,
            'Last 12 months',
            from,
            t,
            DateTime(from.year - 1, from.month, 1),
            DateTime(from.year, from.month, 0),
            'the 12 months before');
      case HistoryRangeKind.thisYear:
        return HistoryRange(
            kind,
            'This year',
            DateTime(t.year, 1, 1),
            t,
            DateTime(t.year - 1, 1, 1),
            DateTime(t.year - 1, t.month, t.day),
            'same time last year');
      case HistoryRangeKind.pickedMonth:
        return HistoryRange.ofMonth(t.year, t.month, now: t);
      case HistoryRangeKind.pickedYear:
        return HistoryRange.ofYear(t.year, now: t);
    }
  }

  int get days => to.difference(from).inDays + 1;

  /// Days are shown one by one up to a month, then month by month.
  bool get monthly => days > 31;

  /// Word for one bucket: "day" / "month".
  String get bucketWord => monthly ? 'month' : 'day';

  String get previousLabel => _previousLabel;
}

const _monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// One bar / point of the chart.
class HistoryBucket {
  final String label;
  final DateTime start;
  final int salesPaisa;
  const HistoryBucket(this.label, this.start, this.salesPaisa);
}

/// [daily] is 'YYYY-MM-DD' -> sales; days with no sales are filled with 0.
List<HistoryBucket> bucketize(
    Map<String, int> daily, DateTime from, DateTime to, bool monthly) {
  String key(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
  if (!monthly) {
    return [
      for (var d = from;
          !d.isAfter(to);
          d = DateTime(d.year, d.month, d.day + 1))
        HistoryBucket('${d.day}', d, daily[key(d)] ?? 0),
    ];
  }
  final out = <HistoryBucket>[];
  for (var m = DateTime(from.year, from.month, 1);
      !m.isAfter(to);
      m = DateTime(m.year, m.month + 1, 1)) {
    var sum = 0;
    for (var d = m;
        d.month == m.month && !d.isAfter(to);
        d = DateTime(d.year, d.month, d.day + 1)) {
      if (!d.isBefore(from)) sum += daily[key(d)] ?? 0;
    }
    out.add(HistoryBucket(_monthNames[m.month - 1], m, sum));
  }
  return out;
}

/// Money totals of one range.
class PeriodTotals {
  final int salesPaisa;
  final int saleCount;
  final int grossProfitPaisa;
  final int netProfitPaisa;
  final int expensesPaisa;
  final int udhaarGivenPaisa;
  final int udhaarRecoveredPaisa;
  final int purchasedPaisa;

  const PeriodTotals({
    required this.salesPaisa,
    required this.saleCount,
    required this.grossProfitPaisa,
    required this.netProfitPaisa,
    required this.expensesPaisa,
    required this.udhaarGivenPaisa,
    required this.udhaarRecoveredPaisa,
    required this.purchasedPaisa,
  });

  int get averageSalePaisa => saleCount == 0 ? 0 : salesPaisa ~/ saleCount;
}

/// Percent change; null when there is nothing to compare with.
double? changePercent(num now, num before) {
  if (before == 0) return now == 0 ? 0 : null;
  return (now - before) * 100 / before.abs();
}

/// "+12%" / "-8%" / "New".
String changeText(double? p) {
  if (p == null) return 'New';
  final r = p.round();
  return r > 0 ? '+$r%' : '$r%';
}

enum DemandTrend { rising, falling, steady, newDemand, notSold }

/// One product in the range, against the range before.
class ProductTrend {
  final String productId;
  final String name;
  final String unit;
  final double stock;
  final double lowLimit;
  final double qty;
  final int amountPaisa;
  final double prevQty;
  final int prevAmountPaisa;

  /// Sold in the last 7 days (the latest speed).
  final double recentQty;

  /// Length of the range in days.
  final int days;

  const ProductTrend({
    required this.productId,
    required this.name,
    required this.unit,
    required this.stock,
    required this.lowLimit,
    required this.qty,
    required this.amountPaisa,
    required this.prevQty,
    required this.prevAmountPaisa,
    required this.recentQty,
    required this.days,
  });

  double? get growthPercent => changePercent(qty, prevQty);

  DemandTrend get trend {
    if (qty <= 0) return DemandTrend.notSold;
    if (prevQty <= 0) return DemandTrend.newDemand;
    final g = growthPercent!;
    if (g >= 20) return DemandTrend.rising;
    if (g <= -20) return DemandTrend.falling;
    return DemandTrend.steady;
  }

  /// Sold per day: the faster of the whole range and the last 7 days, so
  /// a product that has just picked up is not under-stocked.
  double get dailyRate =>
      math.max(days <= 0 ? 0 : qty / days, recentQty / 7).toDouble();

  /// Days the stock will last at [dailyRate]; null when it is not selling.
  double? get daysLeft => dailyRate <= 0 ? null : stock / dailyRate;

  bool get isOut => stock <= 0;
  bool get isLow => lowLimit > 0 && stock <= lowLimit;

  /// Selling and will run out within a week (or already low / out).
  bool get needsRestock =>
      dailyRate > 0 && (isOut || isLow || (daysLeft ?? 99) <= 7);

  /// Enough for two weeks, a bit more when demand is rising; whole units.
  double get suggestedOrder {
    if (dailyRate <= 0) return 0;
    final boost = trend == DemandTrend.rising
        ? (1 + (growthPercent! / 100)).clamp(1.0, 1.5)
        : 1.0;
    final need = dailyRate * 14 * boost - math.max(stock, 0);
    return need <= 0 ? 0 : need.ceilToDouble();
  }

  /// In stock but nothing sold in the whole range.
  bool get isSlow => qty <= 0 && stock > 0;
}

enum InsightTone { good, warning, bad, info }

class Insight {
  final InsightTone tone;
  final String title;
  final String message;

  /// The product it is about, if any (opens its history).
  final String? productId;

  const Insight(this.tone, this.title, this.message, {this.productId});
}

String _qty(double q, String unit) => '${formatQty(q)} $unit';

/// Everything shown on the Business History screen.
class BusinessHistory {
  final HistoryRange range;
  final PeriodTotals now;
  final PeriodTotals before;
  final List<HistoryBucket> buckets;
  final List<HistoryBucket> prevBuckets;
  final List<ProductTrend> products;

  /// Monday = 0: average sales on that weekday in the range.
  final List<int> weekdayAveragePaisa;

  const BusinessHistory({
    required this.range,
    required this.now,
    required this.before,
    required this.buckets,
    required this.prevBuckets,
    required this.products,
    required this.weekdayAveragePaisa,
  });

  /// Days with at least one sale... averaged over every day of the range.
  int get averagePerDayPaisa =>
      range.days == 0 ? 0 : now.salesPaisa ~/ range.days;

  HistoryBucket? get best => buckets.isEmpty || now.salesPaisa == 0
      ? null
      : buckets.reduce((a, b) => b.salesPaisa > a.salesPaisa ? b : a);

  /// Lowest bucket (only among buckets up to today).
  HistoryBucket? get worst => buckets.isEmpty || now.salesPaisa == 0
      ? null
      : buckets.reduce((a, b) => b.salesPaisa < a.salesPaisa ? b : a);

  /// Index into [weekdayNames]; null when there are no sales.
  int? get bestWeekday {
    if (now.salesPaisa == 0) return null;
    var best = 0;
    for (var i = 1; i < 7; i++) {
      if (weekdayAveragePaisa[i] > weekdayAveragePaisa[best]) best = i;
    }
    return best;
  }

  List<ProductTrend> get topSellers => products.where((p) => p.qty > 0).toList()
    ..sort((a, b) => b.amountPaisa.compareTo(a.amountPaisa));

  List<ProductTrend> get rising => products
      .where((p) =>
          p.trend == DemandTrend.rising || p.trend == DemandTrend.newDemand)
      .toList()
    ..sort(
        (a, b) => (b.growthPercent ?? 1e9).compareTo(a.growthPercent ?? 1e9));

  List<ProductTrend> get falling =>
      products.where((p) => p.trend == DemandTrend.falling).toList()
        ..sort((a, b) => a.growthPercent!.compareTo(b.growthPercent!));

  List<ProductTrend> get restock =>
      products.where((p) => p.needsRestock).toList()
        ..sort((a, b) => (a.daysLeft ?? 0).compareTo(b.daysLeft ?? 0));

  List<ProductTrend> get slow => products.where((p) => p.isSlow).toList()
    ..sort((a, b) => b.stock.compareTo(a.stock));

  /// The advice, most important first.
  List<Insight> get insights {
    final out = <Insight>[];
    final prev = range.previousLabel;
    final salesChange = changePercent(now.salesPaisa, before.salesPaisa);
    if (now.salesPaisa == 0 && before.salesPaisa == 0) {
      return const [
        Insight(InsightTone.info, 'No sales yet',
            'Sales of this period will show their ups and downs here.'),
      ];
    }
    for (final p in restock.take(5)) {
      final left = p.isOut
          ? 'is out of stock'
          : 'has about ${p.daysLeft!.floor()} day(s) of stock left '
              '(${_qty(p.stock, p.unit)})';
      out.add(Insight(
          p.isOut ? InsightTone.bad : InsightTone.warning,
          'Restock ${p.name}',
          '${p.name} $left. It sells about '
              '${_qty(double.parse(p.dailyRate.toStringAsFixed(1)), p.unit)} '
              'a day'
              '${p.suggestedOrder > 0 ? ': buy about ${_qty(p.suggestedOrder, p.unit)} for 2 weeks.' : '.'}',
          productId: p.productId));
    }
    if (salesChange != null && salesChange.abs() >= 5) {
      final up = salesChange > 0;
      out.add(Insight(
          up ? InsightTone.good : InsightTone.bad,
          up
              ? 'Sales are up ${changeText(salesChange)}'
              : 'Sales are down ${changeText(salesChange)}',
          '${formatRupees(now.salesPaisa)} against '
          '${formatRupees(before.salesPaisa)} in the $prev.'));
    }
    for (final p in rising.take(3)) {
      out.add(Insight(
          InsightTone.good,
          '${p.name}: demand is rising',
          p.trend == DemandTrend.newDemand
              ? 'Sold ${_qty(p.qty, p.unit)}; nothing in the $prev. '
                  'Keep it in stock.'
              : 'Sold ${_qty(p.qty, p.unit)}, ${changeText(p.growthPercent)} '
                  'from ${_qty(p.prevQty, p.unit)}. Keep more stock of it.',
          productId: p.productId));
    }
    for (final p in falling.take(3)) {
      out.add(Insight(
          InsightTone.warning,
          '${p.name}: demand is falling',
          'Sold ${_qty(p.qty, p.unit)}, ${changeText(p.growthPercent)} '
              'from ${_qty(p.prevQty, p.unit)}. Buy less until it picks up.',
          productId: p.productId));
    }
    final profitChange =
        changePercent(now.netProfitPaisa, before.netProfitPaisa);
    if (now.netProfitPaisa < 0) {
      out.add(Insight(
          InsightTone.bad,
          'Running at a loss',
          'Net loss of ${formatRupees(-now.netProfitPaisa)}: expenses and '
              'cost are more than sales.'));
    } else if (profitChange != null && profitChange.abs() >= 10) {
      out.add(Insight(
          profitChange > 0 ? InsightTone.good : InsightTone.warning,
          'Profit ${profitChange > 0 ? 'up' : 'down'} ${changeText(profitChange)}',
          'Net profit ${formatRupees(now.netProfitPaisa)} against '
              '${formatRupees(before.netProfitPaisa)}.'));
    }
    final expChange = changePercent(now.expensesPaisa, before.expensesPaisa);
    if (expChange != null &&
        expChange >= 20 &&
        (salesChange == null || expChange > salesChange + 10)) {
      out.add(Insight(
          InsightTone.warning,
          'Expenses growing faster',
          'Expenses ${changeText(expChange)} while sales '
              '${changeText(salesChange)}. Check where the money goes.'));
    }
    if (now.udhaarGivenPaisa > 0 &&
        now.udhaarGivenPaisa > now.udhaarRecoveredPaisa * 1.5) {
      out.add(Insight(
          InsightTone.warning,
          'Udhaar is piling up',
          '${formatRupees(now.udhaarGivenPaisa)} given, only '
              '${formatRupees(now.udhaarRecoveredPaisa)} recovered. '
              'Send reminders from Khata.'));
    }
    final wd = bestWeekday;
    if (wd != null && range.days >= 14) {
      out.add(Insight(
          InsightTone.info,
          'Busiest day: ${weekdayNames[wd]}',
          'About ${formatRupees(weekdayAveragePaisa[wd])} on an average '
              '${weekdayNames[wd]}. Have full stock and help ready.'));
    }
    for (final p in slow.take(3)) {
      out.add(Insight(
          InsightTone.info,
          '${p.name}: not selling',
          'None sold in this period; ${_qty(p.stock, p.unit)} in stock. '
              'Avoid buying more; try a discount.',
          productId: p.productId));
    }
    return out;
  }
}

/// Weekday averages from daily sales: Monday = 0.
List<int> weekdayAverages(Map<String, int> daily, DateTime from, DateTime to) {
  final sum = List<int>.filled(7, 0);
  final count = List<int>.filled(7, 0);
  for (var d = from; !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 1)) {
    final k = '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    sum[d.weekday - 1] += daily[k] ?? 0;
    count[d.weekday - 1]++;
  }
  return [for (var i = 0; i < 7; i++) count[i] == 0 ? 0 : sum[i] ~/ count[i]];
}
