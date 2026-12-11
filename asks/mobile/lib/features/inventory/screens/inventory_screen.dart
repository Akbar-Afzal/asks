import 'package:flutter/material.dart';

import 'package:asks/core/i18n/tr.dart';
import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/big_button.dart';
import 'package:asks/core/widgets/record_actions.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/inventory/models/product_model.dart';
import 'package:asks/features/inventory/models/stock_adjustment.dart';
import 'package:asks/features/inventory/screens/add_product_screen.dart';
import 'package:asks/features/inventory/screens/product_removal.dart';
import 'package:asks/features/inventory/screens/stock_action_screen.dart';
import 'package:asks/features/inventory/screens/stock_history_screen.dart';
import 'package:asks/features/inventory/screens/stock_widgets.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';

/// Paper Screen 7: Inventory.
/// Summary card (stock value, products, low, lost), search, tabs
/// Products | Stock | Low Stock | Damaged / Expired, "+ Add Product" at the
/// bottom, and History (every stock movement) in the top bar.
/// Damaged is yellow, expired is red, each with its reason.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final _service = InventoryService();
  final _searchController = TextEditingController();

  List<Product> _products = const [];
  List<Product> _low = const [];
  List<StockAdjustment> _damaged = const [];
  int _stockValue = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final q = _searchController.text;
    try {
      final products = await _service.listProducts(search: q);
      final low = await _service.lowStockProducts(search: q);
      final damaged = await _service.damagedList(search: q);
      final value = await _service.stockValuePaisa();
      if (!mounted) return;
      setState(() {
        _products = products;
        _low = low;
        _damaged = damaged;
        _stockValue = value;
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

  Future<void> _push(Widget screen) async {
    await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _load();
  }

  Future<void> _remove(Product p) async {
    if (await removeProduct(context, p)) await _load();
  }

  Future<void> _openArchived() async {
    await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => ArchivedListScreen<Product>(
        title: 'Archived products',
        load: () => _service.listProducts(archived: true),
        name: (p) => p.name,
        subtitle: (p) => '${formatRupees(p.pricePaisa)} / ${p.unit}',
        restore: (p) => _service.restoreProduct(p.id),
      ),
    ));
    if (mounted) await _load();
  }

  Widget _list<T>(List<T> items, String emptyText, IconData emptyIcon,
      Widget Function(T item) card,
      {Widget? header}) {
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      children: [
        if (header != null) header,
        if (items.isEmpty)
          EmptyState(emptyText, icon: emptyIcon)
        else
          ...items.map(card),
      ],
    );
  }

  Widget _productCard(Product p, {required bool stockView}) {
    final color = stockColor(p);
    final letter = p.name.isEmpty ? '?' : p.name[0].toUpperCase();
    return StripeCard(
      color: stockView ? color : AppColors.seed,
      onTap: () => _push(stockView
          ? StockActionScreen(product: p)
          : AddProductScreen(product: p)),
      child: Row(children: [
        CircleAvatar(
          radius: 22,
          backgroundColor: AppColors.seed.withValues(alpha: 0.12),
          child: Text(letter,
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.seed)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.name,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('${formatRupees(p.pricePaisa)} / ${p.unit}',
                  style: TextStyle(fontSize: 14, color: AppColors.muted)),
            ],
          ),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${formatQty(p.stockQuantity)} ${p.unit}',
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w700, color: color)),
          if (p.isLow)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Pill(p.isOut ? 'Out of stock' : 'Low',
                  color: color, icon: Icons.warning_amber_rounded),
            )
        ]),
        RecordMenu(
          extra: const {
            RecordAction.stock: ('Stock in / out', Icons.swap_vert_rounded),
          },
          onSelected: (a) => switch (a) {
            RecordAction.edit => _push(AddProductScreen(product: p)),
            RecordAction.stock => _push(StockActionScreen(product: p)),
            RecordAction.remove => _remove(p),
            RecordAction.limit => null,
          },
        ),
      ]),
    );
  }

  Widget _lossSummary() {
    int count(String reason) =>
        _damaged.where((a) => a.reason == reason).length;
    Widget box(String label, String reason, IconData icon) {
      final look = movementLook(reason);
      return Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: look.color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: look.color.withValues(alpha: 0.5)),
          ),
          child: Row(children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: look.color,
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label.tr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 16,
                          color: AppColors.ink,
                          fontWeight: FontWeight.w700)),
                  Text('${count(reason)} ${'entries'.tr}',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted)),
                ],
              ),
            ),
          ]),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Row(children: [
        box('Damaged', 'damaged', Icons.heart_broken_rounded),
        box('Expired', 'expired', Icons.event_busy_rounded),
      ]),
    );
  }

  /// Four clear tiles under the stock value: Low, Out, Damaged, Expired.
  /// Each has its own colour, a big number and its label on one line; a
  /// tap opens the tab that lists them.
  Widget _statGrid(int out) {
    int count(String reason) =>
        _damaged.where((a) => a.reason == reason).length;
    Widget tile(String label, int n, IconData icon, Color color, int tab) {
      return Expanded(
        child: Builder(
          builder: (ctx) => Material(
            color: AppColors.card,
            elevation: 1,
            shadowColor: Colors.black26,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side:
                  BorderSide(color: color.withValues(alpha: 0.45), width: 1.2),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => DefaultTabController.of(ctx).animateTo(tab),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
                child: Column(children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        shape: BoxShape.circle),
                    child: Icon(icon, color: color, size: 20),
                  ),
                  const SizedBox(height: 6),
                  Text('$n',
                      style: TextStyle(
                          fontSize: 22,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: n == 0 ? AppColors.muted : color)),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    const gap = SizedBox(width: 8);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(children: [
        tile('Low stock'.tr, _low.where((p) => !p.isOut).length,
            Icons.trending_down_rounded, AppColors.udhaar, 2),
        gap,
        tile('Out of stock'.tr, out, Icons.remove_shopping_cart_rounded,
            Colors.red.shade700, 1),
        gap,
        tile('Damaged'.tr, count('damaged'), Icons.heart_broken_rounded,
            const Color(0xFFE65100), 3),
        gap,
        tile('Expired'.tr, count('expired'), Icons.event_busy_rounded,
            const Color(0xFF8E24AA), 3),
      ]),
    );
  }

  Widget _buildTabs() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(child: EmptyState(_error!, icon: Icons.error_outline));
    }
    return TabBarView(
      children: [
        _list<Product>(
            _products,
            'No products yet.',
            Icons.inventory_2_outlined,
            (p) => _productCard(p, stockView: false)),
        _list<Product>(
            _products,
            'No products yet.',
            Icons.inventory_2_outlined,
            (p) => _productCard(p, stockView: true)),
        _list<Product>(_low, 'No low stock.', Icons.check_circle_outline,
            (p) => _productCard(p, stockView: true)),
        _list<StockAdjustment>(
          _damaged,
          'Nothing damaged or expired.',
          Icons.verified_outlined,
          (a) => MovementCard(m: a),
          header: _lossSummary(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final out = _products.where((p) => p.isOut).length;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Inventory'.tr),
          actions: [
            IconButton(
              tooltip: 'Archived products',
              icon: const Icon(Icons.archive_outlined),
              onPressed: _openArchived,
            ),
            IconButton(
              tooltip: 'Inventory history',
              icon: const Icon(Icons.history_rounded),
              onPressed: () => _push(const StockHistoryScreen()),
            ),
          ],
        ),
        body: SafeArea(
          child: NestedScrollView(
            headerSliverBuilder: (_, __) => [
              SliverToBoxAdapter(
                child: Column(children: [
                  HeroCard(
                    label: 'Stock value'.tr,
                    value: formatRupees(_stockValue),
                    trailing: Column(children: [
                      Text('${_products.length}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w800)),
                      Text('Products'.tr,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 13)),
                    ]),
                  ),
                  _statGrid(out),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded),
                        hintText: 'Search product'.tr,
                      ),
                      onChanged: (_) => _load(),
                    ),
                  ),
                ]),
              ),
              SliverToBoxAdapter(
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: AppColors.seed,
                  indicatorColor: AppColors.seed,
                  unselectedLabelColor: AppColors.muted,
                  tabs: [
                    Tab(text: 'Products'.tr),
                    Tab(text: 'Stock'.tr),
                    Tab(text: 'Low Stock'.tr),
                    Tab(text: 'Damaged / Expired'.tr),
                  ],
                ),
              ),
            ],
            body: _buildTabs(),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: BigButton(
              label: '+ ${'Add Product'.tr}',
              onPressed: () => _push(const AddProductScreen()),
            ),
          ),
        ),
      ),
    );
  }
}
