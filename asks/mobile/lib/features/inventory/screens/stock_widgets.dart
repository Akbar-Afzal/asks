// ASKS — Inventory look: one colour and icon per kind of stock movement,
// and the card used by the Damaged / Expired tab and Inventory History.
//   damaged = yellow, expired = red (with the reason written), sold = green,
//   stock in / purchase = blue, correction = grey, supplier return = purple.

import 'package:flutter/material.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/inventory/models/product_model.dart';
import 'package:asks/features/inventory/models/stock_adjustment.dart';

({Color color, Color text, IconData icon}) movementLook(String reason) =>
    switch (reason) {
      'damaged' => (
          color: AppColors.damaged,
          text: AppColors.damagedDark,
          icon: Icons.heart_broken_rounded
        ),
      'expired' => (
          color: AppColors.expired,
          text: AppColors.expired,
          icon: Icons.event_busy_rounded
        ),
      'sale' => (
          color: AppColors.seed,
          text: AppColors.seed,
          icon: Icons.shopping_bag_rounded
        ),
      'stock_in' => (
          color: AppColors.cash,
          text: AppColors.cash,
          icon: Icons.add_box_rounded
        ),
      'purchase' => (
          color: AppColors.bank,
          text: AppColors.bank,
          icon: Icons.local_shipping_rounded
        ),
      'supplier_return' => (
          color: Colors.purple.shade400,
          text: Colors.purple.shade700,
          icon: Icons.assignment_return_rounded
        ),
      _ => (
          color: Colors.blueGrey.shade400,
          text: Colors.blueGrey.shade700,
          icon: Icons.tune_rounded
        ),
    };

/// Green when fine, yellow when low, red when out of stock.
Color stockColor(Product p) => p.isOut
    ? AppColors.expired
    : p.isLow
        ? AppColors.damagedDark
        : AppColors.cash;

class MovementCard extends StatelessWidget {
  const MovementCard({super.key, required this.m, this.showProduct = true});

  final StockAdjustment m;
  final bool showProduct;

  @override
  Widget build(BuildContext context) {
    final look = movementLook(m.reason);
    final up = m.quantityChange > 0;
    final qty =
        '${up ? '+' : '-'}${formatQty(m.quantityChange.abs())} ${m.unit}';
    final title = showProduct ? m.productName : m.reasonLabel;
    final reasonText = m.note;

    return StripeCard(
      color: look.color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            IconCircle(icon: look.icon, color: look.color, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 16.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    if (showProduct) Pill(m.reasonLabel, color: look.text),
                    Text(clockText(m.time),
                        style: TextStyle(fontSize: 13, color: AppColors.muted)),
                  ]),
                ],
              ),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(qty,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: up ? AppColors.cash : look.text)),
              if (m.amountPaisa != null)
                Text(formatRupees(m.amountPaisa!),
                    style: TextStyle(fontSize: 13, color: AppColors.muted)),
            ]),
          ]),
          if (m.reason == 'sale')
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 54),
              child: Text(
                  m.customerName == null
                      ? 'Walk-in sale'
                      : 'Sold to ${m.customerName}',
                  style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
            ),
          if (reasonText != null || m.isLoss)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: look.color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: m.isLoss ? 'Reason: ' : 'Note: ',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: look.text)),
                  TextSpan(text: reasonText ?? 'not given'),
                ]),
                style: const TextStyle(fontSize: 14),
              ),
            ),
        ],
      ),
    );
  }
}
