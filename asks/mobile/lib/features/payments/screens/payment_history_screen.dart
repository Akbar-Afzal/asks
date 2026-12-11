import 'package:flutter/material.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/payments/models/payments_overview.dart';
import 'package:asks/features/payments/services/payment_service.dart';

/// Payment History (opens from Payments): every payment of a sale or of an
/// Udhaar payment, by period, method, type and customer name, grouped by
/// day. Reversed entries are shown crossed out and are not counted.
class PaymentHistoryScreen extends StatefulWidget {
  const PaymentHistoryScreen({super.key});

  @override
  State<PaymentHistoryScreen> createState() => _PaymentHistoryScreenState();
}

enum HistoryRange { today, yesterday, week, month, all }

const _rangeLabels = {
  HistoryRange.today: 'Today',
  HistoryRange.yesterday: 'Yesterday',
  HistoryRange.week: '7 days',
  HistoryRange.month: 'This month',
  HistoryRange.all: 'All',
};

/// null = every method.
const _methods = <String?>[
  null,
  'cash',
  'easypaisa',
  'jazzcash',
  'bank',
  'udhaar'
];

class _PaymentHistoryScreenState extends State<PaymentHistoryScreen> {
  final _service = PaymentService();
  final _search = TextEditingController();

  HistoryRange _range = HistoryRange.week;
  String? _method;

  /// null = both, 'sale', 'payment'.
  String? _type;
  PaymentHistory? _history;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  (DateTime?, DateTime?) _dates() {
    final n = DateTime.now();
    final d = DateTime(n.year, n.month, n.day);
    return switch (_range) {
      HistoryRange.today => (d, d),
      HistoryRange.yesterday => (
          DateTime(d.year, d.month, d.day - 1),
          DateTime(d.year, d.month, d.day - 1)
        ),
      HistoryRange.week => (DateTime(d.year, d.month, d.day - 6), d),
      HistoryRange.month => (DateTime(d.year, d.month, 1), d),
      HistoryRange.all => (null, null),
    };
  }

  Future<void> _load() async {
    final (from, to) = _dates();
    try {
      final h = await _service.history(
          from: from,
          to: to,
          method: _method,
          type: _type,
          search: _search.text);
      if (!mounted) return;
      setState(() {
        _history = h;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load the history: $e');
    }
  }

  void _set(VoidCallback change) {
    setState(change);
    _load();
  }

  Widget _methodChip(String? m) {
    final color = m == null ? AppColors.seed : AppColors.method[m]!;
    final selected = _method == m;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ChoiceChip(
        avatar: Icon(m == null ? Icons.all_inclusive_rounded : methodIcons[m],
            size: 18, color: selected ? Colors.white : color),
        label: Text(m == null ? 'All methods' : paymentMethodLabel(m)),
        selected: selected,
        selectedColor: color,
        labelStyle: TextStyle(color: selected ? Colors.white : AppColors.ink),
        showCheckmark: false,
        onSelected: (_) => _set(() => _method = m),
      ),
    );
  }

  Widget _summary(PaymentHistory h) {
    return HeroCard(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      label: 'Received (${_rangeLabels[_range]})',
      value: formatRupees(h.receivedPaisa),
      trailing:
          const Icon(Icons.history_rounded, color: Colors.white70, size: 36),
      stats: [
        HeroStat('Entries', '${h.entries.length}', Icons.receipt_rounded),
        HeroStat('Udhaar given', formatRupees(h.udhaarPaisa),
            Icons.menu_book_rounded),
        HeroStat('Udhaar back', formatRupees(h.recoveredPaisa),
            Icons.call_received_rounded),
      ],
    );
  }

  Widget _methodSplit(PaymentHistory h) {
    final shown = [
      for (final m in receiveMethods)
        if (h.byMethod(m) > 0) m,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final m in shown)
          Pill('${paymentMethodLabel(m)} ${formatRupees(h.byMethod(m))}',
              color: AppColors.method[m]!, icon: methodIcons[m]),
      ]),
    );
  }

  Widget _card(PaymentEntry e) {
    final color = e.isReversed
        ? Colors.grey
        : (AppColors.method[e.method] ?? AppColors.seed);
    final isSale = e.type == 'sale';
    final strike = e.isReversed
        ? const TextStyle(decoration: TextDecoration.lineThrough)
        : const TextStyle();
    return StripeCard(
      color: color,
      child: Row(children: [
        IconCircle(
            icon: isSale
                ? Icons.shopping_bag_rounded
                : Icons.call_received_rounded,
            color: color,
            size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  '${e.typeLabel}'
                  '${e.customerName == null ? '' : ': ${e.customerName}'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Pill(paymentMethodLabel(e.method), color: color),
                    if (e.isReversed) const Pill('Reversed', color: Colors.red),
                    Text(clockText(e.time.toLocal()),
                        style: TextStyle(fontSize: 13, color: AppColors.muted)),
                  ]),
            ],
          ),
        ),
        Text(formatRupees(e.amountPaisa),
            style: strike.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: e.isReversed ? AppColors.muted : AppColors.ink)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = _history;
    return Scaffold(
      appBar: AppBar(title: const Text('Payment History')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => _load(),
                  decoration: InputDecoration(
                    hintText: 'Search customer',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => _set(_search.clear),
                          ),
                  ),
                ),
              ),
              FilterChips<HistoryRange>(
                values: HistoryRange.values,
                labels: _rangeLabels,
                selected: _range,
                onSelected: (r) => _set(() => _range = r),
              ),
              SizedBox(
                height: 50,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  children: [for (final m in _methods) _methodChip(m)],
                ),
              ),
              FilterChips<String?>(
                values: const [null, 'sale', 'payment'],
                labels: const {
                  null: 'All types',
                  'sale': 'Sales',
                  'payment': 'Udhaar paid',
                },
                selected: _type,
                onSelected: (t) => _set(() => _type = t),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(_error!,
                      style: const TextStyle(color: Colors.red, fontSize: 16)),
                )
              else if (h == null)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                _summary(h),
                _methodSplit(h),
                if (h.entries.isEmpty)
                  const EmptyState('No payments found.',
                      icon: Icons.history_rounded)
                else
                  ...groupedByDay(h.entries, (e) => e.time.toLocal(), _card),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
