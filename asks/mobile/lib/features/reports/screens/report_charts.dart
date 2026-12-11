// ASKS — Charts for Reports and Dukaan Band (fl_chart): sales trend bars,
// donut with legend, and simple horizontal comparison / ranking bars.

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/features/reports/models/financials.dart';

/// Colours for categories without a fixed colour (expenses, products).
const chartPalette = [
  Color(0xFF0B6E4F),
  Color(0xFF1E5AA8),
  Color(0xFFE08A00),
  Color(0xFF8E44AD),
  Color(0xFFD32F2F),
  Color(0xFF00897B),
  Color(0xFF6D4C41),
  Color(0xFF546E7A),
];

/// "Rs 1.2k", "Rs 3.4L" for chart axes.
String compactRupees(int paisa) {
  final r = paisa / 100;
  if (r >= 100000) return 'Rs ${(r / 100000).toStringAsFixed(1)}L';
  if (r >= 1000) return 'Rs ${(r / 1000).toStringAsFixed(1)}k';
  return 'Rs ${r.round()}';
}

class SalesTrendChart extends StatelessWidget {
  const SalesTrendChart({super.key, required this.points});

  final List<TrendPoint> points;

  @override
  Widget build(BuildContext context) {
    final maxY = points.fold<int>(0, (m, p) => math.max(m, p.salesPaisa));
    if (maxY == 0) {
      return SizedBox(
        height: 80,
        child: Center(
            child: Text('No sales in this period yet.',
                style: TextStyle(color: AppColors.muted))),
      );
    }
    // Show about 7 labels, whatever the number of bars.
    final every = math.max(1, (points.length / 7).ceil());
    final barWidth =
        points.length > 20 ? 6.0 : (points.length > 10 ? 10.0 : 16.0);
    return SizedBox(
      height: 190,
      child: BarChart(
        BarChartData(
          maxY: maxY * 1.15,
          alignment: BarChartAlignment.spaceAround,
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: maxY / 3,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: Colors.grey.shade200, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => AppColors.ink,
              getTooltipItem: (group, _, rod, __) => BarTooltipItem(
                '${points[group.x].label}\n${formatRupees(rod.toY.round())}',
                const TextStyle(color: Colors.white, fontSize: 12),
              ),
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
                    : Text(compactRupees(v.round()),
                        style: TextStyle(fontSize: 10, color: AppColors.muted)),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                getTitlesWidget: (v, meta) {
                  final i = v.toInt();
                  if (i < 0 || i >= points.length || i % every != 0) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(points[i].label,
                        style: TextStyle(fontSize: 10, color: AppColors.muted)),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < points.length; i++)
              BarChartGroupData(x: i, barRods: [
                BarChartRodData(
                  toY: points[i].salesPaisa.toDouble(),
                  width: barWidth,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(5)),
                  gradient: const LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [AppColors.seed, AppColors.brandLight],
                  ),
                ),
              ]),
          ],
        ),
      ),
    );
  }
}

class ChartSlice {
  const ChartSlice(this.label, this.paisa, this.color);
  final String label;
  final int paisa;
  final Color color;
}

/// Donut on the left, legend with amounts and percent on the right.
class DonutWithLegend extends StatelessWidget {
  const DonutWithLegend(
      {super.key, required this.slices, required this.centerLabel});

  final List<ChartSlice> slices;
  final String centerLabel;

  @override
  Widget build(BuildContext context) {
    final shown = slices.where((s) => s.paisa > 0).toList();
    final total = shown.fold<int>(0, (s, e) => s + e.paisa);
    if (total == 0) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Text('Nothing recorded in this period.',
            style: TextStyle(color: AppColors.muted)),
      );
    }
    return Row(children: [
      SizedBox(
        width: 120,
        height: 120,
        child: Stack(alignment: Alignment.center, children: [
          PieChart(PieChartData(
            sectionsSpace: 2,
            centerSpaceRadius: 36,
            startDegreeOffset: -90,
            sections: [
              for (final s in shown)
                PieChartSectionData(
                  value: s.paisa.toDouble(),
                  color: s.color,
                  radius: 20,
                  showTitle: false,
                ),
            ],
          )),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text(compactRupees(total),
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            Text(centerLabel,
                style: TextStyle(fontSize: 10, color: AppColors.muted)),
          ]),
        ]),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final s in shown)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration:
                        BoxDecoration(color: s.color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(s.label,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5)),
                  ),
                  Text(
                      '${formatRupees(s.paisa)}  '
                      '${(s.paisa * 100 / total).round()}%',
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600)),
                ]),
              ),
          ],
        ),
      ),
    ]);
  }
}

/// Horizontal bars, each scaled to the largest value: for comparisons
/// (given vs recovered, in vs out) and top lists.
class HBars extends StatelessWidget {
  const HBars({super.key, required this.bars, this.valueText});

  final List<ChartSlice> bars;

  /// How to write a value; default rupees.
  final String Function(ChartSlice)? valueText;

  @override
  Widget build(BuildContext context) {
    final maxV = bars.fold<int>(0, (m, b) => math.max(m, b.paisa));
    return Column(children: [
      for (final b in bars)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text(b.label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14)),
                ),
                Text(valueText?.call(b) ?? formatRupees(b.paisa),
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: b.color)),
              ]),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: maxV == 0 ? 0 : b.paisa / maxV,
                  minHeight: 9,
                  color: b.color,
                  backgroundColor: b.color.withValues(alpha: 0.12),
                ),
              ),
            ],
          ),
        ),
    ]);
  }
}
