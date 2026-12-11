import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:asks/core/notifications/notification_service.dart';
import 'package:asks/core/session/session.dart';
import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/record_actions.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/auth/models/permissions.dart';
import 'package:asks/features/customers/models/customer_model.dart';
import 'package:asks/features/customers/models/customer_transaction.dart';
import 'package:asks/features/customers/screens/add_customer_screen.dart';
import 'package:asks/features/customers/screens/credit_limit_editor.dart';
import 'package:asks/features/customers/screens/customer_history_screen.dart';
import 'package:asks/features/customers/screens/risk_badge.dart';
import 'package:asks/features/customers/services/reminder_service.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/payments/screens/record_payment_screen.dart';
import 'package:asks/features/transactions/screens/new_sale_screen.dart';

/// Paper Screen 6: Customer Detail.
/// Record Payment opens the Step 6 payment screen. The transaction list is
/// behind the History button (CustomerHistoryScreen, where the Owner can
/// reverse a sale / payment). Send Reminder opens SMS / WhatsApp; auto
/// reminders are sent by ReminderService.
/// Step 12: buttons follow the logged-in person's permissions.
class CustomerDetailScreen extends StatefulWidget {
  const CustomerDetailScreen({super.key, required this.customerId});

  final String customerId;

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  final _service = CustomerService();
  final _reminders = ReminderService();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// After a sale / payment: back to the top, where the new balance is.
  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Customer? _customer;
  List<CustomerTransaction> _transactions = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final customer = await _service.getCustomer(widget.customerId);
      final transactions = await _service.transactionsFor(widget.customerId);
      if (!mounted) return;
      setState(() {
        _customer = customer;
        _transactions = transactions;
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

  Future<void> _editLimit(Customer customer) async {
    final limit = await showCreditLimitSheet(context, customer);
    if (limit == null) return;
    try {
      await _service.updateCreditLimit(
        customerId: customer.id,
        creditLimitPaisa: limit,
      );
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(limit > 0
              ? 'Limit set to ${formatRupees(limit)}'
              : 'Limit removed')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _edit(Customer customer) async {
    final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
            builder: (_) => AddCustomerScreen(existing: customer)));
    if (saved == true && mounted) await _load();
  }

  Future<void> _remove(Customer customer) async {
    final removed = await removeWithConfirm(context,
        name: customer.name,
        kind: 'customer',
        remove: () => _service.deleteCustomer(customer.id));
    if (removed && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _call(String phone) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri(scheme: 'tel', path: phone));
    } catch (_) {}
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the dialer.')));
    }
  }

  /// New Sale for this customer (not in the paper's Screen 6 wireframe;
  /// added on the user's request). Comes back here after saving.
  Future<void> _newSale(Customer customer) async {
    try {
      final ctx = await _service.saleContext();
      if (!mounted) return;
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => NewSaleScreen(
            shopId: ctx.shopId,
            userId: ctx.userId,
            customerName: customer.name,
          ),
        ),
      );
      if (!mounted || saved != true) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Sale saved')));
      await _load();
      _toTop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _recordPayment(Customer customer) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => RecordPaymentScreen(customerId: customer.id),
      ),
    );
    if (!mounted || saved != true) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Payment saved')));
    await _load();
    _toTop();
  }

  Future<void> _openHistory(Customer customer) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CustomerHistoryScreen(customer: customer),
      ),
    );
    if (changed == true) await _load();
  }

  bool get _hasPhone => (_customer?.phone?.trim() ?? '').isNotEmpty;

  Future<void> _sendReminder(Customer customer) async {
    final text =
        TextEditingController(text: await _reminders.messageFor(customer));
    if (!mounted) return;
    final channel = await showModalBottomSheet<ReminderChannel>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Reminder to ${customer.name}',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            Text(customer.phone!, style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 12),
            TextField(
              controller: text,
              maxLines: 5,
              minLines: 3,
              decoration: const InputDecoration(labelText: 'Message'),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(54)),
                  onPressed: () => Navigator.of(ctx).pop(ReminderChannel.sms),
                  icon: const Icon(Icons.sms_rounded),
                  label: const Text('SMS'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      minimumSize: const Size.fromHeight(54)),
                  onPressed: () =>
                      Navigator.of(ctx).pop(ReminderChannel.whatsapp),
                  icon: const Icon(Icons.chat_rounded),
                  label: const Text('WhatsApp'),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
    final message = text.text.trim();
    text.dispose();
    if (channel == null || message.isEmpty || !mounted) return;
    bool ok;
    try {
      ok = await _reminders.openApp(
          customer: customer, channel: channel, text: message);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? 'Reminder opened. Press send there.'
            : channel == ReminderChannel.whatsapp
                ? 'Could not open WhatsApp.'
                : 'Could not open the SMS app.')));
    if (ok) await _load();
  }

  Future<void> _setAutoReminder(Customer customer, int days) async {
    if (days > 0) {
      // Notifications tell the shopkeeper when a reminder went out.
      await NotificationService.requestPermission();
      if (!await _reminders.requestSmsPermission()) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            duration: Duration(seconds: 6),
            content: Text('Allow SMS permission to send auto reminders.')));
      }
    }
    await _reminders.setAutoReminder(customer.id, days);
    await _load();
    if (days > 0) {
      final sent = (await _reminders.runAutoReminders()).sent.length;
      if (sent > 0 && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Reminder SMS sent')));
        await _load();
      }
    }
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    return d.inDays == 1 ? 'yesterday' : '${d.inDays} days ago';
  }

  Widget _reminderCard(Customer customer) {
    final canSend = _hasPhone && customer.balancePaisa > 0;
    final last = customer.lastReminderAt;
    return SectionCard(
      title: 'Payment reminder',
      icon: Icons.notifications_active_rounded,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      children: [
        Text(
          !_hasPhone
              ? 'Add a phone number to send reminders.'
              : customer.balancePaisa <= 0
                  ? 'Nothing is due, no reminder needed.'
                  : last == null
                      ? 'No reminder sent yet.'
                      : 'Last reminder: ${_ago(last)}',
          style: TextStyle(fontSize: 14.5, color: AppColors.muted),
        ),
        const SizedBox(height: 12),
        FilledButton.tonalIcon(
          key: const Key('sendReminder'),
          onPressed: canSend ? () => _sendReminder(customer) : null,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.send_rounded),
          label: const Text('Send Reminder', style: TextStyle(fontSize: 17)),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Icon(Icons.autorenew_rounded, color: AppColors.muted),
          const SizedBox(width: 8),
          const Expanded(
            child:
                Text('Auto reminder (SMS)', style: TextStyle(fontSize: 15.5)),
          ),
          DropdownButton<int>(
            key: const Key('autoReminder'),
            value:
                ReminderService.autoChoices.contains(customer.autoReminderDays)
                    ? customer.autoReminderDays
                    : 0,
            underline: const SizedBox.shrink(),
            onChanged: _hasPhone
                ? (v) {
                    if (v != null && v != customer.autoReminderDays) {
                      _setAutoReminder(customer, v);
                    }
                  }
                : null,
            items: [
              for (final d in ReminderService.autoChoices)
                DropdownMenuItem(
                    value: d, child: Text(ReminderService.autoLabel(d))),
            ],
          ),
        ]),
      ],
    );
  }

  /// Name, phone (tap to call), and the Udhaar balance.
  Widget _profile(Customer c) {
    final owes = c.balancePaisa > 0;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
              color: AppColors.seed.withValues(alpha: 0.25),
              blurRadius: 16,
              offset: const Offset(0, 6)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: Colors.white,
              child: Text(
                c.name.trim().isEmpty ? '?' : c.name.trim()[0].toUpperCase(),
                style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: AppColors.seed),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(c.name.toUpperCase(),
                        style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: Colors.white)),
                  ),
                  if (c.phone != null)
                    InkWell(
                      onTap: () => _call(c.phone!),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.call_rounded,
                              size: 16, color: Colors.white70),
                          const SizedBox(width: 4),
                          Text(c.phone!,
                              style: const TextStyle(
                                  fontSize: 15, color: Colors.white70)),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 16),
          Text(owes ? 'Udhaar balance' : 'Nothing owed',
              style: const TextStyle(fontSize: 14, color: Colors.white70)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(formatRupees(c.balancePaisa),
                style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: Colors.white)),
          ),
        ],
      ),
    );
  }

  /// The credit limit: gauge, limit / Udhaar left, risk, the warning line,
  /// and the change button for those allowed.
  Widget _limitCard(Customer c) {
    final canChange = Session.can(Permission.creditOverride);
    final hasLimit = c.creditLimitPaisa > 0;
    final color = riskColor(c.risk);
    final left = c.creditLimitPaisa - c.balancePaisa;
    Widget stat(String label, String value, {Color? valueColor}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(fontSize: 14, color: AppColors.muted)),
            ),
            Text(value,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: valueColor ?? AppColors.ink)),
          ]),
        );
    return SectionCard(
      title: 'Credit limit',
      icon: Icons.credit_score_rounded,
      color: AppColors.udhaar,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      trailing: canChange
          ? IconButton(
              tooltip: 'Change limit',
              icon: const Icon(Icons.edit_rounded, color: AppColors.seed),
              onPressed: () => _editLimit(c),
            )
          : null,
      children: [
        Row(children: [
          LimitGauge(
              balancePaisa: c.balancePaisa, limitPaisa: c.creditLimitPaisa),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                stat('Limit',
                    hasLimit ? formatRupees(c.creditLimitPaisa) : 'Not set'),
                if (hasLimit)
                  stat(left >= 0 ? 'Udhaar left' : 'Over limit',
                      formatRupees(left.abs()),
                      valueColor:
                          left > 0 ? AppColors.cash : Colors.red.shade700),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Pill(riskLabel(c.risk),
                      color: color, icon: Icons.shield_rounded),
                ),
              ],
            ),
          ),
        ]),
        // Step 9 (paper Req. 8 "warn before additional credit"): any new
        // Udhaar once the balance has reached the limit is blocked.
        if (c.risk == RiskLevel.high)
          _warning(Icons.block_rounded, Colors.red.shade700,
              'Limit reached: new Udhaar is blocked.')
        else if (c.risk == RiskLevel.medium)
          _warning(Icons.warning_amber_rounded, Colors.orange.shade800,
              'Near the limit: ${formatRupees(left)} of Udhaar left.')
        else if (!hasLimit)
          _warning(Icons.lightbulb_outline_rounded, AppColors.muted,
              'Set a limit to be warned before giving too much Udhaar.'),
        if (canChange) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48)),
            onPressed: () => _editLimit(c),
            icon: const Icon(Icons.tune_rounded),
            label: FittedBox(
                child: Text(
                    hasLimit ? 'Change credit limit' : 'Set credit limit',
                    style: const TextStyle(fontSize: 16))),
          ),
        ],
      ],
    );
  }

  Widget _warning(IconData icon, Color color, String text) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 15, color: color)),
          ),
        ]),
      );

  Widget _buildContent(Customer customer) {
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _profile(customer),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: Session.can(Permission.sales)
                    ? () => _newSale(customer)
                    : null,
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(58)),
                icon: const Icon(Icons.add_shopping_cart_rounded),
                label: const FittedBox(child: Text('New Sale')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: customer.balancePaisa > 0 &&
                        Session.can(Permission.payments)
                    ? () => _recordPayment(customer)
                    : null,
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(58)),
                icon: const Icon(Icons.payments_rounded),
                label: const FittedBox(child: Text('Record Payment')),
              ),
            ),
          ]),
        ),
        _limitCard(customer),
        Card(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: ListTile(
            key: const Key('historyButton'),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            leading: const IconCircle(
                icon: Icons.history_rounded, color: AppColors.seed, size: 40),
            title: const Text('History',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            subtitle: Text(_transactions.isEmpty
                ? 'No transactions yet'
                : '${_transactions.length} transactions'
                    '${_todayCount > 0 ? ' · $_todayCount today' : ''}'),
            trailing: const Icon(Icons.chevron_right_rounded, size: 30),
            onTap: () => _openHistory(customer),
          ),
        ),
        _reminderCard(customer),
      ],
    );
  }

  int get _todayCount {
    final now = DateTime.now();
    return _transactions.where((t) => isSameLocalDay(t.time, now)).length;
  }

  @override
  Widget build(BuildContext context) {
    final customer = _customer;
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null || customer == null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error ?? 'Customer not found.',
            style: const TextStyle(fontSize: 18),
          ),
        ),
      );
    } else {
      body = _buildContent(customer);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer'),
        actions: [
          if (customer != null) ...[
            IconButton(
              tooltip: 'Edit customer',
              icon: const Icon(Icons.edit_rounded),
              onPressed: () => _edit(customer),
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (_) => _remove(customer),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'remove',
                  child: Row(children: [
                    Icon(Icons.delete_outline_rounded,
                        color: Colors.red.shade600),
                    const SizedBox(width: 12),
                    Text('Remove customer',
                        style: TextStyle(color: Colors.red.shade600)),
                  ]),
                ),
              ],
            ),
          ],
        ],
      ),
      body: body,
    );
  }
}
