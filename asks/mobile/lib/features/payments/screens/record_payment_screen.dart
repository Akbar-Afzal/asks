import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:asks/core/utils/money.dart';
import 'package:asks/features/customers/models/customer_model.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/payments/models/payments_overview.dart';
import 'package:asks/features/payments/services/payment_service.dart';

/// "Record Payment" (paper Screens 6 and 9): a customer pays back Udhaar.
///
/// From Customer Detail the customer is fixed ([customerId]); from Payments
/// Overview the shopkeeper picks one of the customers who owe money.
class RecordPaymentScreen extends StatefulWidget {
  const RecordPaymentScreen({
    super.key,
    this.customerId,
    this.userId,
    this.initialAmountPaisa,
    this.initialMethod,
  });

  final String? customerId;
  final String? userId;

  /// Filled in by voice / photo entry (Step 7); still editable.
  final int? initialAmountPaisa;
  final String? initialMethod;

  @override
  State<RecordPaymentScreen> createState() => _RecordPaymentScreenState();
}

class _RecordPaymentScreenState extends State<RecordPaymentScreen> {
  final _customerService = CustomerService();
  final _paymentService = PaymentService();
  final _amountController = TextEditingController();

  List<Customer> _owing = const [];
  Customer? _customer;
  String _method = 'cash';
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final amount = widget.initialAmountPaisa;
    if (amount != null && amount > 0) {
      _amountController.text = amount % 100 == 0
          ? '${amount ~/ 100}'
          : (amount / 100).toStringAsFixed(2);
    }
    if (receiveMethods.contains(widget.initialMethod)) {
      _method = widget.initialMethod!;
    }
    _load();
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      if (widget.customerId != null) {
        final customer = await _customerService.getCustomer(widget.customerId!);
        if (!mounted) return;
        setState(() {
          _customer = customer;
          _loading = false;
        });
      } else {
        final all = await _customerService.listCustomers();
        if (!mounted) return;
        setState(() {
          _owing = all.where((c) => c.balancePaisa > 0).toList();
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  int get _amount => parseRupeesToPaisa(_amountController.text) ?? 0;

  Future<void> _save() async {
    final customer = _customer;
    if (customer == null) {
      setState(() => _error = 'Please choose the customer.');
      return;
    }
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
      await _paymentService.recordCustomerPayment(
        customerId: customer.id,
        amountPaisa: amount,
        method: _method,
        userId: widget.userId,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PaymentException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _customerPart() {
    if (widget.customerId != null) {
      return Text(
        _customer?.name ?? '',
        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
      );
    }
    if (_owing.isEmpty) {
      return const Text(
        'No customer has Udhaar right now.',
        style: TextStyle(fontSize: 20),
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: _customer?.id,
      isExpanded: true,
      style: const TextStyle(fontSize: 22, color: Colors.black),
      decoration: const InputDecoration(
        labelText: 'Customer',
        border: OutlineInputBorder(),
      ),
      items: [
        for (final c in _owing)
          DropdownMenuItem(
            value: c.id,
            child: Text('${c.name}  (${formatRupees(c.balancePaisa)})'),
          ),
      ],
      onChanged: (id) => setState(() {
        _customer = _owing.firstWhere((c) => c.id == id);
        _error = null;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customer = _customer;
    final after = customer == null ? null : customer.balancePaisa - _amount;

    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _customerPart(),
          if (customer != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Udhaar balance: ${formatRupees(customer.balancePaisa)}',
                style: const TextStyle(fontSize: 20),
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _amountController,
            autofocus: widget.customerId != null,
            style: const TextStyle(fontSize: 22),
            decoration: const InputDecoration(
              labelText: 'Amount received (Rs.)',
              border: OutlineInputBorder(),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
              for (final m in receiveMethods)
                ChoiceChip(
                  label: Text(paymentMethodLabel(m),
                      style: const TextStyle(fontSize: 18)),
                  selected: _method == m,
                  onSelected: (_) => setState(() => _method = m),
                ),
            ],
          ),
          if (after != null && _amount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                'Balance after this: ${formatRupees(after)}',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: after < 0 ? Colors.red : null,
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
                : const Text('Save Payment'),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Record Payment')),
      body: SafeArea(child: body),
    );
  }
}
