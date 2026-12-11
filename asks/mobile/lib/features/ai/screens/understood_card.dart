// ASKS — The "I understood:" card (paper Screen 4): Customer, Product,
// Amount, Payment, the sentence that is spoken, and warnings. Shown on the
// Speak / Photo screen (Step 7) and on the AI Verification screen (Step 8).

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../expenses/models/expense_model.dart';
import '../../inventory/models/product_model.dart' show formatQty;
import '../../payments/models/payments_overview.dart';
import '../models/parsed_entry.dart';
import '../nlu/summary.dart';

class UnderstoodCard extends StatelessWidget {
  final ParsedEntry entry;
  final String language;
  final VoidCallback onSpeak;

  const UnderstoodCard({
    super.key,
    required this.entry,
    required this.language,
    required this.onSpeak,
  });

  Widget _row(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: Colors.grey.shade200))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(label,
                style: TextStyle(fontSize: 15, color: AppColors.muted)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 16.5, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  static (Color, IconData) _look(EntryKind k) => switch (k) {
        EntryKind.sale => (AppColors.seed, Icons.shopping_bag_rounded),
        EntryKind.payment => (AppColors.cash, Icons.call_received_rounded),
        EntryKind.expense => (Color(0xFFE53935), Icons.receipt_long_rounded),
        EntryKind.unknown => (AppColors.expired, Icons.help_outline_rounded),
      };

  @override
  Widget build(BuildContext context) {
    final e = entry;
    String payment() {
      if (e.split.isNotEmpty) {
        return e.split.entries
            .map((s) => '${paymentMethodLabel(s.key)} ${formatRupees(s.value)}')
            .join('\n');
      }
      if (e.method == null) return '?';
      return paymentMethodLabel(e.method!);
    }

    final rows = <Widget>[];
    switch (e.kind) {
      case EntryKind.sale:
        rows.add(_row('Type', 'Sale'));
        rows.add(_row('Customer', e.customerName ?? '-'));
        // Each product: quantity x rate per unit = its total.
        for (final i in e.items) {
          final line = i.lineTotalPaisa;
          final rate = i.unitPricePaisa;
          rows.add(_row('Product', i.name));
          rows.add(_row('Quantity', '${formatQty(i.quantity)} ${i.unit}'));
          rows.add(_row(
              'Rate',
              rate == null
                  ? '? (price not known)'
                  : '${formatRupees(rate)} / ${i.unit}'));
          if (e.items.length > 1) {
            rows.add(
                _row('Line total', line == null ? '?' : formatRupees(line)));
          }
        }
        final total = e.saleTotalPaisa;
        rows.add(_row('Total', total == null ? '?' : formatRupees(total)));
        rows.add(_row('Payment', payment()));
      case EntryKind.payment:
        rows.add(_row('Type', 'Udhaar payment received'));
        rows.add(_row('Customer', e.customerName!));
        rows.add(_row('Amount', formatRupees(e.amountPaisa!)));
        rows.add(_row('Method', payment()));
      case EntryKind.expense:
        rows.add(_row('Type', 'Expense'));
        rows.add(_row('For', expenseCategoryLabel(e.expenseCategory!)));
        rows.add(_row('Amount', formatRupees(e.amountPaisa!)));
      case EntryKind.unknown:
        break;
    }

    final (color, icon) = _look(e.kind);
    return Card(
      elevation: 2,
      shadowColor: Colors.black12,
      clipBehavior: Clip.antiAlias,
      color: e.kind == EntryKind.unknown ? Colors.red.shade50 : null,
      child: Container(
        decoration: BoxDecoration(
            border: Border(top: BorderSide(color: color, width: 4))),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: color.withValues(alpha: 0.13),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('I understood:',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                IconButton.filledTonal(
                  tooltip: 'Say it again',
                  icon: const Icon(Icons.volume_up_rounded),
                  onPressed: onSpeak,
                ),
              ],
            ),
            const SizedBox(height: 4),
            ...rows,
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                understoodSentence(e, language),
                textDirection:
                    language == 'ur' ? TextDirection.rtl : TextDirection.ltr,
                style:
                    const TextStyle(fontSize: 15, fontStyle: FontStyle.italic),
              ),
            ),
            for (final note in e.notes)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber,
                        color: Colors.orange.shade800, size: 20),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(note,
                          style: TextStyle(
                              fontSize: 16, color: Colors.orange.shade900)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
