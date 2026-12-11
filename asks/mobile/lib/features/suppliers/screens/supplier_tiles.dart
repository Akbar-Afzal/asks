import 'package:flutter/material.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/inventory/models/product_model.dart'
    show formatQty;
import 'package:asks/features/suppliers/models/purchase_model.dart';
import 'package:asks/features/suppliers/models/supplier_model.dart';
import 'package:asks/features/suppliers/models/supplier_payment.dart';

/// Colour + icon per supplier entry: purchase blue, paid red,
/// received green, return purple.
({Color color, IconData icon}) supplierEntryLook(String kind) => switch (kind) {
      'purchase' => (color: AppColors.bank, icon: Icons.local_shipping_rounded),
      'paid' => (color: Colors.red.shade600, icon: Icons.north_east_rounded),
      'received' => (color: AppColors.cash, icon: Icons.south_west_rounded),
      _ => (
          color: Colors.purple.shade400,
          icon: Icons.assignment_return_rounded
        ),
    };

/// One purchase card: supplier, every product line, paid / due.
/// Used on the Purchases tab, the supplier screen and Supplier History.
class PurchaseTile extends StatelessWidget {
  const PurchaseTile(
      {super.key, required this.purchase, this.showSupplier = true});

  final Purchase purchase;
  final bool showSupplier;

  @override
  Widget build(BuildContext context) {
    final p = purchase;
    final look = supplierEntryLook('purchase');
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
                  Text(showSupplier ? p.supplierName : 'Purchase',
                      style: const TextStyle(
                          fontSize: 16.5, fontWeight: FontWeight.w700)),
                  Text(
                      showSupplier
                          ? 'Purchase · ${clockText(p.time)}'
                          : clockText(p.time),
                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ],
              ),
            ),
            Text(formatRupees(p.totalPaisa),
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ]),
          if (p.items.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
              decoration: BoxDecoration(
                color: look.color.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(children: [
                for (final i in p.items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Icon(Icons.inventory_2_outlined,
                          size: 16, color: AppColors.muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(
                                text: i.productName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            TextSpan(
                                text: '   ${formatQty(i.quantity)} ${i.unit}'
                                    ' x ${formatRupees(i.unitCostPaisa)}',
                                style: TextStyle(
                                    color: AppColors.muted, fontSize: 13)),
                          ]),
                          style: const TextStyle(fontSize: 14.5),
                        ),
                      ),
                      Text(formatRupees(i.lineTotalPaisa),
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w600)),
                    ]),
                  ),
              ]),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 4, children: [
            Pill('Paid ${formatRupees(p.paidPaisa)}', color: AppColors.cash),
            if (p.duePaisa > 0)
              Pill('Due ${formatRupees(p.duePaisa)}',
                  color: Colors.red.shade600),
          ]),
        ],
      ),
    );
  }
}

/// One Paid / Received / Return card.
class PaymentTile extends StatelessWidget {
  const PaymentTile(
      {super.key, required this.payment, this.showSupplier = true});

  final SupplierPayment payment;
  final bool showSupplier;

  @override
  Widget build(BuildContext context) {
    final p = payment;
    final look = supplierEntryLook(p.direction);
    final returned = p.returnedText;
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
                  Text(showSupplier ? p.supplierName : p.directionLabel,
                      style: const TextStyle(
                          fontSize: 16.5, fontWeight: FontWeight.w700)),
                  Text(
                      showSupplier
                          ? '${p.directionLabel} · ${clockText(p.time)}'
                          : clockText(p.time),
                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ],
              ),
            ),
            Text(formatRupees(p.amountPaisa),
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: look.color)),
          ]),
          if (returned != null ||
              (p.method != null && p.direction != 'return') ||
              p.purchaseId != null ||
              p.note != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 54),
              child: Wrap(spacing: 6, runSpacing: 4, children: [
                if (returned != null)
                  Pill(returned,
                      color: look.color, icon: Icons.inventory_2_outlined),
                if (p.method != null && p.direction != 'return')
                  Pill(supplierMethodLabel(p.method!),
                      color: AppColors.method[p.method] ?? AppColors.muted),
                if (p.purchaseId != null)
                  const Pill('with purchase', color: AppColors.bank),
                if (p.note != null)
                  Text(p.note!,
                      style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
              ]),
            ),
        ],
      ),
    );
  }
}

/// Supplier row on the Payables tab.
class SupplierCard extends StatelessWidget {
  const SupplierCard(
      {super.key, required this.supplier, this.onTap, this.trailing});

  final Supplier supplier;
  final VoidCallback? onTap;

  /// E.g. the Edit / Remove menu.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final s = supplier;
    final color = supplierBalanceColor(s.balancePaisa);
    return StripeCard(
      color: color,
      onTap: onTap,
      child: Row(children: [
        CircleAvatar(
          radius: 22,
          backgroundColor: AppColors.bank.withValues(alpha: 0.12),
          child: Text(s.name.isEmpty ? '?' : s.name[0].toUpperCase(),
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.bank)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.name,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700)),
              if (s.company != null)
                Text(s.company!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink)),
              if (s.phone != null || s.email != null)
                Text(
                    [
                      if (s.phone != null) s.phone!,
                      if (s.email != null) s.email!
                    ].join('  ·  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
            ],
          ),
        ),
        Pill(supplierBalanceText(s.balancePaisa), color: color),
        if (trailing != null) trailing!,
      ]),
    );
  }
}
