import 'package:asks/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/expenses/screens/expense_list_screen.dart';
import 'package:asks/features/payments/models/payments_overview.dart';
import 'package:asks/features/payments/screens/cash_book_screen.dart';
import 'package:asks/features/payments/screens/payment_history_screen.dart';
import 'package:asks/features/payments/screens/record_payment_screen.dart';
import 'package:asks/features/payments/services/payment_service.dart';

/// Paper Screen 9: Payments Overview. Today's money kept separate by method
/// (Requirement 6), plus Record Payment. Cash Book and Expenses (Step 6,
/// Requirements 14 and 15) open from here so the Dashboard stays as in
/// paper Screen 2.
class PaymentsOverviewScreen extends StatefulWidget {
  const PaymentsOverviewScreen({super.key, this.userId});

  final String? userId;

  @override
  State<PaymentsOverviewScreen> createState() => _PaymentsOverviewScreenState();
}

class _PaymentsOverviewScreenState extends State<PaymentsOverviewScreen> {
  final _service = PaymentService();
  PaymentsOverview? _overview;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final overview = await _service.todayOverview();
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load payments: $e');
    }
  }

  Future<void> _recordPayment() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RecordPaymentScreen(userId: widget.userId),
      ),
    );
    if (!mounted) return;
    if (saved == true) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Payment saved')));
      await _load();
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => screen),
    );
    if (mounted) _load();
  }

  Widget _methodTile(String method, int paisa, int total) {
    final color = AppColors.method[method] ?? AppColors.seed;
    final share = total <= 0 ? 0.0 : paisa / total;
    return Card(
      margin: const EdgeInsets.all(4),
      elevation: 1,
      shadowColor: Colors.black12,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              IconCircle(
                  icon: methodIcons[method] ?? Icons.payments_rounded,
                  color: color,
                  size: 36),
              const Spacer(),
              Text('${(share * 100).round()}%',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700, color: color)),
            ]),
            const SizedBox(height: 8),
            Text(paymentMethodLabel(method),
                style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(formatRupees(paisa),
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: share,
                minHeight: 6,
                color: color,
                backgroundColor: color.withValues(alpha: 0.12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _entryCard(PaymentEntry e) {
    final color = AppColors.method[e.method] ?? AppColors.seed;
    final isSale = e.type == 'sale';
    return StripeCard(
      color: color,
      margin: const EdgeInsets.only(bottom: 8),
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
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Wrap(spacing: 6, children: [
                Pill(paymentMethodLabel(e.method), color: color),
                Text(clockText(e.time.toLocal()),
                    style: TextStyle(fontSize: 13, color: AppColors.muted)),
              ]),
            ],
          ),
        ),
        Text(formatRupees(e.amountPaisa),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  /// Icon on top, one-line label below: the label never wraps, even on a
  /// 360 px phone with three tiles in a row.
  Widget _actionCard(
          String label, IconData icon, Color color, VoidCallback onPressed) =>
      Expanded(
        child: SizedBox(
          height: 96,
          child: Material(
            color: color.withValues(alpha: 0.08),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: color.withValues(alpha: 0.35)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconCircle(icon: icon, color: color, size: 42),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label,
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final o = _overview;
    final total = o == null
        ? 0
        : receiveMethods.fold<int>(0, (s, m) => s + o.received(m));
    return Scaffold(
      appBar: AppBar(title: const Text('Payments')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!,
                      style: const TextStyle(color: Colors.red, fontSize: 16)),
                )
              else if (o == null)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                HeroCard(
                  margin: const EdgeInsets.only(top: 8, bottom: 4),
                  label: 'Received today',
                  value: formatRupees(total),
                  trailing: const Icon(Icons.account_balance_wallet_rounded,
                      color: Colors.white70, size: 36),
                  stats: [
                    HeroStat('Entries', '${o.entries.length}',
                        Icons.receipt_rounded),
                    HeroStat('New Udhaar', formatRupees(o.udhaarGiven),
                        Icons.menu_book_rounded),
                  ],
                ),
                for (var i = 0; i < receiveMethods.length; i += 2)
                  Row(children: [
                    for (final m in receiveMethods.skip(i).take(2))
                      Expanded(child: _methodTile(m, o.received(m), total)),
                  ]),
                SectionCard(
                  title: 'Udhaar today',
                  icon: Icons.menu_book_rounded,
                  color: AppColors.udhaar,
                  children: [
                    KeyValueRow('Udhaar', formatRupees(o.udhaarGiven),
                        bold: true, color: AppColors.udhaar),
                    KeyValueRow(
                        'Udhaar recovered', formatRupees(o.udhaarRecovered),
                        color: AppColors.cash),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(60)),
                onPressed: _recordPayment,
                icon: const Icon(Icons.add_card_rounded),
                label: const Text('Record Payment'),
              ),
              const SizedBox(height: 10),
              Row(children: [
                _actionCard('Cash Book', Icons.book_rounded, AppColors.cash,
                    () => _open(const CashBookScreen())),
                const SizedBox(width: 10),
                _actionCard(
                    'Expenses',
                    Icons.receipt_long_rounded,
                    Colors.red.shade600,
                    () => _open(ExpenseListScreen(userId: widget.userId))),
                const SizedBox(width: 10),
                _actionCard('History', Icons.history_rounded, AppColors.bank,
                    () => _open(const PaymentHistoryScreen())),
              ]),
              if (o != null) ...[
                const DayHeader("Today's payments"),
                if (o.entries.isEmpty)
                  const EmptyState('No payments today.',
                      icon: Icons.payments_rounded)
                else
                  ...o.entries.map(_entryCard),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
