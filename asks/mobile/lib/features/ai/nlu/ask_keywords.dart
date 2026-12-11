// ASKS — Keyword structure behind ASK ASKS (Screen 12). Pure Dart.
//
// How a question is understood:
//   1. Every word of the question is checked against the CONCEPTS below
//      (sales, udhaar, expense, top, ...). Spelling slips are forgiven:
//      doubled letters do not count ("udhaar" = "udhar") and a long word
//      may have one letter wrong ("kharchaa", "munaffa", "recoverd").
//   2. Every INTENT RULE whose required concepts (and name, if it needs
//      one) are all there gets a score: 2 per required concept, 3 for a
//      name, plus its bonus words. The highest score wins; on a tie the
//      rule higher in the list wins.
//
// To teach Ask a new word, add it to a concept. To teach it a new kind of
// question, add a QuestionTopic, a rule here, and its answer.

import 'business_question.dart' show QuestionTopic;

/// Concept -> the words that mean it (lower case; Roman Urdu, English,
/// Urdu script).
const askConcepts = <String, Set<String>>{
  'sales': {
    'sale', 'sales', 'sell', 'sold', 'selling', 'bikri', 'becha', 'bechi',
    'beche', 'bechay', 'bika', 'biki', 'bike', 'bikay', 'farokht', 'kamai',
    'kamayi', 'kamaya', 'income', 'revenue', 'dhanda', //
    'سیل', 'فروخت', 'بکری', 'بکا', 'بکی', 'کمائی',
  },
  'expense': {
    'kharcha', 'kharchay', 'kharche', 'kharch', 'kharchey', 'expense',
    'expenses', 'spent', 'spend', 'spending', 'bill', 'bills', //
    'خرچہ', 'خرچے', 'خرچ', 'بل',
  },
  'profit': {
    'munafa', 'munafah', 'profit', 'profits', 'faida', 'faidah', 'fayda',
    'bachat', 'nuqsan', 'nuksan', 'loss', 'margin', 'earning', 'earnings', //
    'منافع', 'فائدہ', 'نقصان', 'بچت',
  },
  'udhaar': {
    'udhaar', 'udhar', 'udaar', 'credit', 'baqi', 'baaki', 'baki', 'qarz',
    'owe', 'owes', 'owed', 'owing', 'balance', 'khata', 'khate', 'due',
    'dues', 'receivable', 'receivables', //
    'ادھار', 'ادہار', 'باقی', 'قرض', 'کھاتہ',
  },
  'recovered': {
    'wapas', 'wapis', 'waapas', 'recover', 'recovered', 'recovery', 'wasool',
    'wasol', 'wusool', 'wasooli', 'mila', 'mile', 'returned', 'paid', 'jama',
    'ada', 'collected', 'collection', //
    'وصول', 'واپس', 'جمع', 'ادا', 'ملا', 'ملے',
  },
  'given': {
    'diya', 'diye', 'di', 'gave', 'given', 'naya', 'new', 'nayi', //
    'دیا', 'دیے', 'نیا',
  },
  'cash': {
    'cash', 'naqad', 'naqd', 'nakad', 'galla', 'gallay', 'galle', 'drawer',
    'paisay',
    'paise', //
    'کیش', 'نقد', 'گلہ', 'گلے', 'پیسے',
  },
  'stock': {
    'stock', 'maal', 'mal', 'bacha', 'bachi', 'bache', 'pada', 'padi',
    'left', 'remaining', 'inventory', //
    'سٹاک', 'اسٹاک', 'مال', 'بچا', 'بچی',
  },
  'low': {
    'kam', 'low', 'khatam', 'khtm', 'short', 'finish', 'finished', 'reorder',
    'mangwana', 'mangwani', //
    'کم', 'ختم',
  },
  'items': {
    'cheezen', 'cheez', 'cheezein', 'chezen', 'items', 'item', 'products',
    'product', 'saman', 'samaan', //
    'چیزیں', 'چیز', 'سامان',
  },
  'supplier': {
    'supplier', 'suppliers', 'sapplier', 'wholesaler', 'wholesale', 'dealer',
    'beopari', 'vendor', 'payable', 'payables', //
    'سپلائر', 'سپلائرز', 'ڈیلر',
  },
  'purchase': {
    'khareeda', 'khareedi', 'khareed', 'kharida', 'kharidi', 'khareedari',
    'purchase', 'purchases', 'purchased', 'bought', 'buying', //
    'خریدا', 'خریدی', 'خرید', 'خریداری',
  },
  'top': {
    'sabse', 'sabsay', 'zyada', 'ziada', 'zyadah', 'most', 'top', 'best',
    'highest', 'biggest', 'largest', 'max', //
    'زیادہ', 'سبسے',
  },
  'summary': {
    'hisaab', 'hisab', 'summary', 'report', 'overview', 'khulasa', 'halat',
    'performance', 'business', 'karobar', //
    'حساب', 'خلاصہ', 'رپورٹ', 'کاروبار',
  },
  'help': {
    'help', 'madad', 'commands', 'sawalat', 'features', //
    'مدد',
  },
  'method': {
    'easypaisa', 'easy', 'jazzcash', 'jazz', 'bank', 'online', 'digital',
    'transfer', //
    'ایزی', 'جاز', 'بینک',
  },
};

/// One kind of question and what it needs.
class IntentRule {
  final QuestionTopic topic;

  /// Concepts that must all be in the question.
  final List<String> all;

  /// Words that make this rule more likely (concept -> extra score).
  final Map<String, int> bonus;

  /// Concepts that rule this one out.
  final List<String> none;

  /// A shop name the question must contain: 'customer' | 'supplier' |
  /// 'product' | 'method' | 'category'.
  final String? needs;

  const IntentRule(this.topic,
      {this.all = const [],
      this.bonus = const {},
      this.none = const [],
      this.needs});
}

/// In priority order (a tie goes to the rule higher up).
const askRules = <IntentRule>[
  IntentRule(QuestionTopic.help, all: ['help']),
  IntentRule(QuestionTopic.topDebtors, all: ['top', 'udhaar']),
  IntentRule(QuestionTopic.topProducts,
      all: ['top', 'sales'], bonus: {'items': 1}),
  IntentRule(QuestionTopic.customerUdhaar,
      needs: 'customer', bonus: {'udhaar': 2}, none: ['sales', 'top']),
  IntentRule(QuestionTopic.supplierOwed,
      needs: 'supplier', bonus: {'udhaar': 1}),
  IntentRule(QuestionTopic.summary, all: ['summary']),
  IntentRule(QuestionTopic.profit, all: ['profit']),
  IntentRule(QuestionTopic.expenses,
      needs: 'category', bonus: {'expense': 2}, none: ['sales']),
  IntentRule(QuestionTopic.expenses, all: ['expense']),
  IntentRule(QuestionTopic.purchases,
      all: ['purchase'], bonus: {'supplier': 1}),
  IntentRule(QuestionTopic.totalPayable, all: ['supplier']),
  IntentRule(QuestionTopic.udhaarRecovered, all: ['udhaar', 'recovered']),
  IntentRule(QuestionTopic.udhaarGiven, all: ['udhaar', 'given']),
  IntentRule(QuestionTopic.udhaarGiven, all: ['udhaar', 'sales']),
  IntentRule(QuestionTopic.totalUdhaar, all: ['udhaar']),
  IntentRule(QuestionTopic.methodReceived,
      needs: 'method', none: ['sales', 'udhaar'], bonus: {'recovered': 1}),
  IntentRule(QuestionTopic.productSales,
      needs: 'product', all: ['sales'], bonus: {'items': 1}),
  IntentRule(QuestionTopic.sales, all: ['sales']),
  IntentRule(QuestionTopic.cash, all: ['cash']),
  IntentRule(QuestionTopic.stock, needs: 'product', bonus: {'stock': 1}),
  IntentRule(QuestionTopic.lowStock, all: ['low', 'items']),
  IntentRule(QuestionTopic.lowStock, all: ['low', 'stock']),
  IntentRule(QuestionTopic.lowStock, all: ['stock']),
];

// ---- Forgiving word match ----

final _latin = RegExp(r'^[a-z0-9]+$');

/// "udhaar" -> "udhar", "cheeni" -> "cheni": doubled letters do not count.
String normalizeWord(String w) {
  final s = w.toLowerCase();
  if (!_latin.hasMatch(s)) return s;
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i == 0 || s[i] != s[i - 1]) b.write(s[i]);
  }
  return b.toString();
}

/// Levenshtein distance, stopping early once it is above [max].
int editDistance(String a, String b, {int max = 2}) {
  if ((a.length - b.length).abs() > max) return max + 1;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0);
    cur[0] = i;
    var best = cur[0];
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost]
          .reduce((x, y) => x < y ? x : y);
      if (cur[j] < best) best = cur[j];
    }
    if (best > max) return max + 1;
    prev = cur;
  }
  return prev[b.length];
}

/// Same word, allowing doubled letters, and one slip in a long word (6+
/// letters; short words differ by one letter too often: bachi / bechi).
bool sameWord(String token, String word) {
  if (token == word) return true;
  final a = normalizeWord(token);
  final b = normalizeWord(word);
  if (a == b) return true;
  if (a.length < 6 || b.length < 6) return false;
  if (!_latin.hasMatch(a) || !_latin.hasMatch(b)) return false;
  return editDistance(a, b, max: 1) <= 1;
}

/// Finds concepts in a tokenized question; exact words first, then the
/// forgiving match.
class ConceptMatcher {
  ConceptMatcher([Map<String, Set<String>> concepts = askConcepts])
      : _concepts = concepts,
        _exact = {
          for (final e in concepts.entries)
            for (final w in e.value) normalizeWord(w): e.key,
        };

  final Map<String, Set<String>> _concepts;

  /// Normalized word -> concept (the first concept listing it).
  final Map<String, String> _exact;

  /// Concept -> how many words of [tokens] mean it.
  Map<String, int> find(List<String> tokens) {
    final found = <String, int>{};
    for (final t in tokens) {
      if (t == ',') continue;
      for (final c in conceptsOf(t)) {
        found[c] = (found[c] ?? 0) + 1;
      }
    }
    return found;
  }

  /// Every concept [token] belongs to ("cash" is both cash and a method).
  Set<String> conceptsOf(String token) {
    final n = normalizeWord(token);
    final hits = <String>{};
    for (final e in _concepts.entries) {
      if (e.value.contains(token) ||
          e.value.any((w) => normalizeWord(w) == n)) {
        hits.add(e.key);
      }
    }
    if (hits.isNotEmpty || _exact.containsKey(n)) return hits;
    if (n.length < 6) return hits;
    for (final e in _concepts.entries) {
      if (e.value.any((w) => sameWord(token, w))) hits.add(e.key);
    }
    return hits;
  }
}

/// The best rule for the found [concepts] and names; null when none fits.
IntentRule? bestRule(Map<String, int> concepts, Set<String> names) {
  IntentRule? best;
  var bestScore = 0;
  for (final r in askRules) {
    if (!r.all.every(concepts.containsKey)) continue;
    if (r.none.any(concepts.containsKey)) continue;
    if (r.needs != null && !names.contains(r.needs)) continue;
    var score = 2 * r.all.length + (r.needs != null ? 3 : 0);
    for (final b in r.bonus.entries) {
      if (concepts.containsKey(b.key)) score += b.value;
    }
    if (score > bestScore) {
      best = r;
      bestScore = score;
    }
  }
  return best;
}
