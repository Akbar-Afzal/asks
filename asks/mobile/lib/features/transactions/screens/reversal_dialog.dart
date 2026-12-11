// ASKS — Reverse a transaction (paper Step 12). Owner only: the Owner types
// a reason and the Owner PIN; the reversal goes in the Audit Trail.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../auth/services/auth_service.dart';
import '../services/reversal_service.dart';

/// True when the transaction was reversed.
Future<bool> showReversalDialog(BuildContext context,
    {required String transactionId, required String label}) async {
  final done = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ReversalDialog(transactionId: transactionId, label: label),
  );
  return done == true;
}

class _ReversalDialog extends StatefulWidget {
  const _ReversalDialog({required this.transactionId, required this.label});

  final String transactionId;
  final String label;

  @override
  State<_ReversalDialog> createState() => _ReversalDialogState();
}

class _ReversalDialogState extends State<_ReversalDialog> {
  final _pin = TextEditingController();
  final _reason = TextEditingController();
  bool _working = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_reason.text.trim().isEmpty) {
      setState(() => _error = 'Write why it is reversed.');
      return;
    }
    if (_pin.text.length != 4) {
      setState(() => _error = 'Enter the 4-digit Owner PIN.');
      return;
    }
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final owner = await AuthService().authorizeOwner(_pin.text);
      if (owner == null) {
        if (!mounted) return;
        setState(() {
          _working = false;
          _pin.clear();
          _error = 'Wrong Owner PIN.';
        });
        return;
      }
      await ReversalService().reverse(
          transactionId: widget.transactionId,
          owner: owner,
          reason: _reason.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reverse transaction'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.label, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 4),
            const Text('Stock, Udhaar and cash go back.',
                style: TextStyle(fontSize: 14, color: Colors.black54)),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              autofocus: true,
              style: const TextStyle(fontSize: 18),
              decoration: const InputDecoration(
                labelText: 'Reason',
                helperText: 'Saved in the Audit Trail',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _pin,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              style: const TextStyle(fontSize: 22),
              decoration: const InputDecoration(labelText: 'Owner PIN'),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!,
                    style: const TextStyle(color: Colors.red, fontSize: 15)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _working ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _working ? null : _submit,
          child: const Text('REVERSE'),
        ),
      ],
    );
  }
}
