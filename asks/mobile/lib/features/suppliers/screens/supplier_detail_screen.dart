import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:asks/core/i18n/tr.dart';
import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/record_actions.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/customers/services/reminder_service.dart'
    show ReminderService;
import 'package:asks/features/suppliers/models/purchase_model.dart';
import 'package:asks/features/suppliers/models/supplier_model.dart';
import 'package:asks/features/suppliers/models/supplier_payment.dart';
import 'package:asks/features/suppliers/screens/add_supplier_screen.dart';
import 'package:asks/features/suppliers/screens/new_purchase_screen.dart';
import 'package:asks/features/suppliers/screens/supplier_history_screen.dart';
import 'package:asks/features/suppliers/screens/supplier_payment_screen.dart';
import 'package:asks/features/suppliers/screens/supplier_return_screen.dart';
import 'package:asks/features/suppliers/screens/supplier_tiles.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';

/// Supplier profile and history (paper Requirement 12: supplier profile,
/// supplier balance, supplier history). Opens from the Payables tab.
/// Balance card, four action buttons, the latest entries and a History
/// button for everything.
class SupplierDetailScreen extends StatefulWidget {
  const SupplierDetailScreen({super.key, required this.supplierId});

  final String supplierId;

  @override
  State<SupplierDetailScreen> createState() => _SupplierDetailScreenState();
}

class _SupplierDetailScreenState extends State<SupplierDetailScreen> {
  final _service = SupplierService();

  Supplier? _supplier;
  List<Purchase> _purchases = const [];
  List<SupplierPayment> _payments = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final supplier = await _service.getSupplier(widget.supplierId);
      final purchases = await _service.purchases(supplierId: widget.supplierId);
      final payments = await _service.payments(supplierId: widget.supplierId);
      if (!mounted) return;
      setState(() {
        _supplier = supplier;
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

  Future<void> _open(Widget screen, String savedMessage) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => screen),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(savedMessage)));
      _load();
    }
  }

  Future<void> _edit(Supplier s) async {
    final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => AddSupplierScreen(existing: s)));
    if (saved != true || !mounted) return;
    // Removed from the edit screen: nothing left to show here.
    try {
      await _service.getSupplier(s.id);
      await _load();
    } catch (_) {
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  Future<void> _remove(Supplier s) async {
    final removed = await removeWithConfirm(context,
        name: s.name,
        kind: 'supplier',
        remove: () => _service.deleteSupplier(s.id));
    if (removed && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _openHistory(Supplier s) async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => SupplierHistoryScreen(supplierId: s.id, title: s.name),
    ));
    if (mounted) _load();
  }

  Future<void> _launch(Uri uri) async {
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No app on this phone can open this.'.tr)));
    }
  }

  Widget _infoRow(IconData icon, String label, String value,
      {List<(IconData, String, Uri)> actions = const []}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconCircle(icon: icon, color: AppColors.bank, size: 36),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label.tr,
                style: TextStyle(fontSize: 13, color: AppColors.muted)),
            SelectableText(value,
                style: const TextStyle(
                    fontSize: 16.5, fontWeight: FontWeight.w600)),
          ]),
        ),
        for (final a in actions)
          IconButton(
            tooltip: a.$2.tr,
            visualDensity: VisualDensity.compact,
            color: AppColors.seed,
            icon: Icon(a.$1),
            onPressed: () => _launch(a.$3),
          ),
      ]),
    );
  }

  /// Name, business, contact person, phone (call / WhatsApp), email,
  /// address (map), what they supply and notes.
  Widget _infoCard(Supplier s) {
    final d = s.details;
    final phone = s.phone;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SectionCard(
        title: 'Supplier info'.tr,
        icon: Icons.contact_page_rounded,
        color: AppColors.bank,
        trailing: IconButton(
          tooltip: 'Edit supplier'.tr,
          icon: const Icon(Icons.edit_rounded),
          onPressed: () => _edit(s),
        ),
        children: [
          _infoRow(Icons.storefront_rounded, 'Supplier name', s.name),
          if (d.company != null)
            _infoRow(
                Icons.business_rounded, 'Business / company name', d.company!),
          if (d.contactPerson != null)
            _infoRow(Icons.person_rounded, 'Contact person', d.contactPerson!),
          if (phone != null)
            _infoRow(Icons.phone_rounded, 'Phone', phone, actions: [
              (Icons.call_rounded, 'Call', Uri(scheme: 'tel', path: phone)),
              (
                Icons.chat_rounded,
                'WhatsApp',
                Uri.parse(
                    'https://wa.me/${ReminderService.internationalPhone(phone)}')
              ),
            ]),
          if (d.email != null)
            _infoRow(Icons.email_rounded, 'Email', d.email!, actions: [
              (
                Icons.send_rounded,
                'Send email',
                Uri(scheme: 'mailto', path: d.email)
              ),
            ]),
          if (d.address != null)
            _infoRow(Icons.location_on_rounded, 'Address', d.address!,
                actions: [
                  (
                    Icons.map_rounded,
                    'Open map',
                    Uri.https('www.google.com', '/maps/search/',
                        {'api': '1', 'query': d.address!})
                  ),
                ]),
          if (d.supplies != null)
            _infoRow(
                Icons.inventory_2_rounded, 'What they supply', d.supplies!),
          if (d.notes != null)
            _infoRow(Icons.sticky_note_2_rounded, 'Notes', d.notes!),
          if (phone == null && d.isEmpty)
            TextButton.icon(
              onPressed: () => _edit(s),
              icon: const Icon(Icons.add_rounded),
              label: Text('Add phone, email, address and more'.tr),
            ),
        ],
      ),
    );
  }

  Widget _action(String label, String kind, VoidCallback onPressed) {
    final look = supplierEntryLook(kind);
    return Expanded(
      child: Card(
        margin: const EdgeInsets.all(4),
        elevation: 1,
        shadowColor: Colors.black12,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(children: [
              IconCircle(icon: look.icon, color: look.color, size: 44),
              const SizedBox(height: 6),
              Text(label,
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(Supplier supplier) {
    final purchased = _purchases.fold<int>(0, (s, p) => s + p.totalPaisa);
    final latest = <({DateTime time, Widget card})>[
      for (final p in _purchases)
        (time: p.time, card: PurchaseTile(purchase: p, showSupplier: false)),
      for (final p in _payments)
        if (p.purchaseId == null)
          (time: p.time, card: PaymentTile(payment: p, showSupplier: false)),
    ]..sort((a, b) => b.time.compareTo(a.time));
    final count = latest.length;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        HeroCard(
          label: supplier.company == null
              ? supplier.name
              : '${supplier.name} · ${supplier.company}',
          value: supplierBalanceText(supplier.balancePaisa),
          trailing: supplier.phone == null
              ? null
              : Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.phone_rounded,
                        color: Colors.white, size: 16),
                    const SizedBox(width: 4),
                    Text(supplier.phone!,
                        style: const TextStyle(color: Colors.white)),
                  ]),
                ),
          stats: [
            HeroStat('Purchases', '${_purchases.length}',
                Icons.local_shipping_rounded),
            HeroStat('Total bought', formatRupees(purchased),
                Icons.shopping_cart_rounded),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(children: [
            Row(children: [
              _action(
                  'New Purchase',
                  'purchase',
                  () => _open(NewPurchaseScreen(supplierId: supplier.id),
                      'Purchase saved')),
              _action(
                  'Paid',
                  'paid',
                  () => _open(
                      SupplierPaymentScreen(
                          supplier: supplier, direction: 'paid'),
                      'Payment saved')),
            ]),
            Row(children: [
              _action(
                  'Received',
                  'received',
                  () => _open(
                      SupplierPaymentScreen(
                          supplier: supplier, direction: 'received'),
                      'Payment saved')),
              _action(
                  'Return',
                  'return',
                  () => _open(SupplierReturnScreen(supplier: supplier),
                      'Return saved')),
            ]),
          ]),
        ),
        _infoCard(supplier),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Card(
            child: ListTile(
              key: const Key('supplierHistory'),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: const CircleAvatar(
                backgroundColor: AppColors.seed,
                foregroundColor: Colors.white,
                child: Icon(Icons.history_rounded),
              ),
              title: const Text('History',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              subtitle:
                  Text(count == 0 ? 'Nothing recorded yet' : '$count entries'),
              trailing: const Icon(Icons.chevron_right_rounded, size: 28),
              onTap: () => _openHistory(supplier),
            ),
          ),
        ),
        if (latest.isNotEmpty) ...[
          const DayHeader('Latest'),
          for (final e in latest.take(3)) e.card,
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final supplier = _supplier;
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null || supplier == null) {
      body = Center(
          child: EmptyState(_error ?? 'Supplier not found.',
              icon: Icons.error_outline));
    } else {
      body = _buildContent(supplier);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Supplier'),
        actions: [
          if (_supplier != null) ...[
            IconButton(
              tooltip: 'Edit supplier',
              icon: const Icon(Icons.edit_rounded),
              onPressed: () => _edit(_supplier!),
            ),
            IconButton(
              tooltip: 'Remove supplier',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => _remove(_supplier!),
            ),
          ],
        ],
      ),
      body: SafeArea(child: body),
    );
  }
}
