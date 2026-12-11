import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/record_actions.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/customers/models/customer_model.dart';
import 'package:asks/features/customers/screens/credit_limit_editor.dart';
import 'package:asks/features/customers/services/customer_service.dart';

/// "+ Add Customer" (paper Screen 5) and Khata "Edit customer": name,
/// phone and credit limit. Editing keeps the balance and the history.
class AddCustomerScreen extends StatefulWidget {
  const AddCustomerScreen({super.key, this.existing});

  /// Set when editing.
  final Customer? existing;

  @override
  State<AddCustomerScreen> createState() => _AddCustomerScreenState();
}

class _AddCustomerScreenState extends State<AddCustomerScreen> {
  final _service = CustomerService();
  late final _nameController =
      TextEditingController(text: widget.existing?.name ?? '');
  late final _phoneController =
      TextEditingController(text: widget.existing?.phone ?? '');
  late final _limitController = TextEditingController(
      text: (widget.existing?.creditLimitPaisa ?? 0) > 0
          ? '${widget.existing!.creditLimitPaisa ~/ 100}'
          : '');

  bool _saving = false;

  bool get _editing => widget.existing != null;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _limitController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      // The field only accepts digits, so this is whole rupees.
      final limitPaisa =
          (int.tryParse(_limitController.text.trim()) ?? 0) * 100;
      if (_editing) {
        await _service.updateCustomer(
          customerId: widget.existing!.id,
          name: _nameController.text,
          phone: _phoneController.text,
          creditLimitPaisa: limitPaisa,
        );
      } else {
        await _service.addCustomer(
          name: _nameController.text,
          phone: _phoneController.text,
          creditLimitPaisa: limitPaisa,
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
          List<TextInputFormatter>? formatters,
          String? helper,
          String? prefix,
          TextCapitalization caps = TextCapitalization.none}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: c,
          keyboardType: keyboard,
          inputFormatters: formatters,
          textCapitalization: caps,
          style: const TextStyle(fontSize: 19),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: label,
            helperText: helper,
            prefixText: prefix,
            prefixIcon: Icon(icon),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final e = widget.existing;
    final name = _nameController.text.trim();
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Edit Customer' : 'Add Customer'),
        actions: [
          if (e != null)
            IconButton(
              tooltip: 'Remove customer',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                final removed = await removeWithConfirm(context,
                    name: e.name,
                    kind: 'customer',
                    remove: () => _service.deleteCustomer(e.id));
                if (removed && context.mounted) Navigator.of(context).pop(true);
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
            label: Text(_editing ? 'Save Changes' : 'Save Customer'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: CircleAvatar(
              radius: 38,
              backgroundColor: AppColors.udhaar.withValues(alpha: 0.15),
              child: name.isEmpty
                  ? const Icon(Icons.person_add_alt_1_rounded,
                      size: 36, color: AppColors.udhaar)
                  : Text(name[0].toUpperCase(),
                      style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          color: AppColors.udhaar)),
            ),
          ),
          if (e != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Center(
                child: Pill(
                    e.balancePaisa > 0
                        ? 'Owes ${formatRupees(e.balancePaisa)}'
                        : 'Nothing owed',
                    color:
                        e.balancePaisa > 0 ? AppColors.udhaar : AppColors.cash),
              ),
            ),
          const SizedBox(height: 20),
          _field(_nameController, 'Customer name', Icons.person_rounded,
              caps: TextCapitalization.words),
          _field(_phoneController, 'Phone (optional)', Icons.phone_rounded,
              keyboard: TextInputType.phone,
              helper: 'Used for Udhaar reminders'),
          SectionCard(
            title: 'Credit limit',
            icon: Icons.credit_score_rounded,
            color: AppColors.udhaar,
            margin: const EdgeInsets.only(top: 4),
            children: [
              Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                    'The most Udhaar this customer may take. '
                    'New Udhaar above it is blocked.',
                    style: TextStyle(fontSize: 14, color: AppColors.muted)),
              ),
              CreditLimitEditor(
                  controller: _limitController,
                  balancePaisa: e?.balancePaisa ?? 0),
            ],
          ),
        ],
      ),
    );
  }
}
