// ASKS — Inventory History: every stock movement (sold, stock in,
// purchases, damaged, expired, corrections, supplier returns) as cards
// grouped by day, with filter chips. For one product (from its Stock
// screen) or for the whole shop (History button on Inventory).

import 'package:flutter/material.dart';

import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/inventory/models/product_model.dart';
import 'package:asks/features/inventory/models/stock_adjustment.dart';
import 'package:asks/features/inventory/screens/stock_widgets.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';

class StockHistoryScreen extends StatefulWidget {
  const StockHistoryScreen({super.key, this.product});

  /// Null = all products.
  final Product? product;

  @override
  State<StockHistoryScreen> createState() => _StockHistoryScreenState();
}

class _StockHistoryScreenState extends State<StockHistoryScreen> {
  final _service = InventoryService();

  static const _filters = [
    '',
    'sale',
    'stock_in',
    'purchase',
    'damaged',
    'expired',
    'correction',
    'supplier_return',
  ];
  static const _labels = {
    '': 'All',
    'sale': 'Sold',
    'stock_in': 'Stock in',
    'purchase': 'Purchases',
    'damaged': 'Damaged',
    'expired': 'Expired',
    'correction': 'Corrections',
    'supplier_return': 'Returns',
  };

  List<StockAdjustment> _all = const [];
  String _filter = '';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items =
          await _service.movements(productId: widget.product?.id ?? '');
      if (!mounted) return;
      setState(() {
        _all = items;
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

  double _sum(String reason) => _all
      .where((m) => m.reason == reason)
      .fold<double>(0, (s, m) => s + m.quantityChange.abs());

  Widget _hero() {
    final p = widget.product;
    final unit = p == null ? '' : ' ${p.unit}';
    String q(double v) => '${formatQty(v)}$unit';
    return HeroCard(
      label: p == null ? 'Stock movements' : 'Stock now',
      value: p == null
          ? '${_all.length} entries'
          : '${formatQty(p.stockQuantity)} ${p.unit}',
      stats: [
        HeroStat(
            'Sold',
            p == null
                ? '${_all.where((m) => m.reason == 'sale').length}'
                : q(_sum('sale')),
            Icons.shopping_bag_rounded),
        HeroStat(
            'Damaged',
            p == null
                ? '${_all.where((m) => m.reason == 'damaged').length}'
                : q(_sum('damaged')),
            Icons.heart_broken_rounded),
        HeroStat(
            'Expired',
            p == null
                ? '${_all.where((m) => m.reason == 'expired').length}'
                : q(_sum('expired')),
            Icons.event_busy_rounded),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final shown = _filter.isEmpty
        ? _all
        : _all.where((m) => m.reason == _filter).toList();
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = Center(child: EmptyState(_error!, icon: Icons.error_outline));
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            _hero(),
            FilterChips<String>(
              values: _filters,
              labels: _labels,
              selected: _filter,
              onSelected: (v) => setState(() => _filter = v),
            ),
            if (shown.isEmpty)
              const EmptyState('No stock changes yet.',
                  icon: Icons.inventory_2_outlined)
            else
              ...groupedByDay<StockAdjustment>(shown, (m) => m.time,
                  (m) => MovementCard(m: m, showProduct: p == null)),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
          title: Text(p == null ? 'Inventory History' : '${p.name} - History')),
      body: SafeArea(child: body),
    );
  }
}
