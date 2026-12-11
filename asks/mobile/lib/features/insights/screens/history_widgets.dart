// ASKS — Business History widgets: the ups-and-downs line chart (this
// period against the one before), change tiles, insight tiles and product
// demand cards.

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/insights/models/business_history.dart';
import 'package:asks/features/inventory/models/product_model.dart'
    show formatQty;
import 'package:asks/features/reports/screens/report_charts.dart'
    show compactRupees;

const _prevColor = Color(0xFF9AA8A2);
const upColor = AppColors.cash;
const downColor = AppColors.expired;

/// Two lines: this period (green, filled) and the one before (grey, dashed).
class UpsDownsChart extends StatelessWidget {
  const UpsDownsChart({
    super.key,
    required this.now,
    this.before = const [],
    this.valueText = compactRupees,
    this.color = AppColors.seed,
  });

  final List<HistoryBucket> now;
  final List<HistoryBucket> before;
  final String Function(int) valueText;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final maxY =
        [...now, ...before].fold<int>(0, (m, b) => math.max(m, b.salesPaisa));
    if (maxY == 0) {
      return SizedBox(
        height: 90,
        child: Center(
            child: Text('No sales in this period yet.',
                style: TextStyle(color: AppColors.muted))),
      );
    }
    final every = math.max(1, (now.length / 7).ceil());
    List<FlSpot> spots(List<HistoryBucket> b) => [
          for (var i = 0; i < b.length && i < now.length; i++)
            FlSpot(i.toDouble(), b[i].salesPaisa.toDouble()),
        ];
    return Column(children: [
      SizedBox(
        height: 210,
        child: LineChart(
          LineChartData(
            minY: 0,
            maxY: maxY * 1.15,
            minX: 0,
            maxX: math.max(1, now.length - 1).toDouble(),
            borderData: FlBorderData(show: false),
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: maxY / 3,
              getDrawingHorizontalLine: (_) =>
                  FlLine(color: Colors.grey.shade200, strokeWidth: 1),
            ),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => AppColors.ink,
                getTooltipItems: (spots) => [
                  for (final s in spots)
                    LineTooltipItem(
                      '${s.barIndex == 0 ? now[s.x.toInt()].label : 'Before'}'
                      ': ${valueText(s.y.round())}',
                      TextStyle(
                          color:
                              s.barIndex == 0 ? Colors.white : Colors.white70,
                          fontSize: 12),
                    ),
                ],
              ),
            ),
            titlesData: FlTitlesData(
              topTitles:
                  const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles:
                  const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 52,
                  interval: maxY / 3,
                  getTitlesWidget: (v, meta) => v == meta.max
                      ? const SizedBox.shrink()
                      : Text(valueText(v.round()),
                          style:
                              TextStyle(fontSize: 10, color: AppColors.muted)),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 22,
                  interval: 1,
                  getTitlesWidget: (v, meta) {
                    final i = v.toInt();
                    if (v != i || i < 0 || i >= now.length || i % every != 0) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(now[i].label,
                          style:
                              TextStyle(fontSize: 10, color: AppColors.muted)),
                    );
                  },
                ),
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: spots(now),
                isCurved: true,
                preventCurveOverShooting: true,
                color: color,
                barWidth: 3,
                dotData: FlDotData(show: now.length <= 12),
                belowBarData: BarAreaData(
                  show: true,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      color.withValues(alpha: 0.28),
                      color.withValues(alpha: 0.02),
                    ],
                  ),
                ),
              ),
              if (before.isNotEmpty)
                LineChartBarData(
                  spots: spots(before),
                  isCurved: true,
                  preventCurveOverShooting: true,
                  color: _prevColor,
                  barWidth: 2,
                  dashArray: const [6, 4],
                  dotData: const FlDotData(show: false),
                ),
            ],
          ),
        ),
      ),
      if (before.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _legend(color, 'This period'),
            const SizedBox(width: 18),
            _legend(_prevColor, 'Before'),
          ]),
        ),
    ]);
  }

  Widget _legend(Color c, String text) => Row(children: [
        Container(
            width: 14,
            height: 4,
            decoration: BoxDecoration(
                color: c, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 6),
        Text(text, style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
      ]);
}

/// "▲ 12%" / "▼ 8%" / "New" in green / red.
class ChangeBadge extends StatelessWidget {
  const ChangeBadge(this.percent,
      {super.key, this.lowerIsBetter = false, this.onDark = false});

  final double? percent;

  /// Expenses: going up is bad.
  final bool lowerIsBetter;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final p = percent;
    final up = p == null || p > 0;
    final flat = p != null && p.round() == 0;
    final good = flat ? null : (up != lowerIsBetter);
    final color = onDark
        ? Colors.white
        : good == null
            ? AppColors.muted
            : good
                ? upColor
                : downColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: onDark
            ? Colors.white.withValues(alpha: 0.18)
            : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(
            flat
                ? Icons.trending_flat_rounded
                : up
                    ? Icons.trending_up_rounded
                    : Icons.trending_down_rounded,
            size: 16,
            color: color),
        const SizedBox(width: 4),
        Text(changeText(p),
            style: TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.w700, color: color)),
      ]),
    );
  }
}

/// A figure, the one before, and the change.
class ChangeTile extends StatelessWidget {
  const ChangeTile({
    super.key,
    required this.label,
    required this.now,
    required this.before,
    required this.icon,
    required this.color,
    this.lowerIsBetter = false,
  });

  final String label;
  final int now;
  final int before;
  final IconData icon;
  final Color color;
  final bool lowerIsBetter;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(4),
      elevation: 1,
      shadowColor: Colors.black12,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              IconCircle(icon: icon, color: color, size: 32),
              const Spacer(),
              ChangeBadge(changePercent(now, before),
                  lowerIsBetter: lowerIsBetter),
            ]),
            const SizedBox(height: 8),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: AppColors.muted)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(formatRupees(now),
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: now < 0 ? downColor : AppColors.ink)),
            ),
            Text('Before ${formatRupees(before)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ),
      ),
    );
  }
}

(Color, IconData) insightLook(InsightTone t) => switch (t) {
      InsightTone.good => (upColor, Icons.trending_up_rounded),
      InsightTone.warning => (AppColors.damagedDark, Icons.lightbulb_rounded),
      InsightTone.bad => (downColor, Icons.priority_high_rounded),
      InsightTone.info => (AppColors.bank, Icons.insights_rounded),
    };

class InsightTile extends StatelessWidget {
  const InsightTile(this.insight, {super.key, this.onTap});
  final Insight insight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = insightLook(insight.tone);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(12),
          border: Border(left: BorderSide(color: color, width: 4)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(insight.title,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: color == upColor ? AppColors.ink : color)),
                const SizedBox(height: 2),
                Text(insight.message,
                    style: TextStyle(fontSize: 13.5, color: AppColors.ink)),
              ],
            ),
          ),
          if (onTap != null)
            Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ]),
      ),
    );
  }
}

(String, Color) demandLook(ProductTrend p) => switch (p.trend) {
      DemandTrend.rising => ('Rising', upColor),
      DemandTrend.newDemand => ('New demand', upColor),
      DemandTrend.falling => ('Falling', downColor),
      DemandTrend.steady => ('Steady', AppColors.bank),
      DemandTrend.notSold => ('Not selling', AppColors.muted),
    };

String daysLeftText(ProductTrend p) {
  if (p.isOut) return 'Out of stock';
  final d = p.daysLeft;
  if (d == null) return 'Not moving';
  if (d >= 60) return '60+ days of stock';
  return '${d.floor()} day(s) of stock';
}

/// One product: sold, change, stock left and the buying advice.
class ProductTrendCard extends StatelessWidget {
  const ProductTrendCard(this.p, {super.key, this.onTap});
  final ProductTrend p;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (label, color) = demandLook(p);
    final stockColor = p.isOut
        ? AppColors.expired
        : p.needsRestock
            ? AppColors.damagedDark
            : AppColors.cash;
    return StripeCard(
      color: color,
      margin: const EdgeInsets.only(bottom: 8),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(p.name,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            Text(formatRupees(p.amountPaisa),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 4),
          Text(
              'Sold ${formatQty(p.qty)} ${p.unit}'
              ' · before ${formatQty(p.prevQty)} ${p.unit}',
              style: TextStyle(fontSize: 13, color: AppColors.muted)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 4, children: [
            Pill(label, color: color),
            if (p.qty > 0 && p.prevQty > 0) ChangeBadge(p.growthPercent),
            Pill('${formatQty(p.stock)} ${p.unit} · ${daysLeftText(p)}',
                color: stockColor, icon: Icons.inventory_2_rounded),
          ]),
          if (p.needsRestock && p.suggestedOrder > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  'Buy about ${formatQty(p.suggestedOrder)} ${p.unit} '
                  'for 2 weeks',
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.damagedDark)),
            ),
        ],
      ),
    );
  }
}
