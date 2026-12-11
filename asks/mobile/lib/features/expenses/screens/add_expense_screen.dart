import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:asks/core/utils/money.dart';
import 'package:asks/features/expenses/models/expense_model.dart';
import 'package:asks/features/expenses/services/expense_service.dart';

/// "+ Add Expense" (paper Requirement 14): category, amount and a note.
/// The expense is paid in cash from the drawer (see ExpenseService).
class AddExpenseScreen extends StatefulWidget {
  const AddExpenseScreen({
    super.key,
    this.userId,
    this.initialCategory,
    this.initialAmountPaisa,
  });

  final String? userId;

  /// Filled in by voice / photo entry (Step 7); still editable.
  final String? initialCategory;
  final int? initialAmountPaisa;

  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  final _service = ExpenseService();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  String? _category;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (expenseCategories.containsKey(widget.initialCategory)) {
      _category = widget.initialCategory;
    }
    final amount = widget.initialAmountPaisa;
    if (amount != null && amount > 0) {
      _amountController.text = amount % 100 == 0
          ? '${amount ~/ 100}'
          : (amount / 100).toStringAsFixed(2);
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_category == null) {
      setState(() => _error = 'Please choose what the expense was for.');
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
      await _service.addExpense(
        category: _category!,
        amountPaisa: amount,
        note: _noteController.text,
        userId: widget.userId,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ExpenseException catch (e) {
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
    return Scaffold(
      appBar: AppBar(title: const Text('Add Expense')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('What for?', style: TextStyle(fontSize: 18)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in expenseCategories.entries)
                  ChoiceChip(
                    label:
                        Text(entry.value, style: const TextStyle(fontSize: 18)),
                    selected: _category == entry.key,
                    onSelected: (_) => setState(() {
                      _category = entry.key;
                      _error = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              style: const TextStyle(fontSize: 22),
              decoration: const InputDecoration(
                labelText: 'Amount (Rs.)',
                helperText: 'Paid in cash from the drawer',
                border: OutlineInputBorder(),
              ),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _noteController,
              style: const TextStyle(fontSize: 20),
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                border: OutlineInputBorder(),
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
                  : const Text('Save Expense'),
            ),
          ],
        ),
      ),
    );
  }
}
