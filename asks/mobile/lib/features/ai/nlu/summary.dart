// ASKS — The "I understood ..." sentence (paper Step 7, Requirement 4
// "shows/speaks the information"). Shown on screen and spoken by TTS in
// the shop's language: 'en' | 'roman_ur' | 'ur'.

import '../../customers/models/credit_check.dart';
import '../../expenses/models/expense_model.dart';
import '../../inventory/models/product_model.dart' show formatQty;
import '../models/parsed_entry.dart';

String _rs(int paisa) => '${(paisa / 100).round()}';

const _unitUr = {'kg': 'کلو', 'bottle': 'بوتل', 'pack': 'پیکٹ', 'piece': 'عدد'};

const _methodEn = {
  'cash': 'Cash',
  'easypaisa': 'Easypaisa',
  'jazzcash': 'JazzCash',
  'bank': 'Bank',
  'udhaar': 'Udhaar',
};
const _methodUr = {
  'cash': 'نقد',
  'easypaisa': 'ایزی پیسہ',
  'jazzcash': 'جاز کیش',
  'bank': 'بینک',
  'udhaar': 'ادھار',
};
const _expenseUr = {
  'rent': 'کرایہ',
  'electricity': 'بجلی',
  'transport': 'ٹرانسپورٹ',
  'wages': 'تنخواہ',
  'maintenance': 'مرمت',
  'other': 'دیگر',
};

String understoodSentence(ParsedEntry e, String language) {
  final ur = language == 'ur';
  final roman = language == 'roman_ur';
  final methods = ur ? _methodUr : _methodEn;

  // "Sugar 5 kg, 130 rupay fi kg, 650 rupay": quantity, rate, line total.
  String items() => e.items.map((i) {
        final unit = ur ? (_unitUr[i.unit] ?? i.unit) : i.unit;
        final rate = i.unitPricePaisa;
        final line = i.lineTotalPaisa;
        final price = rate == null || line == null
            ? ''
            : ur
                ? '، ${_rs(rate)} روپے فی $unit، ${_rs(line)} روپے'
                : roman
                    ? ', ${_rs(rate)} rupay fi $unit, ${_rs(line)} rupay'
                    : ' at Rs. ${_rs(rate)} per $unit, Rs. ${_rs(line)}';
        return '${i.name} ${formatQty(i.quantity)} $unit$price';
      }).join(ur ? '؛ ' : '; ');

  String payment() {
    if (e.split.isNotEmpty) {
      return e.split.entries
          .map((s) => '${methods[s.key]} ${_rs(s.value)}')
          .join(ur ? '، ' : ', ');
    }
    return e.method == null ? '' : methods[e.method]!;
  }

  switch (e.kind) {
    case EntryKind.sale:
      final total = e.saleTotalPaisa;
      final who = e.customerName;
      final pay = payment();
      if (ur) {
        return [
          'میں نے سمجھا:',
          if (who != null) '$who کو فروخت۔' else 'فروخت۔',
          if (e.items.isNotEmpty) '${items()}۔',
          if (total != null) 'کل ${_rs(total)} روپے۔',
          if (pay.isNotEmpty) 'ادائیگی: $pay۔',
          'ابھی محفوظ نہیں ہوا۔',
        ].join(' ');
      }
      if (roman) {
        return [
          'Maine samjha:',
          if (who != null) '$who ko sale.' else 'Sale.',
          if (e.items.isNotEmpty) '${items()}.',
          if (total != null) 'Total ${_rs(total)} rupay.',
          if (pay.isNotEmpty) 'Payment: $pay.',
          'Abhi save nahi hua.',
        ].join(' ');
      }
      return [
        'I understood:',
        if (who != null) 'sale to $who.' else 'a sale.',
        if (e.items.isNotEmpty) '${items()}.',
        if (total != null) 'Total Rs. ${_rs(total)}.',
        if (pay.isNotEmpty) 'Payment: $pay.',
        'Nothing is saved yet.',
      ].join(' ');

    case EntryKind.payment:
      final who = e.customerName!;
      final amount = _rs(e.amountPaisa!);
      final m = methods[e.method]!;
      if (ur) return 'میں نے سمجھا: $who نے $amount روپے $m ادا کیے۔';
      if (roman) return 'Maine samjha: $who ne $amount rupay $m mein diye.';
      return 'I understood: $who paid Rs. $amount by $m.';

    case EntryKind.expense:
      final amount = _rs(e.amountPaisa!);
      final cat = e.expenseCategory!;
      if (ur) return 'میں نے سمجھا: خرچہ، ${_expenseUr[cat]}، $amount روپے۔';
      final label = expenseCategoryLabel(cat);
      if (roman) return 'Maine samjha: kharcha, $label, $amount rupay.';
      return 'I understood: expense, $label, Rs. $amount.';

    case EntryKind.unknown:
      if (ur) return 'معاف کیجیے، سمجھ نہیں آیا۔ دوبارہ کوشش کریں۔';
      if (roman) return 'Maaf kijiye, samajh nahi aaya. Dobara koshish karein.';
      return 'Sorry, I did not understand. Please try again.';
  }
}

/// Step 9: the credit warning / block, spoken before the question.
/// Empty when the Udhaar is within limit or no limit is set.
String creditSentence(CreditCheck c, String language) {
  final who = c.customerName;
  final total = _rs(c.newBalancePaisa);
  final limit = _rs(c.limitPaisa);
  switch (c.decision) {
    case CreditDecision.warning:
      if (language == 'ur') {
        return 'دھیان دیں: $who کا ادھار $total روپے ہو جائے گا، '
            'حد $limit روپے کا ${c.usedPercent}٪۔';
      }
      if (language == 'roman_ur') {
        return 'Dhyan dein: $who ka Udhaar $total rupay ho jayega, '
            'limit $limit ka ${c.usedPercent} percent.';
      }
      return 'Warning: $who will owe Rs. $total, '
          '${c.usedPercent} percent of the Rs. $limit limit.';
    case CreditDecision.blocked:
      final over = _rs(c.overByPaisa);
      if (language == 'ur') {
        return 'رکیں: $who کا ادھار $total روپے ہو جائے گا، '
            'حد سے $over روپے زیادہ۔ نیا ادھار بند ہے۔';
      }
      if (language == 'roman_ur') {
        return 'Rukiye: $who ka Udhaar $total rupay ho jayega, '
            'limit se $over rupay zyada. Naya Udhaar block hai.';
      }
      return 'Stop: $who will owe Rs. $total, Rs. $over over the limit. '
          'New Udhaar is blocked.';
    case CreditDecision.allowed:
    case CreditDecision.noLimit:
      return '';
  }
}

/// Step 8 (paper Problem 4): asked after the "I understood" sentence.
/// [complete] false = something is missing, so CONFIRM is off.
/// [blocked] (Step 9) = over the credit limit, CONFIRM is off.
String verifyQuestion(String language,
    {required bool complete, bool blocked = false}) {
  if (blocked) {
    if (language == 'ur') return 'اوور رائیڈ یا ایڈٹ دبائیں۔';
    if (language == 'roman_ur') return 'OVERRIDE ya EDIT dabayein.';
    return 'Tap OVERRIDE or EDIT.';
  }
  if (language == 'ur') {
    return complete
        ? 'کیا یہ درست ہے؟ ہاں یا نہیں بولیں۔'
        : 'کچھ معلومات کم ہیں۔ ایڈٹ دبا کر پوری کریں۔';
  }
  if (language == 'roman_ur') {
    return complete
        ? 'Kya yeh theek hai? Haan ya Nahi bolein.'
        : 'Kuch maloomat kam hain. EDIT daba kar poori karein.';
  }
  return complete
      ? 'Is this correct? Say Yes or No.'
      : 'Some details are missing. Tap EDIT to fill them in.';
}
