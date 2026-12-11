// ASKS — AI Business Assistant questions (paper Step 13, Requirement 22
// "AI Business Questions", Screen 12 "ASK ASKS"). On the phone, no
// internet: the question is matched to a topic and period by the keyword
// structure in ask_keywords.dart, the answer is worked out from the shop's
// own records (AssistantService) and said back in the shop's language.
// Pure Dart: flutter test test/step_13_assistant_test.dart test/ask_smart_test.dart
//
// Paper examples: "Aaj kitni sale hui?", "Aslam ka kitna Udhaar hai?",
// "Is mahine ka kharcha kitna hai?".
// INTERPRETATION: besides the paper's three the assistant answers the
// other figures the app keeps (see QuestionTopic), understands follow-ups
// ("aur kal?", "aur Bilal ka?") and several questions in one sentence
// ("aaj ki sale aur kharcha").

import '../../inventory/models/product_model.dart';
import 'ask_keywords.dart';
import 'lexicon.dart';
import 'transaction_parser.dart';

enum QuestionTopic {
  sales,
  customerUdhaar,
  totalUdhaar,
  udhaarGiven,
  udhaarRecovered,
  expenses,
  cash,
  profit,
  stock,
  lowStock,
  supplierOwed,
  totalPayable,
  // Smarter Ask:
  productSales, // "aaj kitni cheeni biki"
  topProducts, // "sabse zyada kya bika"
  topDebtors, // "sabse zyada udhaar kis par hai"
  purchases, // "is mahine kitna maal khareeda"
  methodReceived, // "easypaisa mein kitna aya"
  summary, // "aaj ka hisaab"
  help, // "madad"
  unknown,
}

enum QuestionPeriod {
  today,
  yesterday,
  dayBefore,
  week,
  month,
  lastMonth,
  year,
  lastYear,

  /// The last [BusinessQuestion.days] days (today included).
  days,
}

class BusinessQuestion {
  final QuestionTopic topic;
  final QuestionPeriod period;

  /// Customer / supplier / product name as the shop wrote it; a method
  /// code (easypaisa | jazzcash | bank) for methodReceived; an expense
  /// category code (rent | electricity | ...) for expenses, or null.
  final String? name;

  /// For QuestionPeriod.days.
  final int days;

  const BusinessQuestion(this.topic, this.period, {this.name, this.days = 0});

  @override
  bool operator ==(Object other) =>
      other is BusinessQuestion &&
      other.topic == topic &&
      other.period == period &&
      other.name == name &&
      other.days == days;

  @override
  int get hashCode => Object.hash(topic, period, name, days);

  @override
  String toString() => 'BusinessQuestion($topic, $period, $name'
      '${period == QuestionPeriod.days ? ', $days days' : ''})';
}

// Period words, Roman Urdu / English / Urdu script (lower case).
const _today = {'aaj', 'aj', 'today', 'abhi', 'now', 'آج', 'ابھی'};
const _yesterday = {'kal', 'kl', 'yesterday', 'کل'};
const _dayBefore = {'parson', 'parso', 'parsoon', 'پرسوں', 'پرسو'};
const _week = {
  'hafta', 'hafte', 'haftay', 'hafty', 'week', 'weekly', 'ہفتہ', 'ہفتے', //
};
const _month = {
  'mahina', 'mahine', 'mahiney', 'mahinay', 'maheena', 'maheene', 'month',
  'monthly', 'مہینہ', 'مہینے', //
};
const _year = {'saal', 'sal', 'year', 'yearly', 'baras', 'سال'};
const _last = {
  'pichle', 'pichla', 'pichhle', 'pichley', 'pichly', 'last', 'previous',
  'guzishta', 'گزشتہ', 'پچھلے', 'پچھلا', //
};
const _dayWords = {'din', 'days', 'day', 'دن'};

/// Words that start a follow-up: "aur kal?", "what about Bilal?".
const _followUpWords = {'aur', 'and', 'or', 'phir', 'اور', 'what', 'about'};

class BusinessQuestionParser {
  BusinessQuestionParser({
    List<String> customerNames = const [],
    List<String> supplierNames = const [],
    List<Product> products = const [],
  })  : _customers = _longestFirst(customerNames),
        _suppliers = _longestFirst(supplierNames),
        _products = products,
        _productNames = _longestFirst([for (final p in products) p.name]);

  final List<String> _customers;
  final List<String> _suppliers;
  final List<Product> _products;
  final List<String> _productNames;
  final _matcher = ConceptMatcher();

  static List<String> _longestFirst(List<String> names) =>
      [...names]..sort((a, b) => b.length.compareTo(a.length));

  /// The first of [names] whose words appear together in [t]. Exact words
  /// first; then one slip per long word ("aslum" for "Aslam"), but never
  /// on a word Ask already knows ("kamai" is not "Kamal").
  String? _find(List<String> t, List<String> names) {
    for (final fuzzy in [false, true]) {
      for (final name in names) {
        final words = name.trim().toLowerCase().split(RegExp(r'\s+'));
        for (var i = 0; i + words.length <= t.length; i++) {
          var match = true;
          for (var k = 0; k < words.length && match; k++) {
            final tok = t[i + k];
            if (tok == words[k]) continue;
            if (!fuzzy ||
                words[k].length < 5 ||
                _matcher.conceptsOf(tok).isNotEmpty ||
                !(normalizeWord(tok) == normalizeWord(words[k]) ||
                    editDistance(normalizeWord(tok), normalizeWord(words[k]),
                            max: 1) <=
                        1)) {
              match = false;
            }
          }
          if (match) return name;
        }
      }
    }
    return null;
  }

  /// A product named in [t] by the shop's own name or a common word for it
  /// ("cheeni" finds the shop's "Sugar"). A common item the shop does not
  /// keep comes back with its usual name, so the answer can say "not found".
  String? _product(List<String> t) {
    final own = _find(t, _productNames);
    if (own != null) return own;
    for (final entry in productWords.entries) {
      if (!entry.value.any(t.contains)) continue;
      for (final p in _products) {
        final pn = p.name.toLowerCase();
        if (pn == entry.key.toLowerCase() || entry.value.contains(pn)) {
          return p.name;
        }
      }
      return entry.key;
    }
    return null;
  }

  /// easypaisa | jazzcash | bank named in [t] (cash has its own topic).
  static String? _method(List<String> t) {
    for (final w in t) {
      final m = methodWords[w];
      if (m == 'easypaisa' || m == 'jazzcash' || m == 'bank') return m;
    }
    return null;
  }

  /// An expense category named in [t] ("bijli" -> electricity).
  static String? _category(List<String> t) {
    for (final w in t) {
      final c = expenseWords[w];
      if (c != null && c != 'other') return c;
    }
    return null;
  }

  static bool _any(List<String> t, Set<String> words) => t.any(words.contains);

  /// (period, days, said?) — "said" is false when the question named no
  /// time at all (then it is today, or the previous question's period).
  static (QuestionPeriod, int, bool) _period(List<String> t) {
    final last = _any(t, _last);
    if (_any(t, _month)) {
      return (last ? QuestionPeriod.lastMonth : QuestionPeriod.month, 0, true);
    }
    if (_any(t, _year)) {
      return (last ? QuestionPeriod.lastYear : QuestionPeriod.year, 0, true);
    }
    if (_any(t, _week)) return (QuestionPeriod.week, 0, true);
    // "15 din", "pandrah din", "last 10 days".
    for (var i = 1; i < t.length; i++) {
      if (!_dayWords.contains(t[i])) continue;
      final n = int.tryParse(t[i - 1]) ?? numberWords[t[i - 1]]?.round();
      if (n == null || n < 1) continue;
      if (n == 1) return (QuestionPeriod.today, 0, true);
      if (n == 7) return (QuestionPeriod.week, 0, true);
      return (QuestionPeriod.days, n > 366 ? 366 : n, true);
    }
    if (_any(t, _dayBefore)) return (QuestionPeriod.dayBefore, 0, true);
    if (_any(t, _yesterday)) return (QuestionPeriod.yesterday, 0, true);
    if (_any(t, _today)) return (QuestionPeriod.today, 0, true);
    return (QuestionPeriod.today, 0, false);
  }

  /// What kind of shop name a topic is about.
  static String? _nameKind(QuestionTopic t) => switch (t) {
        QuestionTopic.customerUdhaar => 'customer',
        QuestionTopic.supplierOwed => 'supplier',
        QuestionTopic.stock || QuestionTopic.productSales => 'product',
        QuestionTopic.methodReceived => 'method',
        QuestionTopic.expenses => 'category',
        _ => null,
      };

  static List<String> _tokens(String text) =>
      // Urdu "؟" is not a sentence break for the transaction tokenizer.
      TransactionParser.tokenize(text.replaceAll('؟', ' '));

  /// One question. [previous] is the question asked just before, so a
  /// follow-up like "aur kal?" or "aur Bilal ka?" is understood.
  BusinessQuestion parse(String text, {BusinessQuestion? previous}) =>
      _parse(_tokens(text), previous: previous);

  /// Every question in [text]: "aaj ki sale aur kharcha" is two. Each part
  /// takes the time said before it ("is mahine ki sale aur kharcha" — the
  /// expenses are for this month too).
  List<BusinessQuestion> parseAll(String text, {BusinessQuestion? previous}) {
    final t = _tokens(text);
    final whole = _parse(t, previous: previous);
    final parts = <List<String>>[[]];
    for (final w in t) {
      if (w == ',' || separatorWords.contains(w)) {
        parts.add([]);
      } else {
        parts.last.add(w);
      }
    }
    final found = <BusinessQuestion>[];
    BusinessQuestion? carry = previous;
    var first = true;
    for (final p in parts.where((p) => p.isNotEmpty)) {
      final q = _parse(p, previous: carry, carryPeriod: !first);
      first = false;
      if (q.topic == QuestionTopic.unknown) continue;
      if (!found.contains(q)) found.add(q);
      carry = q;
    }
    return found.length >= 2 ? found : [whole];
  }

  BusinessQuestion _parse(List<String> t,
      {BusinessQuestion? previous, bool carryPeriod = false}) {
    var (period, days, said) = _period(t);
    final followUp = t.isNotEmpty && _followUpWords.contains(t.first);
    if (!said && previous != null && (carryPeriod || followUp)) {
      period = previous.period;
      days = previous.days;
    }
    BusinessQuestion q(QuestionTopic topic, {String? name}) =>
        BusinessQuestion(topic, period, name: name, days: days);

    final names = <String, String>{
      if (_find(t, _customers) case final c?) 'customer': c,
      if (_find(t, _suppliers) case final s?) 'supplier': s,
      if (_product(t) case final p?) 'product': p,
      if (_method(t) case final m?) 'method': m,
      if (_category(t) case final c?) 'category': c,
    };
    final concepts = _matcher.find(t);

    // A follow-up with only a new name or a new time keeps the topic:
    // "aaj kitni cheeni biki" -> "aur chawal?" is chawal sold today.
    final prev = previous?.topic;
    if (prev != null &&
        prev != QuestionTopic.unknown &&
        prev != QuestionTopic.help &&
        concepts.isEmpty) {
      final kind = _nameKind(prev);
      if (kind != null && names[kind] != null) {
        return q(prev, name: names[kind]);
      }
      if (names.isEmpty && (said || followUp)) {
        return q(prev, name: previous!.name);
      }
    }

    final rule = bestRule(concepts, names.keys.toSet());
    if (rule == null) return q(QuestionTopic.unknown);
    return q(rule.topic, name: rule.needs == null ? null : names[rule.needs]);
  }
}
