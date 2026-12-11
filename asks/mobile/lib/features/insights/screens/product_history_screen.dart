import 'package:flutter/material.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/insights/models/business_history.dart';
import 'package:asks/features/insights/screens/history_widgets.dart';
import 'package:asks/features/insights/services/business_history_service.dart';
import 'package:asks/features/inventory/models/product_model.dart'
    show formatQty;

/// One product in Business History: how much sold day by day (or month by
/// month), its demand trend, how long the stock lasts and what to buy.
class ProductHistoryScreen extends StatefulWidget {
  const ProductHistoryScreen(
      {super.key, required this.product, required this.range});

  final ProductTrend product;
  final HistoryRange range;

  @override
  State<ProductHistoryScreen> createState() => _ProductHistoryScreenState();
}

class _ProductHistoryScreenState extends State<ProductHistoryScreen> {
  List<(HistoryBucket, int)>? _buckets;
  bool _showQty = true;

  @override
  void initState() {
    super.initState();
    BusinessHistoryService()
        .productBuckets(widget.product.productId, widget.range)
        .then((b) {
      if (mounted) setState(() => _buckets = b);
    }).catchError((_) {
      if (mounted) setState(() => _buckets = const []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final r = widget.range;
    final (demand, demandColor) = demandLook(p);
    final b = _buckets;
    // Quantities come x1000 (see BusinessHistoryService.productBuckets).
    final chart = b == null
        ? const <HistoryBucket>[]
        : [
            for (final (q, a) in b)
              HistoryBucket(q.label, q.start, _showQty ? q.salesPaisa : a),
          ];
    final busiest = chart.isEmpty || p.qty <= 0
        ? null
        : chart.reduce((x, y) => y.salesPaisa > x.salesPaisa ? y : x);
    return Scaffold(
      appBar: AppBar(title: Text(p.name)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            HeroCard(
              margin: const EdgeInsets.only(top: 8, bottom: 4),
              label: '${r.label} · sold',
              value: '${formatQty(p.qty)} ${p.unit}',
              trailing: ChangeBadge(p.growthPercent, onDark: true),
              stats: [
                HeroStat('Sales', formatRupees(p.amountPaisa),
                    Icons.point_of_sale_rounded),
                HeroStat('Before', '${formatQty(p.prevQty)} ${p.unit}',
                    Icons.history_rounded),
                HeroStat('Stock now', '${formatQty(p.stock)} ${p.unit}',
                    Icons.inventory_2_rounded),
              ],
            ),
            SectionCard(
              title: 'Sold per ${r.bucketWord}',
              icon: Icons.show_chart_rounded,
              trailing: SegmentedButton<bool>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: [
                  ButtonSegment(value: true, label: Text(p.unit)),
                  const ButtonSegment(value: false, label: Text('Rs')),
                ],
                selected: {_showQty},
                onSelectionChanged: (s) => setState(() => _showQty = s.first),
              ),
              children: [
                if (b == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  UpsDownsChart(
                    now: chart,
                    color: demandColor,
                    valueText: _showQty
                        ? (v) => formatQty(v / 1000)
                        : (v) => formatRupees(v),
                  ),
              ],
            ),
            SectionCard(
              title: 'Demand',
              icon: Icons.insights_rounded,
              color: demandColor,
              trailing: Pill(demand, color: demandColor),
              children: [
                KeyValueRow('Sold in ${r.label.toLowerCase()}',
                    '${formatQty(p.qty)} ${p.unit}'),
                KeyValueRow('Sold in the ${r.previousLabel}',
                    '${formatQty(p.prevQty)} ${p.unit}'),
                KeyValueRow('Change', changeText(p.growthPercent),
                    color: (p.growthPercent ?? 1) >= 0 ? upColor : downColor,
                    bold: true),
                KeyValueRow('Sold in the last 7 days',
                    '${formatQty(p.recentQty)} ${p.unit}'),
                KeyValueRow('Average per day',
                    '${formatQty(double.parse(p.dailyRate.toStringAsFixed(2)))} ${p.unit}'),
                if (busiest != null && busiest.salesPaisa > 0)
                  KeyValueRow(
                      'Best ${r.bucketWord}',
                      r.monthly
                          ? '${busiest.label} ${busiest.start.year}'
                          : shortDate(busiest.start)),
              ],
            ),
            SectionCard(
              title: 'Stock and buying',
              icon: Icons.inventory_rounded,
              color: p.needsRestock ? AppColors.damagedDark : AppColors.cash,
              children: [
                KeyValueRow('In stock now', '${formatQty(p.stock)} ${p.unit}',
                    bold: true, color: p.isOut ? AppColors.expired : null),
                KeyValueRow('Lasts about', daysLeftText(p)),
                if (p.lowLimit > 0)
                  KeyValueRow(
                      'Low stock limit', '${formatQty(p.lowLimit)} ${p.unit}'),
                const SizedBox(height: 6),
                InsightTile(_advice(p)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static Insight _advice(ProductTrend p) {
    if (p.needsRestock && p.suggestedOrder > 0) {
      return Insight(
          p.isOut ? InsightTone.bad : InsightTone.warning,
          'Buy about ${formatQty(p.suggestedOrder)} ${p.unit}',
          'Enough for 2 weeks at the current speed'
              '${p.trend == DemandTrend.rising ? ', with extra for the rising demand' : ''}.');
    }
    return switch (p.trend) {
      DemandTrend.notSold => p.stock > 0
          ? const Insight(InsightTone.info, 'Do not buy more yet',
              'Nothing sold in this period. Try a discount or keep it in front.')
          : const Insight(
              InsightTone.info, 'No demand', 'Not sold and not in stock.'),
      DemandTrend.falling => const Insight(InsightTone.warning, 'Buy less',
          'Demand is falling; buy smaller amounts until it picks up.'),
      DemandTrend.rising || DemandTrend.newDemand => const Insight(
          InsightTone.good,
          'Demand is rising',
          'Stock is fine for now; keep an eye on it.'),
      DemandTrend.steady => const Insight(InsightTone.good, 'Stock is fine',
          'Selling steadily and enough stock for more than a week.'),
    };
  }
}
