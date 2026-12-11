import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/customers/models/credit_check.dart';

/// The credit warning / block box (paper Step 9, Requirement 8 "warn the
/// shopkeeper before additional credit"), with the explanation. Used by
/// New Sale and the AI Verification screen.
class CreditBox extends StatelessWidget {
  const CreditBox({super.key, required this.check});

  final CreditCheck check;

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (check.decision) {
      CreditDecision.blocked => (Colors.red.shade700, Icons.block),
      // Reaching the limit exactly is still allowed, but shown red.
      CreditDecision.warning when check.newBalancePaisa >= check.limitPaisa => (
          Colors.red.shade700,
          Icons.warning_amber
        ),
      CreditDecision.warning => (Colors.orange.shade800, Icons.warning_amber),
      CreditDecision.noLimit => (Colors.grey.shade700, Icons.info_outline),
      CreditDecision.allowed => (Colors.green.shade700, Icons.check_circle),
    };
    return Container(
      key: const Key('creditBox'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 8),
          Expanded(
            child: Text(check.explanation,
                style: TextStyle(fontSize: 17, color: color)),
          ),
        ],
      ),
    );
  }
}

/// Paper 7.2: "An authorized person (Owner/Shopkeeper with permission) can
/// override the block". Asks for that person's PIN and an optional reason.
/// Three wrong PINs close the dialog. Returns null when cancelled.
Future<CreditOverride?> showCreditOverrideDialog(
    BuildContext context, CreditCheck check) {
  return showDialog<CreditOverride>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CreditOverrideDialog(check: check),
  );
}

class _CreditOverrideDialog extends StatefulWidget {
  const _CreditOverrideDialog({required this.check});

  final CreditCheck check;

  @override
  State<_CreditOverrideDialog> createState() => _CreditOverrideDialogState();
}

class _CreditOverrideDialogState extends State<_CreditOverrideDialog> {
  static const _maxTries = 3;

  final _pin = TextEditingController();
  final _reason = TextEditingController();
  int _wrong = 0;
  bool _checking = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_pin.text.length != 4) {
      setState(() => _error = 'Enter the 4-digit PIN.');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final user = await AuthService()
        .authorizeCreditOverride(_pin.text)
        .catchError((_) => null);
    if (!mounted) return;
    if (user != null) {
      Navigator.of(context)
          .pop(CreditOverride(userId: user.userId, reason: _reason.text));
      return;
    }
    _wrong++;
    if (_wrong >= _maxTries) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _checking = false;
      _pin.clear();
      _error = 'Wrong PIN, or not allowed to override. '
          '${_maxTries - _wrong} tries left.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Credit override'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.check.explanation,
                style: TextStyle(fontSize: 16, color: Colors.red.shade700)),
            const SizedBox(height: 12),
            TextField(
              controller: _pin,
              autofocus: true,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              style: const TextStyle(fontSize: 22),
              decoration: const InputDecoration(
                labelText: 'Owner / Shopkeeper PIN',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _reason,
              style: const TextStyle(fontSize: 18),
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
                helperText: 'Saved in the Audit Log',
              ),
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
          onPressed: _checking ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _checking ? null : _submit,
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          child: const Text('OVERRIDE'),
        ),
      ],
    );
  }
}
