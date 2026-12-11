// ASKS — Dukaan Band: what to do when the counted cash is not the expected
// cash (Step 10). A shortage / surplus is allowed (it is saved with the
// day), but first the shopkeeper checks the usual reasons, then can open
// the day's entries to find and fix the missing one.
// Interpretation: the paper only says the difference is shown; this
// checklist is an added help.

import 'package:flutter/material.dart';

import 'package:asks/core/i18n/tr.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/speak_button.dart';

class CashDifferenceHelp extends StatelessWidget {
  /// Counted - expected, in paisa (below 0 = shortage). 0 shows nothing.
  final int differencePaisa;

  /// Opens the day's entries ("VIEW FULL DAY").
  final VoidCallback onViewDay;

  final Color color;

  const CashDifferenceHelp({
    super.key,
    required this.differencePaisa,
    required this.onViewDay,
    required this.color,
  });

  static const _shortEn = [
    'A cash sale was not entered, or was entered as Udhaar / Easypaisa / JazzCash / Bank by mistake.',
    'An expense (tea, rent, bill) or a supplier payment was paid from the drawer but not entered.',
    'Too much change was given to a customer. Count the cash once more.',
  ];
  static const _shortUr = [
    'کوئی نقد فروخت درج نہیں ہوئی، یا غلطی سے ادھار / ایزی پیسہ / جاز کیش / بینک میں درج ہو گئی۔',
    'کوئی خرچہ (چائے، کرایہ، بل) یا سپلائر کی ادائیگی گلے سے دی گئی مگر درج نہیں ہوئی۔',
    'کسی گاہک کو زیادہ بقایا دے دیا گیا۔ نقد ایک بار پھر گنیں۔',
  ];
  static const _surplusEn = [
    'Udhaar money came back but the payment was not entered.',
    'A cash sale was entered as Udhaar or a digital payment, or was not entered at all.',
    'Money from home or elsewhere was put in the drawer. Count the cash once more.',
  ];
  static const _surplusUr = [
    'ادھار کی رقم واپس ملی مگر ادائیگی درج نہیں ہوئی۔',
    'کوئی نقد فروخت ادھار یا ڈیجیٹل میں درج ہو گئی، یا بالکل درج نہیں ہوئی۔',
    'گھر یا کہیں اور سے پیسے گلے میں رکھے گئے۔ نقد ایک بار پھر گنیں۔',
  ];

  @override
  Widget build(BuildContext context) {
    if (differencePaisa == 0) return const SizedBox.shrink();
    final ur = AppLang.isUrdu;
    final short = differencePaisa < 0;
    final amount = formatRupees(differencePaisa.abs());
    final title = short
        ? (ur ? '$amount کم ہیں — کیا کریں؟' : '$amount short — what to do?')
        : (ur ? '$amount زیادہ ہیں — کیا کریں؟' : '$amount extra — what to do?');
    final reasons =
        short ? (ur ? _shortUr : _shortEn) : (ur ? _surplusUr : _surplusEn);
    final last = ur
        ? 'وجہ مل جائے تو وہ اندراج کریں، فرق خود ختم ہو جائے گا۔ نہ ملے تو فرق کے ساتھ دکان بند کر دیں: فرق ریکارڈ میں محفوظ رہے گا۔'
        : 'Found it? Enter it and the difference goes away. Not found? Close the day with the difference: it is saved in the record.';

    return Card(
      margin: const EdgeInsets.only(top: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withValues(alpha: 0.4)),
      ),
      child: Theme(
        // No divider lines when it opens.
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: const Key('cashDifferenceHelp'),
          initiallyExpanded: true,
          leading: Icon(Icons.help_outline_rounded, color: color),
          title: Text(title,
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w700, color: color)),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(ur ? 'یہ چیک کریں:' : 'Check these:',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            for (var i = 0; i < reasons.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('${i + 1}. ${reasons[i]}',
                    style: const TextStyle(fontSize: 14.5)),
              ),
            const SizedBox(height: 4),
            Text(last,
                style: const TextStyle(
                    fontSize: 14.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onViewDay,
                  icon: const Icon(Icons.list_alt_rounded),
                  label: Text(ur ? 'آج کے اندراجات دیکھیں' : "See today's entries"),
                ),
              ),
              const SizedBox(width: 8),
              SpeakButton(
                onDark: false,
                lines: () => [
                  (title, ''),
                  for (final r in reasons) (r, ''),
                  (last, ''),
                ],
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
