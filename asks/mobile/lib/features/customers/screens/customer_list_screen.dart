import 'package:flutter/material.dart';

import 'package:asks/core/session/session.dart';
import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/record_actions.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/auth/models/permissions.dart';
import 'package:asks/features/customers/models/customer_model.dart';
import 'package:asks/features/customers/screens/add_customer_screen.dart';
import 'package:asks/features/customers/screens/credit_limit_editor.dart';
import 'package:asks/features/customers/screens/customer_detail_screen.dart';
import 'package:asks/features/customers/screens/risk_badge.dart';
import 'package:asks/features/customers/services/customer_service.dart';

/// Paper Screen 5: Customers / Khata list. Summary card, search, filters
/// (owes / near limit / limit reached / no limit), sort, and per customer
/// a "⋮" menu: Edit, Change limit, Remove. Archived customers (removed,
/// history kept) open from the top bar.
class CustomerListScreen extends StatefulWidget {
  const CustomerListScreen({super.key});

  @override
  State<CustomerListScreen> createState() => _CustomerListScreenState();
}

enum _Filter { all, owes, near, reached, noLimit }

enum _Sort { name, udhaar, risk }

const _filterLabels = {
  _Filter.all: 'All',
  _Filter.owes: 'Owes Udhaar',
  _Filter.near: 'Near limit',
  _Filter.reached: 'Limit reached',
  _Filter.noLimit: 'No limit',
};

class _CustomerListScreenState extends State<CustomerListScreen> {
  final _service = CustomerService();
  final _searchController = TextEditingController();

  List<Customer> _customers = const [];
  _Filter _filter = _Filter.all;
  _Sort _sort = _Sort.name;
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
      final customers =
          await _service.listCustomers(search: _searchController.text);
      if (!mounted) return;
      setState(() {
        _customers = customers;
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

  Future<void> _openDetail(Customer customer) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CustomerDetailScreen(customerId: customer.id),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openEdit(Customer customer) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
          builder: (_) => AddCustomerScreen(existing: customer)),
    );
    if (saved == true && mounted) _load();
  }

  Future<void> _openAdd() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const AddCustomerScreen()),
    );
    if (added == true && mounted) _load();
  }

  Future<void> _changeLimit(Customer c) async {
    final limit = await showCreditLimitSheet(context, c);
    if (limit == null) return;
    try {
      await _service.updateCreditLimit(
          customerId: c.id, creditLimitPaisa: limit);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _remove(Customer c) async {
    final removed = await removeWithConfirm(context,
        name: c.name,
        kind: 'customer',
        remove: () => _service.deleteCustomer(c.id));
    if (removed) await _load();
  }

  Future<void> _openArchived() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ArchivedListScreen<Customer>(
          title: 'Archived customers',
          icon: Icons.people_outline_rounded,
          load: () => _service.listCustomers(archived: true),
          name: (c) => c.name,
          subtitle: (c) => c.phone ?? 'No phone',
          restore: (c) => _service.restoreCustomer(c.id),
        ),
      ),
    );
    if (changed == true && mounted) _load();
  }

  List<Customer> get _shown {
    final list = _customers.where((c) => switch (_filter) {
          _Filter.all => true,
          _Filter.owes => c.balancePaisa > 0,
          _Filter.near => c.risk == RiskLevel.medium,
          _Filter.reached => c.risk == RiskLevel.high,
          _Filter.noLimit => c.risk == RiskLevel.noLimit,
        });
    final sorted = list.toList();
    switch (_sort) {
      case _Sort.name:
        break; // the service already sorts by name
      case _Sort.udhaar:
        sorted.sort((a, b) => b.balancePaisa.compareTo(a.balancePaisa));
      case _Sort.risk:
        sorted.sort(
            (a, b) => (b.usedPercent ?? -1).compareTo(a.usedPercent ?? -1));
    }
    return sorted;
  }

  Widget _summary() {
    final owing = _customers.where((c) => c.balancePaisa > 0).toList();
    final total = owing.fold<int>(0, (s, c) => s + c.balancePaisa);
    final atLimit = _customers.where((c) => c.risk == RiskLevel.high).length;
    return HeroCard(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      label: 'Total Udhaar',
      value: formatRupees(total),
      trailing:
          const Icon(Icons.menu_book_rounded, color: Colors.white70, size: 36),
      stats: [
        HeroStat('Customers', '${_customers.length}', Icons.people_rounded),
        HeroStat('Owe money', '${owing.length}', Icons.schedule_rounded),
        HeroStat('At limit', '$atLimit', Icons.block_rounded),
      ],
    );
  }

  Widget _card(Customer c) {
    final owes = c.balancePaisa > 0;
    final color = riskColor(c.risk);
    final percent = c.usedPercent;
    final canLimit = Session.can(Permission.creditOverride);
    return StripeCard(
      color: owes ? color : AppColors.seed,
      onTap: () => _openDetail(c),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 2),
          ),
          child: CircleAvatar(
            radius: 19,
            backgroundColor: owes
                ? AppColors.udhaar.withValues(alpha: 0.16)
                : AppColors.surfaceTint,
            child: Text(
              c.name.trim().isEmpty ? '?' : c.name.trim()[0].toUpperCase(),
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: owes ? AppColors.udhaar : AppColors.seed,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text(c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 6),
                Text(formatRupees(c.balancePaisa),
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: owes ? AppColors.udhaar : AppColors.cash)),
              ]),
              const SizedBox(height: 2),
              Row(children: [
                if (c.phone != null) ...[
                  Icon(Icons.phone_rounded, size: 14, color: AppColors.muted),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(c.phone ?? 'No phone',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ),
                RiskBadge(risk: c.risk),
              ]),
              const SizedBox(height: 6),
              if (percent == null)
                Text('No limit set',
                    style: TextStyle(fontSize: 12.5, color: AppColors.muted))
              else ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (percent / 100).clamp(0.0, 1.0),
                    minHeight: 6,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.12),
                  ),
                ),
                const SizedBox(height: 3),
                Text('$percent% of ${formatRupees(c.creditLimitPaisa)} limit',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
              ],
            ],
          ),
        ),
        RecordMenu(
          extra: {
            if (canLimit)
              RecordAction.limit: ('Change limit', Icons.credit_score_rounded),
          },
          onSelected: (a) => switch (a) {
            RecordAction.edit => _openEdit(c),
            RecordAction.limit => _changeLimit(c),
            RecordAction.remove => _remove(c),
            RecordAction.stock => null,
          },
        ),
      ]),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(child: EmptyState(_error!, icon: Icons.error_outline));
    }
    final shown = _shown;
    final searching = _searchController.text.trim().isNotEmpty;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          _summary(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Search customer',
              ),
              onChanged: (_) => _load(),
            ),
          ),
          FilterChips<_Filter>(
            values: _Filter.values,
            labels: _filterLabels,
            selected: _filter,
            onSelected: (f) => setState(() => _filter = f),
          ),
          if (shown.isEmpty)
            EmptyState(
                searching || _filter != _Filter.all
                    ? 'No customer found.'
                    : 'No customers yet.',
                icon: Icons.people_outline_rounded)
          else
            ...shown.map(_card),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Khata'),
        actions: [
          PopupMenuButton<_Sort>(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort_rounded),
            initialValue: _sort,
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => const [
              PopupMenuItem(value: _Sort.name, child: Text('Name A-Z')),
              PopupMenuItem(
                  value: _Sort.udhaar, child: Text('Most Udhaar first')),
              PopupMenuItem(
                  value: _Sort.risk, child: Text('Closest to limit first')),
            ],
          ),
          IconButton(
            tooltip: 'Archived customers',
            icon: const Icon(Icons.archive_outlined),
            onPressed: _openArchived,
          ),
        ],
      ),
      body: _buildBody(),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(60),
            ),
            onPressed: _openAdd,
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const FittedBox(child: Text('+ Add Customer')),
          ),
        ),
      ),
    );
  }
}
