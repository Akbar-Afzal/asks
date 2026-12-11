import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:asks/core/utils/money.dart';
import 'package:asks/features/suppliers/models/supplier_model.dart';
import 'package:asks/features/suppliers/models/supplier_payment.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';

/// Paid (the shop paid the supplier) or Received (the supplier gave money to
/// the shop). [direction] is 'paid' or 'received'.
class SupplierPaymentScreen extends StatefulWidget {
  const SupplierPaymentScreen({
    super.key,
    required this.supplier,
    required this.direction,
  });

  final Supplier supplier;
  final String direction;

  @override
  State<SupplierPaymentScreen> createState() => _SupplierPaymentScreenState();
}

class _SupplierPaymentScreenState extends State<SupplierPaymentScreen> {
  final _service = SupplierService();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  String _method = 'cash';
  bool _saving = false;
  String? _error;

  bool get _isPaid => widget.direction == 'paid';

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int get _amount => parseRupeesToPaisa(_amountController.text) ?? 0;

  int get _balanceAfter {
    final change = _isPaid ? -_amount : _amount;
    return widget.supplier.balancePaisa + change;
  }

  Future<void> _save() async {
    final amount = parseRupeesToPaisa(_amountController.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Please enter an amount above zero.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _service.recordPayment(
        supplierId: widget.supplier.id,
        amountPaisa: amount,
        direction: widget.direction,
        method: _method,
        note: _noteController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on SupplierException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.supplier;
    return Scaffold(
      appBar: AppBar(title: Text(_isPaid ? 'Paid' : 'Received')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              s.name,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Balance: ${supplierBalanceText(s.balancePaisa)}',
              style: TextStyle(
                fontSize: 18,
                color: supplierBalanceColor(s.balancePaisa),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _isPaid
                  ? 'You paid the supplier.'
                  : 'The supplier gave money to you.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              autofocus: true,
              style: const TextStyle(fontSize: 22),
              decoration: const InputDecoration(labelText: 'Amount (Rs.)'),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            const Text('Method', style: TextStyle(fontSize: 16)),
            Wrap(
              spacing: 8,
              children: [
                for (final m in supplierPaymentMethods)
                  ChoiceChip(
                    label: Text(supplierMethodLabel(m)),
                    selected: _method == m,
                    onSelected: (_) => setState(() => _method = m),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _noteController,
              style: const TextStyle(fontSize: 20),
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
            if (_amount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  'After this: ${supplierBalanceText(_balanceAfter)}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: supplierBalanceColor(_balanceAfter),
                  ),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 16),
                ),
              ),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
              ),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    )
                  : Text(_isPaid ? 'Save Paid' : 'Save Received'),
            ),
          ],
        ),
      ),
    );
  }
}
