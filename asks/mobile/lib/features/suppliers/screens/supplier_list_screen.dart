import 'package:flutter/material.dart';

import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/record_actions.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/suppliers/models/purchase_model.dart';
import 'package:asks/features/suppliers/models/supplier_model.dart';
import 'package:asks/features/suppliers/models/supplier_payment.dart';
import 'package:asks/features/suppliers/screens/add_supplier_screen.dart';
import 'package:asks/features/suppliers/screens/new_purchase_screen.dart';
import 'package:asks/features/suppliers/screens/supplier_detail_screen.dart';
import 'package:asks/features/suppliers/screens/supplier_history_screen.dart';
import 'package:asks/features/suppliers/screens/supplier_tiles.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';

/// Paper Screen 8: Suppliers.
/// Tabs: Purchases | Payments | Payables. The Payables tab is the supplier
/// list (Payable / Receivable per supplier) and opens first. History (all
/// suppliers) is in the top bar.
class SupplierListScreen extends StatefulWidget {
  const SupplierListScreen({super.key});

  @override
  State<SupplierListScreen> createState() => _SupplierListScreenState();
}

enum _Filter { all, payable, receivable }

class _SupplierListScreenState extends State<SupplierListScreen> {
  final _service = SupplierService();
  final _searchController = TextEditingController();

  List<Supplier> _suppliers = const [];
  List<Purchase> _purchases = const [];
  List<SupplierPayment> _payments = const [];
  SupplierTotals _totals =
      const SupplierTotals(payablePaisa: 0, receivablePaisa: 0);
  _Filter _filter = _Filter.all;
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
    try {
      final suppliers =
          await _service.listSuppliers(search: _searchController.text);
      final totals = await _service.totals();
      final purchases = await _service.purchases();
      final payments = await _service.payments();
      if (!mounted) return;
      setState(() {
        _suppliers = suppliers;
        _totals = totals;
        _purchases = purchases;
        _payments = payments;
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

  Future<void> _openSupplier(Supplier supplier) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SupplierDetailScreen(supplierId: supplier.id),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _editSupplier(Supplier s) async {
    final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => AddSupplierScreen(existing: s)));
    if (saved == true && mounted) _load();
  }

  Future<void> _remove(Supplier s) async {
    final removed = await removeWithConfirm(context,
        name: s.name,
        kind: 'supplier',
        remove: () => _service.deleteSupplier(s.id));
    if (removed && mounted) _load();
  }

  Future<void> _openArchived() async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => ArchivedListScreen<Supplier>(
        title: 'Archived suppliers',
        icon: Icons.storefront_outlined,
        load: () => _service.listSuppliers(archived: true),
        name: (s) => s.name,
        subtitle: (s) => s.phone ?? 'No phone',
        restore: (s) => _service.restoreSupplier(s.id),
      ),
    ));
    if (changed == true && mounted) _load();
  }

  Future<void> _addSupplier() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const AddSupplierScreen()),
    );
    if (added == true && mounted) _load();
  }

  Future<void> _newPurchase() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const NewPurchaseScreen()),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Purchase saved')));
      _load();
    }
  }

  Widget _bigButton(String label, IconData icon, VoidCallback onPressed) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(60)),
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
      ),
    );
  }

  Widget _purchasesTab() {
    final month = DateTime.now();
    final thisMonth = _purchases
        .where((p) => p.time.year == month.year && p.time.month == month.month)
        .fold<int>(0, (s, p) => s + p.totalPaisa);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 12),
            children: [
              HeroCard(
                label: 'Bought this month',
                value: formatRupees(thisMonth),
                stats: [
                  HeroStat('Purchases', '${_purchases.length}',
                      Icons.local_shipping_rounded),
                  HeroStat('Due now', formatRupees(_totals.payablePaisa),
                      Icons.schedule_rounded),
                ],
              ),
              if (_purchases.isEmpty)
                const EmptyState('No purchases yet.',
                    icon: Icons.local_shipping_outlined)
              else
                ...groupedByDay<Purchase>(_purchases, (p) => p.time,
                    (p) => PurchaseTile(purchase: p)),
            ],
          ),
        ),
        _bigButton(
            '+ New Purchase', Icons.add_shopping_cart_rounded, _newPurchase),
      ],
    );
  }

  Widget _paymentsTab() {
    if (_payments.isEmpty) {
      return const EmptyState('No payments yet.',
          icon: Icons.payments_outlined);
    }
    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      children: groupedByDay<SupplierPayment>(
          _payments, (p) => p.time, (p) => PaymentTile(payment: p)),
    );
  }

  List<Supplier> get _shownSuppliers {
    switch (_filter) {
      case _Filter.payable:
        return _suppliers.where((s) => s.isPayable).toList();
      case _Filter.receivable:
        return _suppliers.where((s) => s.isReceivable).toList();
      case _Filter.all:
        return _suppliers;
    }
  }

  Widget _payablesTab() {
    final shown = _shownSuppliers;
    final searching = _searchController.text.trim().isNotEmpty;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 12),
            children: [
              HeroCard(
                label: 'Total Payable',
                value: formatRupees(_totals.payablePaisa),
                stats: [
                  HeroStat(
                      'Total Receivable',
                      formatRupees(_totals.receivablePaisa),
                      Icons.south_west_rounded),
                  HeroStat('Suppliers', '${_suppliers.length}',
                      Icons.groups_rounded),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    hintText: 'Search supplier',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                  onChanged: (_) => _load(),
                ),
              ),
              FilterChips<_Filter>(
                values: _Filter.values,
                labels: const {
                  _Filter.all: 'All',
                  _Filter.payable: 'Payable',
                  _Filter.receivable: 'Receivable',
                },
                selected: _filter,
                onSelected: (f) => setState(() => _filter = f),
              ),
              if (shown.isEmpty)
                EmptyState(
                    searching || _filter != _Filter.all
                        ? 'No supplier found.'
                        : 'No suppliers yet.',
                    icon: Icons.storefront_outlined)
              else
                for (final s in shown)
                  SupplierCard(
                    supplier: s,
                    onTap: () => _openSupplier(s),
                    trailing: RecordMenu(
                      onSelected: (a) => a == RecordAction.remove
                          ? _remove(s)
                          : _editSupplier(s),
                    ),
                  ),
            ],
          ),
        ),
        _bigButton(
            '+ Add Supplier', Icons.person_add_alt_1_rounded, _addSupplier),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = Center(child: EmptyState(_error!, icon: Icons.error_outline));
    } else {
      body = TabBarView(
        children: [_purchasesTab(), _paymentsTab(), _payablesTab()],
      );
    }

    return DefaultTabController(
      length: 3,
      initialIndex: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Suppliers'),
          actions: [
            IconButton(
              tooltip: 'Archived suppliers',
              icon: const Icon(Icons.archive_outlined),
              onPressed: _openArchived,
            ),
            IconButton(
              tooltip: 'Supplier history',
              icon: const Icon(Icons.history_rounded),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                    builder: (_) => const SupplierHistoryScreen()),
              ),
            ),
          ],
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            indicatorWeight: 3,
            tabs: [
              Tab(text: 'Purchases'),
              Tab(text: 'Payments'),
              Tab(text: 'Payables'),
            ],
          ),
        ),
        body: SafeArea(child: body),
      ),
    );
  }
}
