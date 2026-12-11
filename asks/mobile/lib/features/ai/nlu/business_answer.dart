// ASKS — The assistant's answer, said in the shop's language (paper Step
// 13, Requirement 22 "The system answers using the recorded business
// data"). AssistantService fills the figures; this file only words them.
// Pure Dart: flutter test test/step_13_assistant_test.dart

import '../../../core/utils/money.dart';
import '../../expenses/models/expense_model.dart' show expenseCategoryLabel;
import '../../inventory/models/product_model.dart' show formatQty;
import 'business_question.dart';

enum AnswerStatus { ok, notAllowed, notFound }

class BusinessAnswer {
  final BusinessQuestion question;
  final AnswerStatus status;

  /// The main amount (sales, Udhaar, expenses, cash, profit, owed).
  final int paisa;

  /// Sales: number of sales; total Udhaar / payable: number of people.
  final int count;

  /// Sales: split by method (cash, easypaisa, jazzcash, bank, udhaar).
  final Map<String, int> byMethod;

  /// Stock of one product.
  final double quantity;
  final String unit;

  /// Low stock: the product names.
  final List<String> names;

  /// Profit: some sales had no known purchase cost (Step 10 rule).
  final bool upperBound;

  /// Top products / top Udhaar: name -> amount, largest first.
  final List<MapEntry<String, int>> ranked;

  /// Summary: expenses | given | recovered | profit; purchases: paid.
  final Map<String, int> figures;

  const BusinessAnswer(
    this.question, {
    this.status = AnswerStatus.ok,
    this.paisa = 0,
    this.count = 0,
    this.byMethod = const {},
    this.quantity = 0,
    this.unit = '',
    this.names = const [],
    this.upperBound = false,
    this.ranked = const [],
    this.figures = const {},
  });

  const BusinessAnswer.notAllowed(this.question)
      : status = AnswerStatus.notAllowed,
        paisa = 0,
        count = 0,
        byMethod = const {},
        quantity = 0,
        unit = '',
        names = const [],
        upperBound = false,
        ranked = const [],
        figures = const {};
}

/// Example questions for Screen 12 (the paper's three).
List<String> exampleQuestions(String language, {String customer = 'Aslam'}) =>
    switch (language) {
      'ur' => [
          'آج کتنی سیل ہوئی؟',
          '$customer کا کتنا ادھار ہے؟',
          'اس مہینے کا خرچہ کتنا ہے؟',
        ],
      'roman_ur' => [
          'Aaj kitni sale hui?',
          '$customer ka kitna Udhaar hai?',
          'Is mahine ka kharcha kitna hai?',
        ],
      _ => [
          'How much did we sell today?',
          'How much Udhaar does $customer owe?',
          'What are the expenses this month?',
        ],
    };

String _money(int paisa, String lang) {
  final en = formatRupees(paisa);
  if (lang == 'en') return en;
  final n = en.replaceFirst('Rs. ', '');
  return lang == 'ur' ? '$n روپے' : '$n rupay';
}

const _methodsEn = {
  'cash': 'Cash',
  'easypaisa': 'Easypaisa',
  'jazzcash': 'JazzCash',
  'bank': 'Bank',
  'udhaar': 'Udhaar',
};
const _methodsUr = {
  'cash': 'نقد',
  'easypaisa': 'ایزی پیسہ',
  'jazzcash': 'جاز کیش',
  'bank': 'بینک',
  'udhaar': 'ادھار',
};
const _unitsUr = {
  'kg': 'کلو',
  'bottle': 'بوتل',
  'pack': 'پیکٹ',
  'piece': 'عدد'
};
const _unitsRoman = {
  'kg': 'kilo',
  'bottle': 'botal',
  'pack': 'packet',
  'piece': 'adad'
};

String _periodWord(BusinessQuestion q, String lang) {
  final n = q.days;
  return switch ((q.period, lang)) {
    (QuestionPeriod.dayBefore, 'ur') => 'پرسوں',
    (QuestionPeriod.lastMonth, 'ur') => 'پچھلے مہینے',
    (QuestionPeriod.year, 'ur') => 'اس سال',
    (QuestionPeriod.lastYear, 'ur') => 'پچھلے سال',
    (QuestionPeriod.days, 'ur') => 'پچھلے $n دن میں',
    (QuestionPeriod.dayBefore, 'roman_ur') => 'Parson',
    (QuestionPeriod.lastMonth, 'roman_ur') => 'Pichle mahine',
    (QuestionPeriod.year, 'roman_ur') => 'Is saal',
    (QuestionPeriod.lastYear, 'roman_ur') => 'Pichle saal',
    (QuestionPeriod.days, 'roman_ur') => 'Pichle $n din mein',
    (QuestionPeriod.dayBefore, _) => 'The day before yesterday',
    (QuestionPeriod.lastMonth, _) => 'Last month',
    (QuestionPeriod.year, _) => 'This year',
    (QuestionPeriod.lastYear, _) => 'Last year',
    (QuestionPeriod.days, _) => 'In the last $n days',
    (QuestionPeriod.today, 'ur') => 'آج',
    (QuestionPeriod.yesterday, 'ur') => 'کل',
    (QuestionPeriod.week, 'ur') => 'پچھلے 7 دن میں',
    (QuestionPeriod.month, 'ur') => 'اس مہینے',
    (QuestionPeriod.today, 'roman_ur') => 'Aaj',
    (QuestionPeriod.yesterday, 'roman_ur') => 'Kal',
    (QuestionPeriod.week, 'roman_ur') => 'Pichle 7 din mein',
    (QuestionPeriod.month, 'roman_ur') => 'Is mahine',
    (QuestionPeriod.today, _) => 'Today',
    (QuestionPeriod.yesterday, _) => 'Yesterday',
    (QuestionPeriod.week, _) => 'In the last 7 days',
    (QuestionPeriod.month, _) => 'This month',
  };
}

/// The answer to show and speak, in 'en' | 'roman_ur' | 'ur'.
String answerSentence(BusinessAnswer a, String lang) {
  final ur = lang == 'ur';
  final roman = lang == 'roman_ur';
  final q = a.question;
  final when = _periodWord(q, lang);
  String rs(int p) => _money(p, lang);

  if (a.status == AnswerStatus.notAllowed) {
    return ur
        ? 'یہ معلومات آپ کے لیے بند ہے۔ مالک سے پوچھیں۔'
        : roman
            ? 'Ye maloomat aap ke liye band hai. Owner se poochein.'
            : 'You are not allowed to see this. Please ask the Owner.';
  }
  if (a.status == AnswerStatus.notFound) {
    final name = q.name ?? '';
    return ur
        ? '$name ریکارڈ میں نہیں ملا۔'
        : roman
            ? '$name record mein nahi mila.'
            : '$name was not found in the records.';
  }

  switch (q.topic) {
    case QuestionTopic.sales:
      if (a.count == 0) {
        return ur
            ? '$when کوئی سیل نہیں ہوئی۔'
            : roman
                ? '$when koi sale nahi hui.'
                : '$when there were no sales.';
      }
      final names = ur ? _methodsUr : _methodsEn;
      final split = [
        for (final m in const [
          'cash',
          'easypaisa',
          'jazzcash',
          'bank',
          'udhaar'
        ])
          if ((a.byMethod[m] ?? 0) > 0) '${names[m]} ${rs(a.byMethod[m]!)}',
      ].join(ur ? '، ' : ', ');
      return ur
          ? '$when ${rs(a.paisa)} کی سیل ہوئی، ${a.count} سیل۔ $split۔'
          : roman
              ? '$when ${rs(a.paisa)} ki sale hui, ${a.count} sale. $split.'
              : '$when sales were ${rs(a.paisa)} from ${a.count} '
                  '${a.count == 1 ? 'sale' : 'sales'}. $split.';

    case QuestionTopic.customerUdhaar:
      final name = q.name!;
      if (a.paisa <= 0) {
        return ur
            ? '$name کا کوئی ادھار نہیں ہے۔'
            : roman
                ? '$name ka koi Udhaar nahi hai.'
                : '$name owes nothing.';
      }
      return ur
          ? '$name کا ${rs(a.paisa)} ادھار ہے۔'
          : roman
              ? '$name ka ${rs(a.paisa)} Udhaar hai.'
              : '$name owes ${rs(a.paisa)} Udhaar.';

    case QuestionTopic.totalUdhaar:
      return ur
          ? 'کل ادھار ${rs(a.paisa)} ہے، ${a.count} گاہکوں پر۔'
          : roman
              ? 'Kul Udhaar ${rs(a.paisa)} hai, ${a.count} customers par.'
              : 'Customers owe ${rs(a.paisa)} Udhaar in total '
                  '(${a.count} ${a.count == 1 ? 'customer' : 'customers'}).';

    case QuestionTopic.udhaarGiven:
      return ur
          ? '$when ${rs(a.paisa)} کا نیا ادھار دیا گیا۔'
          : roman
              ? '$when ${rs(a.paisa)} ka naya Udhaar diya gaya.'
              : '$when ${rs(a.paisa)} of new Udhaar was given.';

    case QuestionTopic.udhaarRecovered:
      return ur
          ? '$when ${rs(a.paisa)} ادھار واپس ملا۔'
          : roman
              ? '$when ${rs(a.paisa)} Udhaar wapas mila.'
              : '$when ${rs(a.paisa)} of Udhaar was paid back.';

    case QuestionTopic.expenses:
      if (q.name != null) {
        final cat = categoryWord(q.name!, lang);
        return ur
            ? '$when $cat کا خرچہ ${rs(a.paisa)} ہے۔'
            : roman
                ? '$when $cat ka kharcha ${rs(a.paisa)} hai.'
                : '$when the $cat expenses are ${rs(a.paisa)}.';
      }
      return ur
          ? '$when کا خرچہ ${rs(a.paisa)} ہے۔'
          : roman
              ? '$when ka kharcha ${rs(a.paisa)} hai.'
              : '$when the expenses are ${rs(a.paisa)}.';

    case QuestionTopic.cash:
      return ur
          ? 'گلے میں ${rs(a.paisa)} نقد ہونے چاہئیں۔'
          : roman
              ? 'Galle mein ${rs(a.paisa)} cash hona chahiye.'
              : 'There should be ${rs(a.paisa)} cash in the drawer.';

    case QuestionTopic.profit:
      final word = a.paisa < 0
          ? (ur
              ? 'نقصان'
              : roman
                  ? 'nuqsan'
                  : 'loss')
          : (ur
              ? 'منافع'
              : roman
                  ? 'munafa'
                  : 'profit');
      final note = !a.upperBound
          ? ''
          : ur
              ? ' کچھ چیزوں کی خرید قیمت معلوم نہیں، اصل منافع کم ہو سکتا ہے۔'
              : roman
                  ? ' Kuch cheezon ki khareed qeemat maloom nahi, asal munafa kam ho sakta hai.'
                  : ' Some items have no known purchase cost, so the real profit may be lower.';
      return ur
          ? '$when خرچے کے بعد ${rs(a.paisa.abs())} $word ہے۔$note'
          : roman
              ? '$when kharche ke baad ${rs(a.paisa.abs())} $word hai.$note'
              : '$when the net $word after expenses is '
                  '${rs(a.paisa.abs())}.$note';

    case QuestionTopic.stock:
      final unit = ur
          ? (_unitsUr[a.unit] ?? a.unit)
          : roman
              ? (_unitsRoman[a.unit] ?? a.unit)
              : a.unit;
      final qty = formatQty(a.quantity);
      return ur
          ? '${q.name} کا سٹاک $qty $unit ہے۔'
          : roman
              ? '${q.name} ka stock $qty $unit hai.'
              : '${q.name}: $qty $unit in stock.';

    case QuestionTopic.lowStock:
      if (a.names.isEmpty) {
        return ur
            ? 'کوئی چیز کم نہیں ہے۔'
            : roman
                ? 'Koi cheez kam nahi hai.'
                : 'Nothing is low on stock.';
      }
      final list = a.names.join(ur ? '، ' : ', ');
      return ur
          ? 'یہ چیزیں کم ہیں: $list۔'
          : roman
              ? 'Ye cheezen kam hain: $list.'
              : 'Low on stock: $list.';

    case QuestionTopic.supplierOwed:
      final name = q.name!;
      if (a.paisa == 0) {
        return ur
            ? '$name کا کوئی حساب باقی نہیں۔'
            : roman
                ? '$name ka koi hisaab baqi nahi.'
                : 'Nothing is owed to or by $name.';
      }
      if (a.paisa < 0) {
        return ur
            ? '$name نے آپ کو ${rs(-a.paisa)} دینے ہیں۔'
            : roman
                ? '$name ne aap ko ${rs(-a.paisa)} dene hain.'
                : '$name owes you ${rs(-a.paisa)}.';
      }
      return ur
          ? 'آپ نے $name کو ${rs(a.paisa)} دینے ہیں۔'
          : roman
              ? 'Aap ne $name ko ${rs(a.paisa)} dene hain.'
              : 'You owe $name ${rs(a.paisa)}.';

    case QuestionTopic.totalPayable:
      return ur
          ? 'سپلائرز کو کل ${rs(a.paisa)} دینے ہیں، ${a.count} سپلائرز۔'
          : roman
              ? 'Suppliers ko kul ${rs(a.paisa)} dene hain, ${a.count} suppliers.'
              : 'You owe suppliers ${rs(a.paisa)} in total '
                  '(${a.count} ${a.count == 1 ? 'supplier' : 'suppliers'}).';

    case QuestionTopic.productSales:
      final name = q.name!;
      if (a.quantity <= 0) {
        return ur
            ? '$when $name نہیں بکا۔'
            : roman
                ? '$when $name nahi bika.'
                : '$when no $name was sold.';
      }
      final qty = '${formatQty(a.quantity)} ${unitWord(a.unit, lang)}';
      return ur
          ? '$when $qty $name بکا، ${rs(a.paisa)} کا۔'
          : roman
              ? '$when $qty $name bika, ${rs(a.paisa)} ka.'
              : '$when $qty of $name was sold for ${rs(a.paisa)}.';

    case QuestionTopic.topProducts:
      if (a.ranked.isEmpty) {
        return ur
            ? '$when کوئی چیز نہیں بکی۔'
            : roman
                ? '$when koi cheez nahi biki.'
                : '$when nothing was sold.';
      }
      final list = _rankedList(a.ranked, lang);
      return ur
          ? '$when سب سے زیادہ بکنے والی چیزیں: $list۔'
          : roman
              ? '$when sabse zyada bikne wali cheezen: $list.'
              : '$when the best sellers were: $list.';

    case QuestionTopic.topDebtors:
      if (a.ranked.isEmpty) {
        return ur
            ? 'کسی کا ادھار باقی نہیں۔'
            : roman
                ? 'Kisi ka Udhaar baqi nahi.'
                : 'Nobody owes any Udhaar.';
      }
      final list = _rankedList(a.ranked, lang);
      return ur
          ? 'سب سے زیادہ ادھار: $list۔'
          : roman
              ? 'Sabse zyada Udhaar: $list.'
              : 'Most Udhaar: $list.';

    case QuestionTopic.purchases:
      final paid = rs(a.figures['paid'] ?? 0);
      return ur
          ? '$when ${rs(a.paisa)} کا مال خریدا گیا۔ سپلائرز کو $paid دیے۔'
          : roman
              ? '$when ${rs(a.paisa)} ka maal khareeda gaya. '
                  'Suppliers ko $paid diye.'
              : '$when purchases were ${rs(a.paisa)}; '
                  '$paid was paid to suppliers.';

    case QuestionTopic.methodReceived:
      final m = (ur ? _methodsUr : _methodsEn)[q.name] ?? q.name ?? '';
      return ur
          ? '$when $m میں ${rs(a.paisa)} آئے۔'
          : roman
              ? '$when $m mein ${rs(a.paisa)} aaye.'
              : '$when ${rs(a.paisa)} came in by $m.';

    case QuestionTopic.summary:
      final f = a.figures;
      final profit = f['profit'] ?? 0;
      final loss = profit < 0;
      final exp = rs(f['expenses'] ?? 0);
      final given = rs(f['given'] ?? 0);
      final back = rs(f['recovered'] ?? 0);
      final net = rs(profit.abs());
      return ur
          ? '$when: سیل ${rs(a.paisa)} (${a.count} سیل)، خرچہ $exp، '
              'نیا ادھار $given، ادھار واپس $back، '
              '${loss ? 'نقصان' : 'منافع'} $net۔'
          : roman
              ? '$when: sale ${rs(a.paisa)} (${a.count} sale), kharcha $exp, '
                  'naya Udhaar $given, Udhaar wapas $back, '
                  '${loss ? 'nuqsan' : 'munafa'} $net.'
              : '$when: sales ${rs(a.paisa)} (${a.count} '
                  '${a.count == 1 ? 'sale' : 'sales'}), expenses $exp, '
                  'new Udhaar $given, Udhaar paid back $back, '
                  'net ${loss ? 'loss' : 'profit'} $net.';

    case QuestionTopic.help:
      return helpSentence(lang);

    case QuestionTopic.unknown:
      final ex = exampleQuestions(lang);
      return ur
          ? 'میں یہ سوال نہیں سمجھا۔ ایسے پوچھیں: ${ex.join(' ')}'
          : roman
              ? 'Main ye sawal nahi samjha. Aise poochein: ${ex.join(' ')}'
              : "I did not understand. Try: ${ex.join(' ')}";
  }
}

String _rankedList(List<MapEntry<String, int>> ranked, String lang) => [
      for (final e in ranked) '${e.key} ${_money(e.value, lang)}',
    ].join(lang == 'ur' ? '، ' : ', ');

/// A unit in the shop's language ("kg" -> "kilo" / "کلو").
String unitWord(String unit, String lang) => switch (lang) {
      'ur' => _unitsUr[unit] ?? unit,
      'roman_ur' => _unitsRoman[unit] ?? unit,
      _ => unit,
    };

const _categoriesUr = {
  'rent': 'کرایہ',
  'electricity': 'بجلی',
  'transport': 'ٹرانسپورٹ',
  'wages': 'تنخواہ',
  'maintenance': 'مرمت',
};
const _categoriesRoman = {
  'rent': 'kiraye',
  'electricity': 'bijli',
  'transport': 'transport',
  'wages': 'tankhwah',
  'maintenance': 'marammat',
};

/// An expense category in the shop's language ("electricity" -> "bijli").
String categoryWord(String category, String lang) => switch (lang) {
      'ur' => _categoriesUr[category] ?? category,
      'roman_ur' => _categoriesRoman[category] ?? category,
      _ => expenseCategoryLabel(category).toLowerCase(),
    };

/// What Ask can answer ("madad" / "help").
String helpSentence(String lang) => switch (lang) {
      'ur' => 'آپ یہ پوچھ سکتے ہیں: سیل، منافع، خرچہ (بجلی، کرایہ)، '
          'کسی کا ادھار، کل ادھار، سب سے زیادہ ادھار، گلے کا کیش، '
          'ایزی پیسہ / جاز کیش / بینک، سٹاک اور کم چیزیں، '
          'سب سے زیادہ بکنے والی چیزیں، خریداری، سپلائرز، اور دن کا حساب۔ '
          'وقت: آج، کل، پرسوں، اس ہفتے، اس مہینے، پچھلے مہینے، اس سال، '
          '15 دن۔ پرچی کی تصویر بھی پڑھ سکتا ہوں۔',
      'roman_ur' => 'Aap ye pooch sakte hain: sale, munafa, kharcha (bijli, '
          'kiraya), kisi ka Udhaar, kul Udhaar, sabse zyada Udhaar, galle ka '
          'cash, Easypaisa / JazzCash / Bank, stock aur kam cheezen, sabse '
          'zyada bikne wali cheezen, khareedari, suppliers, aur din ka hisaab. '
          'Waqt: aaj, kal, parson, is hafte, is mahine, pichle mahine, is '
          'saal, 15 din. Parchi ki photo bhi parh sakta hoon.',
      _ => 'You can ask about: sales, profit, expenses (electricity, rent), '
          'a customer\'s Udhaar, total Udhaar, who owes the most, cash in '
          'the drawer, Easypaisa / JazzCash / Bank, stock and low stock, '
          'best sellers, purchases, suppliers, and a summary of the day. '
          'Times: today, yesterday, this week, this month, last month, this '
          'year, 15 days. I can also read a photo of a receipt.',
    };

// ---- Follow-up suggestions ----

String _periodAsked(QuestionPeriod p, String lang) => switch ((p, lang)) {
      (QuestionPeriod.yesterday, 'ur') => 'کل',
      (QuestionPeriod.week, 'ur') => 'اس ہفتے',
      (QuestionPeriod.month, 'ur') => 'اس مہینے',
      (QuestionPeriod.lastMonth, 'ur') => 'پچھلے مہینے',
      (QuestionPeriod.year, 'ur') => 'اس سال',
      (_, 'ur') => 'آج',
      (QuestionPeriod.yesterday, 'roman_ur') => 'Kal',
      (QuestionPeriod.week, 'roman_ur') => 'Is hafte',
      (QuestionPeriod.month, 'roman_ur') => 'Is mahine',
      (QuestionPeriod.lastMonth, 'roman_ur') => 'Pichle mahine',
      (QuestionPeriod.year, 'roman_ur') => 'Is saal',
      (_, 'roman_ur') => 'Aaj',
      (QuestionPeriod.yesterday, _) => 'yesterday',
      (QuestionPeriod.week, _) => 'this week',
      (QuestionPeriod.month, _) => 'this month',
      (QuestionPeriod.lastMonth, _) => 'last month',
      (QuestionPeriod.year, _) => 'this year',
      (_, _) => 'today',
    };

/// A question Ask understands, for a suggestion chip; null for topics that
/// need a name.
String? suggestionText(QuestionTopic t, QuestionPeriod period, String lang) {
  final p = _periodAsked(period, lang);
  String pick(String u, String r, String e) =>
      lang == 'ur' ? u : (lang == 'roman_ur' ? r : e);
  return switch (t) {
    QuestionTopic.sales => pick('$p کی سیل؟', '$p ki sale?', 'Sales $p?'),
    QuestionTopic.profit => pick('$p کا منافع؟', '$p ka munafa?', 'Profit $p?'),
    QuestionTopic.expenses =>
      pick('$p کا خرچہ؟', '$p ka kharcha?', 'Expenses $p?'),
    QuestionTopic.topProducts => pick('$p سب سے زیادہ کیا بکا؟',
        '$p sabse zyada kya bika?', 'Top selling $p?'),
    QuestionTopic.summary =>
      pick('$p کا حساب؟', '$p ka hisaab?', 'Summary $p?'),
    QuestionTopic.purchases =>
      pick('$p کتنا مال خریدا؟', '$p kitna maal khareeda?', 'Purchases $p?'),
    QuestionTopic.udhaarRecovered => pick('$p کتنا ادھار واپس ملا؟',
        '$p kitna Udhaar wapas mila?', 'Udhaar paid back $p?'),
    QuestionTopic.totalUdhaar =>
      pick('کل ادھار کتنا ہے؟', 'Kul Udhaar kitna hai?', 'Total Udhaar?'),
    QuestionTopic.topDebtors => pick('سب سے زیادہ ادھار کس پر؟',
        'Sabse zyada Udhaar kis par?', 'Who owes the most Udhaar?'),
    QuestionTopic.lowStock => pick('کون سی چیزیں کم ہیں؟',
        'Kaun si cheezen kam hain?', 'What is low on stock?'),
    QuestionTopic.cash => pick('گلے میں کتنا کیش ہے؟',
        'Galle mein kitna cash hai?', 'Cash in the drawer?'),
    QuestionTopic.totalPayable => pick('سپلائرز کو کتنا دینا ہے؟',
        'Suppliers ko kitna dena hai?', 'How much do we owe suppliers?'),
    _ => null,
  };
}

/// Up to three next questions that fit the one just answered.
List<String> followUps(BusinessQuestion q, String lang) {
  const named = {
    QuestionPeriod.today,
    QuestionPeriod.yesterday,
    QuestionPeriod.week,
    QuestionPeriod.month,
    QuestionPeriod.lastMonth,
    QuestionPeriod.year,
  };
  final p = named.contains(q.period) ? q.period : QuestionPeriod.today;
  final other = switch (q.period) {
    QuestionPeriod.today => QuestionPeriod.yesterday,
    QuestionPeriod.week => QuestionPeriod.month,
    QuestionPeriod.month => QuestionPeriod.lastMonth,
    _ => QuestionPeriod.today,
  };
  final next = switch (q.topic) {
    QuestionTopic.sales => [
        (QuestionTopic.sales, other),
        (QuestionTopic.profit, p),
        (QuestionTopic.topProducts, p),
      ],
    QuestionTopic.profit || QuestionTopic.expenses => [
        (QuestionTopic.summary, p),
        (
          q.topic == QuestionTopic.profit
              ? QuestionTopic.expenses
              : QuestionTopic.profit,
          p
        ),
        (q.topic, other),
      ],
    QuestionTopic.summary => [
        (QuestionTopic.topProducts, p),
        (QuestionTopic.topDebtors, p),
        (QuestionTopic.summary, other),
      ],
    QuestionTopic.customerUdhaar ||
    QuestionTopic.totalUdhaar ||
    QuestionTopic.udhaarGiven ||
    QuestionTopic.udhaarRecovered ||
    QuestionTopic.topDebtors =>
      [
        (QuestionTopic.topDebtors, p),
        (QuestionTopic.udhaarRecovered, p),
        (QuestionTopic.totalUdhaar, p),
      ],
    QuestionTopic.stock ||
    QuestionTopic.lowStock ||
    QuestionTopic.productSales ||
    QuestionTopic.topProducts =>
      [
        (QuestionTopic.lowStock, p),
        (QuestionTopic.topProducts, p),
        (QuestionTopic.purchases, p),
      ],
    QuestionTopic.cash || QuestionTopic.methodReceived => [
        (QuestionTopic.summary, p),
        (QuestionTopic.sales, p),
        (QuestionTopic.expenses, p),
      ],
    QuestionTopic.supplierOwed ||
    QuestionTopic.totalPayable ||
    QuestionTopic.purchases =>
      [
        (QuestionTopic.totalPayable, p),
        (QuestionTopic.purchases, p),
        (QuestionTopic.lowStock, p),
      ],
    QuestionTopic.help || QuestionTopic.unknown => [
        (QuestionTopic.summary, QuestionPeriod.today),
        (QuestionTopic.topDebtors, QuestionPeriod.today),
        (QuestionTopic.lowStock, QuestionPeriod.today),
      ],
  };
  final same = suggestionText(q.topic, q.period, lang);
  final out = <String>[];
  for (final (t, per) in next) {
    final s = suggestionText(t, per, lang);
    if (s != null && s != same && !out.contains(s)) out.add(s);
  }
  return out.take(3).toList();
}
