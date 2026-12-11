// ASKS — Supplier History: purchases (with every product), money paid,
// money received and returns as cards grouped by day, with filter chips.
// For one supplier, or all suppliers (History button on Suppliers).

import 'package:flutter/material.dart';

import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/suppliers/models/purchase_model.dart';
import 'package:asks/features/suppliers/models/supplier_payment.dart';
import 'package:asks/features/suppliers/screens/supplier_tiles.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';

enum _Kind { all, purchases, paid, received, returns }

class _Entry {
  const _Entry(this.time, this.kind, this.purchase, this.payment);
  final DateTime time;
  final _Kind kind;
  final Purchase? purchase;
  final SupplierPayment? payment;
}

class SupplierHistoryScreen extends StatefulWidget {
  const SupplierHistoryScreen({super.key, this.supplierId, this.title});

  /// Null = all suppliers.
  final String? supplierId;
  final String? title;

  @override
  State<SupplierHistoryScreen> createState() => _SupplierHistoryScreenState();
}

class _SupplierHistoryScreenState extends State<SupplierHistoryScreen> {
  final _service = SupplierService();
  List<_Entry> _all = const [];
  _Kind _kind = _Kind.all;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final id = widget.supplierId ?? '';
      final purchases = await _service.purchases(supplierId: id);
      final payments = await _service.payments(supplierId: id);
      final entries = <_Entry>[
        for (final p in purchases) _Entry(p.time, _Kind.purchases, p, null),
        for (final p in payments)
          // The part paid with a purchase is shown inside that purchase.
          if (p.purchaseId == null)
            _Entry(
                p.time,
                switch (p.direction) {
                  'paid' => _Kind.paid,
                  'received' => _Kind.received,
                  _ => _Kind.returns,
                },
                null,
                p),
      ]..sort((a, b) => b.time.compareTo(a.time));
      if (!mounted) return;
      setState(() {
        _all = entries;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  int _total(_Kind k) => _all.where((e) => e.kind == k).fold<int>(
      0, (s, e) => s + (e.purchase?.totalPaisa ?? e.payment?.amountPaisa ?? 0));

  @override
  Widget build(BuildContext context) {
    final one = widget.supplierId != null;
    final shown =
        _kind == _Kind.all ? _all : _all.where((e) => e.kind == _kind).toList();
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = Center(child: EmptyState(_error!, icon: Icons.error_outline));
    } else {
      final paidWithPurchases =
          _all.fold<int>(0, (s, e) => s + (e.purchase?.paidPaisa ?? 0));
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            HeroCard(
              label: 'Total bought',
              value: formatRupees(_total(_Kind.purchases)),
              stats: [
                HeroStat(
                    'Paid',
                    formatRupees(_total(_Kind.paid) + paidWithPurchases),
                    Icons.north_east_rounded),
                HeroStat('Received', formatRupees(_total(_Kind.received)),
                    Icons.south_west_rounded),
                HeroStat('Returns', formatRupees(_total(_Kind.returns)),
                    Icons.assignment_return_rounded),
              ],
            ),
            FilterChips<_Kind>(
              values: _Kind.values,
              labels: const {
                _Kind.all: 'All',
                _Kind.purchases: 'Purchases',
                _Kind.paid: 'Paid',
                _Kind.received: 'Received',
                _Kind.returns: 'Returns',
              },
              selected: _kind,
              onSelected: (k) => setState(() => _kind = k),
            ),
            if (shown.isEmpty)
              const EmptyState('Nothing recorded yet.',
                  icon: Icons.local_shipping_outlined)
            else
              ...groupedByDay<_Entry>(
                shown,
                (e) => e.time,
                (e) => e.purchase != null
                    ? PurchaseTile(purchase: e.purchase!, showSupplier: !one)
                    : PaymentTile(payment: e.payment!, showSupplier: !one),
              ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.title == null
              ? 'Supplier History'
              : '${widget.title} · History')),
      body: SafeArea(child: body),
    );
  }
}
