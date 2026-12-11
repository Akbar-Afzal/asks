// ASKS — Customer transaction history (opened from the Customer screen's
// History button). Summary card on top, filter chips, then one card per
// transaction grouped by day. The Owner can reverse a sale / payment.

import 'package:flutter/material.dart';

import 'package:asks/core/session/session.dart';
import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/features/customers/models/customer_model.dart';
import 'package:asks/features/customers/models/customer_transaction.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/transactions/screens/reversal_dialog.dart';

enum _Filter { all, sales, udhaar, payments, returns }

class CustomerHistoryScreen extends StatefulWidget {
  const CustomerHistoryScreen({super.key, required this.customer});

  final Customer customer;

  @override
  State<CustomerHistoryScreen> createState() => _CustomerHistoryScreenState();
}

class _CustomerHistoryScreenState extends State<CustomerHistoryScreen> {
  final _service = CustomerService();
  List<CustomerTransaction> _all = const [];
  bool _loading = true;
  bool _changed = false;
  String? _error;
  _Filter _filter = _Filter.all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _service.transactionsFor(widget.customer.id);
      if (!mounted) return;
      setState(() {
        _all = list;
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

  Future<void> _reverse(CustomerTransaction t) async {
    final done = await showReversalDialog(context,
        transactionId: t.id,
        label: '${t.typeLabel}  ${formatRupees(t.amountPaisa)}');
    if (!done || !mounted) return;
    _changed = true;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Reversed')));
    await _load();
  }

  bool _matches(CustomerTransaction t) => switch (_filter) {
        _Filter.all => true,
        _Filter.sales => t.type == 'sale' || t.type == 'credit',
        _Filter.udhaar => t.udhaarPaisa > 0,
        _Filter.payments => t.type == 'payment',
        _Filter.returns => t.type == 'return',
      };

  static String _two(int n) => n.toString().padLeft(2, '0');
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    if (isSameLocalDay(d, now)) return 'Today';
    if (isSameLocalDay(d, now.subtract(const Duration(days: 1)))) {
      return 'Yesterday';
    }
    return '${d.day} ${_months[d.month - 1]} ${d.year}';
  }

  String _time(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:${_two(t.minute)} ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  ({IconData icon, Color color}) _look(CustomerTransaction t) =>
      switch (t.type) {
        'payment' => (icon: Icons.payments_rounded, color: AppColors.cash),
        'return' => (
            icon: Icons.assignment_return_rounded,
            color: AppColors.bank
          ),
        'credit' => (icon: Icons.menu_book_rounded, color: AppColors.udhaar),
        _ => t.udhaarPaisa > 0
            ? (icon: Icons.shopping_bag_rounded, color: AppColors.udhaar)
            : (icon: Icons.shopping_bag_rounded, color: AppColors.seed),
      };

  Widget _summary() {
    final active = _all.where((t) => t.status == 'active');
    final udhaar = active.fold<int>(0, (s, t) => s + t.udhaarPaisa);
    final paid = active
        .where((t) => t.type == 'payment')
        .fold<int>(0, (s, t) => s + t.amountPaisa);
    Widget stat(String label, String value, IconData icon) => Expanded(
          child: Column(children: [
            Icon(icon, color: Colors.white70, size: 22),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold)),
            ),
            Text(label,
                style: const TextStyle(color: Colors.white70, fontSize: 13)),
          ]),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: AppColors.seed.withValues(alpha: 0.25),
              blurRadius: 14,
              offset: const Offset(0, 6)),
        ],
      ),
      child: Column(children: [
        const Text('Balance due',
            style: TextStyle(color: Colors.white70, fontSize: 15)),
        Text(formatRupees(widget.customer.balancePaisa),
            style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w900)),
        const SizedBox(height: 14),
        Row(children: [
          stat('Entries', '${_all.length}', Icons.receipt_long_rounded),
          stat('Udhaar given', formatRupees(udhaar), Icons.menu_book_rounded),
          stat('Paid back', formatRupees(paid), Icons.payments_rounded),
        ]),
      ]),
    );
  }

  Widget _filters() {
    const labels = {
      _Filter.all: 'All',
      _Filter.sales: 'Sales',
      _Filter.udhaar: 'Udhaar',
      _Filter.payments: 'Payments',
      _Filter.returns: 'Returns',
    };
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          for (final f in _Filter.values)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(labels[f]!, style: const TextStyle(fontSize: 15)),
                selected: _filter == f,
                onSelected: (_) => setState(() => _filter = f),
              ),
            ),
        ],
      ),
    );
  }

  Widget _chip(String text, Color color) => Container(
        margin: const EdgeInsets.only(right: 6, top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 13, fontWeight: FontWeight.w600)),
      );

  /// The products of a sale, one line each: name, qty x price, total.
  Widget _items(CustomerTransaction t, bool reversed) {
    final muted = reversed ? Colors.grey : AppColors.muted;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: AppColors.seed.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: [
        for (final i in t.items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Icon(Icons.shopping_basket_outlined, size: 16, color: muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: i.productName,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    TextSpan(
                        text: '   ${i.qtyText} x '
                            '${formatRupees(i.unitPricePaisa)}',
                        style: TextStyle(color: muted, fontSize: 13)),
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
    );
  }

  Widget _card(CustomerTransaction t) {
    final look = _look(t);
    final reversed = t.status != 'active';
    final isPayment = t.type == 'payment';
    final canReverse = Session.isOwner &&
        !reversed &&
        (t.type == 'sale' || t.type == 'payment');
    final amountColor = reversed
        ? Colors.grey
        : isPayment
            ? AppColors.cash
            : Theme.of(context).colorScheme.onSurface;

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      elevation: 1.5,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 5, color: reversed ? Colors.grey : look.color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                child: Column(children: [
                  Row(children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: (reversed ? Colors.grey : look.color)
                          .withValues(alpha: 0.14),
                      child: Icon(look.icon,
                          color: reversed ? Colors.grey : look.color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.typeLabel,
                              style: const TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.w700)),
                          Text(_time(t.time),
                              style: TextStyle(
                                  fontSize: 14, color: Colors.grey.shade600)),
                          Wrap(children: [
                            if (t.udhaarPaisa > 0)
                              _chip('Udhaar ${formatRupees(t.udhaarPaisa)}',
                                  AppColors.udhaar),
                            if (reversed)
                              _chip(t.status.toUpperCase(), Colors.red),
                          ]),
                        ],
                      ),
                    ),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${isPayment ? '+ ' : ''}${formatRupees(t.amountPaisa)}',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: amountColor,
                            decoration:
                                reversed ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        if (canReverse)
                          Tooltip(
                            message: 'Reverse',
                            child: TextButton.icon(
                              style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact),
                              onPressed: () => _reverse(t),
                              icon: const Icon(Icons.undo_rounded, size: 18),
                              label: const Text('Reverse'),
                            ),
                          ),
                      ],
                    ),
                  ]),
                  if (t.items.isNotEmpty) _items(t, reversed),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list() {
    final shown = _all.where(_matches).toList();
    if (shown.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(40),
        child: Column(children: [
          Icon(Icons.history_rounded, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          const Text('No transactions here yet.',
              style: TextStyle(fontSize: 17)),
        ]),
      );
    }
    final children = <Widget>[];
    String? day;
    for (final t in shown) {
      final label = _dayLabel(t.time);
      if (label != day) {
        day = label;
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Text(label,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey.shade700,
                  letterSpacing: 0.5)),
        ));
      }
      children.add(_card(t));
    }
    return Column(children: children);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(title: Text('${widget.customer.name} · History')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Text(_error!))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 24),
                      children: [_summary(), _filters(), _list()],
                    ),
                  ),
      ),
    );
  }
}
