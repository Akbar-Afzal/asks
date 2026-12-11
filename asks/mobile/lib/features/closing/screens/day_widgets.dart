// ASKS — Day cards shared by Dukaan Band and Full Day: products sold,
// stock left, stock changes, suppliers and damaged / expired of the day.

import 'package:flutter/material.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/closing/models/stock_changes.dart';
import 'package:asks/features/inventory/models/product_model.dart'
    show formatQty;
import 'package:asks/features/reports/models/financials.dart';

/// Coloured money tile: label, amount, icon.
class DayTile extends StatelessWidget {
  const DayTile(
      {super.key,
      required this.label,
      required this.value,
      required this.icon,
      required this.color});

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(4),
      elevation: 1,
      shadowColor: Colors.black12,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          IconCircle(icon: icon, color: color, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: AppColors.muted)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

/// Two tiles side by side, sized by their content.
Widget tilePair(Widget a, Widget b) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [Expanded(child: a), Expanded(child: b)],
      ),
    );

class ProductsSoldCard extends StatelessWidget {
  const ProductsSoldCard({super.key, required this.d});
  final ReportData d;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Products sold',
      icon: Icons.shopping_basket_rounded,
      color: AppColors.bank,
      trailing:
          Pill('${formatQty(d.itemsSoldCount)} items', color: AppColors.bank),
      children: [
        if (d.productsSold.isEmpty)
          Text('No products sold yet.',
              style: TextStyle(color: AppColors.muted))
        else
          for (final p in d.productsSold)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(
                  child: Text(p.name,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                ),
                Pill('${formatQty(p.quantity)} ${p.unit}',
                    color: AppColors.bank),
                const SizedBox(width: 10),
                SizedBox(
                  width: 92,
                  child: Text(formatRupees(p.amountPaisa),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
      ],
    );
  }
}

/// Every product with what is left now: red when out, yellow when low.
class StockLeftCard extends StatefulWidget {
  const StockLeftCard({super.key, required this.d, this.limit = 8});
  final ReportData d;

  /// Rows shown before "Show all".
  final int limit;

  @override
  State<StockLeftCard> createState() => _StockLeftCardState();
}

class _StockLeftCardState extends State<StockLeftCard> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final items = [...widget.d.stockItems]..sort((a, b) {
        int rank(StockItem i) => i.isOut ? 0 : (i.isLow ? 1 : 2);
        final r = rank(a).compareTo(rank(b));
        return r != 0
            ? r
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    final shown = _all ? items : items.take(widget.limit).toList();
    final low = items.where((i) => i.isLow).length;
    return SectionCard(
      title: 'Stock left',
      icon: Icons.inventory_2_rounded,
      color: Colors.teal,
      trailing: low > 0
          ? Pill('$low low', color: AppColors.damagedDark)
          : const Pill('All fine', color: AppColors.cash),
      children: [
        KeyValueRow('Stock value', formatRupees(widget.d.stock.valuePaisa),
            bold: true),
        if (items.isEmpty)
          Text('No products yet.', style: TextStyle(color: AppColors.muted)),
        for (final i in shown)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Icon(
                  i.isOut
                      ? Icons.remove_circle_rounded
                      : i.isLow
                          ? Icons.warning_amber_rounded
                          : Icons.check_circle_rounded,
                  size: 18,
                  color: i.isOut
                      ? AppColors.expired
                      : i.isLow
                          ? AppColors.damaged
                          : AppColors.cash),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(i.name, style: const TextStyle(fontSize: 15))),
              Text('${formatQty(i.quantity)} ${i.unit}',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: i.isOut
                          ? AppColors.expired
                          : i.isLow
                              ? AppColors.damagedDark
                              : AppColors.ink)),
            ]),
          ),
        if (items.length > widget.limit)
          TextButton(
            onPressed: () => setState(() => _all = !_all),
            child: Text(_all ? 'Show less' : 'Show all ${items.length}'),
          ),
      ],
    );
  }
}

class SuppliersDayCard extends StatelessWidget {
  const SuppliersDayCard({super.key, required this.d});
  final ReportData d;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Suppliers',
      icon: Icons.local_shipping_rounded,
      color: AppColors.bank,
      children: [
        KeyValueRow('Bought (purchases)', formatRupees(d.purchasedPaisa)),
        KeyValueRow('Paid to suppliers', formatRupees(d.paidToSuppliersPaisa)),
        KeyValueRow('Received from suppliers',
            formatRupees(d.receivedFromSuppliersPaisa)),
        const Divider(),
        KeyValueRow(
            'Total owed to suppliers now', formatRupees(d.payablesPaisa),
            bold: true,
            color: d.payablesPaisa > 0 ? Colors.red.shade700 : null),
      ],
    );
  }
}

class UdhaarDayCard extends StatelessWidget {
  const UdhaarDayCard({super.key, required this.d});
  final ReportData d;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Udhaar',
      icon: Icons.menu_book_rounded,
      color: AppColors.udhaar,
      children: [
        KeyValueRow('New Udhaar given', formatRupees(d.udhaarGivenPaisa)),
        KeyValueRow('Udhaar recovered', formatRupees(d.udhaarRecoveredPaisa),
            color: AppColors.cash),
        const Divider(),
        KeyValueRow(
            'Total owed by customers now', formatRupees(d.receivablesPaisa),
            bold: true),
      ],
    );
  }
}

/// Damaged (yellow) and expired (red) with the reason; nothing when none.
class LossesCard extends StatelessWidget {
  const LossesCard({super.key, required this.d});
  final ReportData d;

  @override
  Widget build(BuildContext context) {
    if (d.losses.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      title: 'Damaged / Expired',
      icon: Icons.report_gmailerrorred_rounded,
      color: AppColors.expired,
      children: [
        for (final l in d.losses)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Pill(l.reason == 'expired' ? 'Expired' : 'Damaged',
                  color: l.reason == 'expired'
                      ? AppColors.expired
                      : AppColors.damagedDark),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: '${l.name} ${formatQty(l.quantity)} ${l.unit}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (l.note != null)
                    TextSpan(
                        text: '\nReason: ${l.note}',
                        style: TextStyle(color: AppColors.muted)),
                ])),
              ),
            ]),
          ),
      ],
    );
  }
}

/// Colour of each stock change: in green, sold blue, damaged yellow,
/// expired red.
Map<String, Color> get stockChangeColors => {
      'in': AppColors.cash,
      'sold': AppColors.bank,
      'damaged': AppColors.damagedDark,
      'expired': AppColors.expired,
      'returned': Colors.purple,
      'corrected': AppColors.muted,
    };

/// Today's (or [title]'s period's) stock in / out per product: "+10 in",
/// "-3 sold", "-2 damaged".
class StockChangesCard extends StatelessWidget {
  const StockChangesCard(
      {super.key,
      required this.changes,
      this.title = 'Stock changes today',
      this.emptyText = 'No stock changes today.'});
  final StockChanges changes;
  final String title;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final c = changes;
    return SectionCard(
      title: title,
      icon: Icons.swap_vert_rounded,
      color: AppColors.seed,
      children: [
        if (c.isEmpty)
          Text(emptyText,
              style: TextStyle(color: AppColors.muted))
        else ...[
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final k in stockChangeKinds)
              if (c.productCounts[k]! > 0)
                Pill('${stockChangeLabels[k]}: ${c.productCounts[k]}',
                    color: stockChangeColors[k]!),
          ]),
          const SizedBox(height: 6),
          for (final p in c.products)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    for (final k in stockChangeKinds)
                      if ((p.byKind[k] ?? 0) > 0)
                        Pill(
                            '${k == 'in' ? '+' : '-'}'
                            '${formatQty(p.byKind[k]!)} ${p.unit} '
                            '${stockChangeLabels[k]!.toLowerCase()}',
                            color: stockChangeColors[k]!),
                  ]),
                  if (p.notes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text('Reason: ${p.notes.join(', ')}',
                          style:
                              TextStyle(fontSize: 13, color: AppColors.muted)),
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
