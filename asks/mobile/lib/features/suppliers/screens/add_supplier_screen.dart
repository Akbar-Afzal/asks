import 'package:flutter/material.dart';

import 'package:asks/core/i18n/tr.dart';
import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/widgets/record_actions.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/suppliers/models/supplier_model.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';

/// "+ Add Supplier" (paper Screen 8) and "Edit Supplier": name, phone and
/// (version 7) business name, contact person, email, address, what they
/// supply and notes. A new supplier's
/// balance starts at 0; editing keeps the balance and the history.
class AddSupplierScreen extends StatefulWidget {
  const AddSupplierScreen({super.key, this.existing});

  /// Set when editing.
  final Supplier? existing;

  @override
  State<AddSupplierScreen> createState() => _AddSupplierScreenState();
}

class _AddSupplierScreenState extends State<AddSupplierScreen> {
  final _service = SupplierService();
  late final _nameController =
      TextEditingController(text: widget.existing?.name ?? '');
  late final _phoneController =
      TextEditingController(text: widget.existing?.phone ?? '');
  late final _company =
      TextEditingController(text: widget.existing?.details.company ?? '');
  late final _contact =
      TextEditingController(text: widget.existing?.details.contactPerson ?? '');
  late final _email =
      TextEditingController(text: widget.existing?.details.email ?? '');
  late final _address =
      TextEditingController(text: widget.existing?.details.address ?? '');
  late final _supplies =
      TextEditingController(text: widget.existing?.details.supplies ?? '');
  late final _notes =
      TextEditingController(text: widget.existing?.details.notes ?? '');

  bool _saving = false;

  bool get _editing => widget.existing != null;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    for (final c in [_company, _contact, _email, _address, _supplies, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  SupplierDetails get _details => SupplierDetails(
        company: _company.text,
        contactPerson: _contact.text,
        email: _email.text,
        address: _address.text,
        supplies: _supplies.text,
        notes: _notes.text,
      );

  String? get _emailError {
    final t = _email.text.trim();
    return t.isEmpty || isValidEmail(t) ? null : 'Example: name@gmail.com'.tr;
  }

  Future<void> _save() async {
    if (_emailError != null) return;
    setState(() => _saving = true);
    try {
      if (_editing) {
        await _service.updateSupplier(
          supplierId: widget.existing!.id,
          name: _nameController.text,
          phone: _phoneController.text,
          details: _details,
        );
      } else {
        await _service.addSupplier(
          name: _nameController.text,
          phone: _phoneController.text,
          details: _details,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Widget _field(TextEditingController c, String label, IconData icon,
          {TextInputType? keyboard,
          String? helper,
          String? error,
          int maxLines = 1,
          TextCapitalization caps = TextCapitalization.none}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: c,
          keyboardType: keyboard,
          textCapitalization: caps,
          minLines: 1,
          maxLines: maxLines,
          style: const TextStyle(fontSize: 18),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: label,
            helperText: helper,
            errorText: error,
            prefixIcon: Icon(icon),
          ),
        ),
      );

  Widget _group(String title, IconData icon, List<Widget> fields) =>
      SectionCard(
        title: title,
        icon: icon,
        color: AppColors.bank,
        children: [const SizedBox(height: 6), ...fields],
      );

  @override
  Widget build(BuildContext context) {
    final e = widget.existing;
    final name = _nameController.text.trim();
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Edit Supplier'.tr : 'Add Supplier'.tr),
        actions: [
          if (e != null)
            IconButton(
              tooltip: 'Remove supplier',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                final removed = await removeWithConfirm(context,
                    name: e.name,
                    kind: 'supplier',
                    remove: () => _service.deleteSupplier(e.id));
                if (removed && context.mounted) {
                  Navigator.of(context).pop(true);
                }
              },
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(58)),
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 3, color: Colors.white))
                : const Icon(Icons.check_rounded),
            label: Text(_editing ? 'Save Changes'.tr : 'Save Supplier'.tr),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: CircleAvatar(
              radius: 38,
              backgroundColor: AppColors.bank.withValues(alpha: 0.14),
              child: name.isEmpty
                  ? const Icon(Icons.local_shipping_rounded,
                      size: 34, color: AppColors.bank)
                  : Text(name[0].toUpperCase(),
                      style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          color: AppColors.bank)),
            ),
          ),
          if (e != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Center(
                child: Pill(supplierBalanceText(e.balancePaisa),
                    color: supplierBalanceColor(e.balancePaisa)),
              ),
            ),
          const SizedBox(height: 8),
          _group('Basic info'.tr, Icons.badge_rounded, [
            _field(
                _nameController, 'Supplier name *'.tr, Icons.storefront_rounded,
                caps: TextCapitalization.words),
            _field(
                _company, 'Business / company name'.tr, Icons.business_rounded,
                caps: TextCapitalization.words),
            _field(_contact, 'Contact person'.tr, Icons.person_rounded,
                caps: TextCapitalization.words),
          ]),
          _group('Contact'.tr, Icons.contact_phone_rounded, [
            _field(_phoneController, 'Phone / WhatsApp number'.tr,
                Icons.phone_rounded,
                keyboard: TextInputType.phone),
            _field(_email, 'Email'.tr, Icons.email_rounded,
                keyboard: TextInputType.emailAddress, error: _emailError),
            _field(_address, 'Address'.tr, Icons.location_on_rounded,
                maxLines: 3,
                keyboard: TextInputType.streetAddress,
                caps: TextCapitalization.sentences),
          ]),
          _group('More'.tr, Icons.notes_rounded, [
            _field(_supplies, 'What they supply'.tr, Icons.inventory_2_rounded,
                helper: 'e.g. sugar, flour, oil'.tr,
                caps: TextCapitalization.sentences),
            _field(_notes, 'Notes'.tr, Icons.sticky_note_2_rounded,
                maxLines: 4, caps: TextCapitalization.sentences),
          ]),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
