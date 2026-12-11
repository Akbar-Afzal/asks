// ASKS — On-device text understanding (NLU), paper Step 7
// Turns the text from voice (STT) or a photo (OCR) into a transaction:
// "Aslam ko teen kilo cheeni udhaar di"
//   -> sale, customer Aslam, Sugar 3 kg (shop price), payment Udhaar.
//
// Rule-based, no internet, no data leaves the phone. It only understands
// the words in lexicon.dart; anything it is unsure of goes into
// ParsedEntry.notes for the shopkeeper. It never saves anything.

import 'name_match.dart';
import '../../inventory/models/product_model.dart';
import '../models/parsed_entry.dart';
import 'lexicon.dart';

const _appUnits = {'kg', 'bottle', 'pack', 'piece'};

/// A number phrase in the text: "390", "teen", "paanch sau" = 500.
class _Num {
  final double value;
  final int start;
  final int end;
  final bool currency;
  final String? unit;
  final double factor;

  /// A rate, not a total: "140 rupay kilo", "140 ka kilo", "140 per kg".
  final bool perUnit;
  bool used = false;

  _Num(this.value, this.start, this.end,
      {required this.currency,
      this.unit,
      this.factor = 1,
      this.perUnit = false});

  int get paisa => (value * 100).round();
}

/// A product word in the text, matched to a shop product or the lexicon.
class _Hit {
  final int index;
  final String name;
  final Product? product;
  const _Hit(this.index, this.name, this.product);
}

class TransactionParser {
  /// Names from the shop's Khata and the shop's products, so spoken names
  /// map to existing records ("cheeni" -> the shop's "Sugar").
  TransactionParser({
    required List<String> customerNames,
    required List<Product> products,
  }) : _customers = [...customerNames]
          ..sort((a, b) => b.length.compareTo(a.length)) {
    for (final p in products) {
      final key = p.name.trim().toLowerCase();
      if (key.contains(' ')) {
        _multiWordProducts[key.split(RegExp(r'\s+'))] = p;
        continue;
      }
      _productIndex[key] = p;
      // A product named with a lexicon word gets all its other words too.
      for (final words in productWords.values) {
        if (words.contains(key)) {
          for (final w in words) {
            _productIndex.putIfAbsent(w, () => p);
          }
        }
      }
    }
  }

  final List<String> _customers;
  final _productIndex = <String, Product>{};
  final _multiWordProducts = <List<String>, Product>{};

  ParsedEntry parse(String text) {
    final toks = tokenize(text);
    if (toks.where((t) => t != ',').isEmpty) {
      return ParsedEntry(
        kind: EntryKind.unknown,
        sourceText: text,
        notes: const ['Nothing was heard or read.'],
      );
    }
    final seg = _segments(toks);
    final nums = _numbers(toks);
    final hits = _productHits(toks);
    final methods = <(int, String)>[
      for (var i = 0; i < toks.length; i++)
        if (methodWords[toks[i]] != null) (i, methodWords[toks[i]]!),
    ];
    final notes = <String>[];

    final split = _split(toks, nums, methods);
    final items = _items(toks, seg, nums, hits, notes);
    final amount = _amount(toks, nums);
    final (customer, role) = _customer(toks);
    final knownCustomer = customer != null &&
        _customers.any((c) => c.toLowerCase() == customer.toLowerCase());

    final distinctMethods = {for (final m in methods) m.$2};
    final method = distinctMethods.length == 1 ? distinctMethods.first : null;
    final expense = _expenseCategory(toks);
    final payVerb = toks.any(paymentVerbs.contains);

    if (items.isNotEmpty) {
      return _sale(
          text, customer, knownCustomer, items, amount, method, split, notes);
    }
    if (expense != null && amount != null) {
      return ParsedEntry(
        kind: EntryKind.expense,
        sourceText: text,
        amountPaisa: amount,
        expenseCategory: expense,
        notes: notes,
      );
    }
    if (customer != null && amount != null && (role == 'payer' || payVerb)) {
      var payMethod = method;
      if (payMethod == null || payMethod == 'udhaar') {
        payMethod = 'cash';
        notes.add('Method not said: Cash chosen.');
      }
      if (!knownCustomer) notes.add('$customer is not in the Khata.');
      return ParsedEntry(
        kind: EntryKind.payment,
        sourceText: text,
        customerName: customer,
        customerKnown: knownCustomer,
        amountPaisa: amount,
        method: payMethod,
        notes: notes,
      );
    }
    if ((amount != null || split.isNotEmpty) &&
        (method == 'udhaar' || role == 'receiver' || split.isNotEmpty)) {
      notes.add('No item was said: please add the items.');
      return _sale(
          text, customer, knownCustomer, items, amount, method, split, notes);
    }
    return ParsedEntry(
      kind: EntryKind.unknown,
      sourceText: text,
      customerName: customer,
      customerKnown: knownCustomer,
      amountPaisa: amount,
      notes: const ['Could not tell if this is a sale, payment or expense.'],
    );
  }

  ParsedEntry _sale(
    String text,
    String? customer,
    bool knownCustomer,
    List<ParsedItem> items,
    int? amount,
    String? method,
    Map<String, int> split,
    List<String> notes,
  ) {
    final entry = ParsedEntry(
      kind: EntryKind.sale,
      sourceText: text,
      customerName: customer,
      customerKnown: knownCustomer,
      items: items,
      amountPaisa: amount,
      method: split.isEmpty ? method : null,
      split: split,
      notes: notes,
    );
    final itemsTotal = entry.itemsTotalPaisa;
    if (amount != null && itemsTotal != null && amount != itemsTotal) {
      notes.add('Said total ${amount ~/ 100} but items add up to '
          '${itemsTotal ~/ 100}.');
    }
    final usesUdhaar = entry.method == 'udhaar' || (split['udhaar'] ?? 0) > 0;
    if (usesUdhaar && customer == null) {
      notes.add('Udhaar needs a customer name.');
    } else if (customer != null && !knownCustomer) {
      notes.add('$customer is new: will be added to the Khata on save.');
    }
    if (entry.method == null && split.isEmpty) {
      notes.add('Payment method not said.');
    }
    return entry;
  }

  // ---------------------------------------------------------------------
  // Text -> tokens

  /// Lower case words; "," marks a break between parts of the sentence.
  static List<String> tokenize(String text) {
    var s = text.toLowerCase();
    const urduDigits = '۰۱۲۳۴۵۶۷۸۹';
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    for (var d = 0; d < 10; d++) {
      s = s.replaceAll(urduDigits[d], '$d').replaceAll(arabicDigits[d], '$d');
    }
    // "1,000" -> "1000" (twice for "1,000,000")
    for (var k = 0; k < 2; k++) {
      s = s.replaceAllMapped(RegExp(r'(\d),(\d{3})'), (m) => '${m[1]}${m[2]}');
    }
    s = s
        .replaceAll('easy paisa', 'easypaisa')
        .replaceAll('jazz cash', 'jazzcash')
        .replaceAll('ایزی پیسہ', 'ایزی')
        .replaceAll('جاز کیش', 'جاز')
        .replaceAll(RegExp(r'\brs\.'), 'rs ');
    // "3kg" -> "3 kg", "rs390" -> "rs 390"
    s = s
        .replaceAllMapped(RegExp(r'(\d)([^\d\s.,])'), (m) => '${m[1]} ${m[2]}')
        .replaceAllMapped(RegExp(r'([^\d\s.,])(\d)'), (m) => '${m[1]} ${m[2]}');
    // Sentence breaks become ","; a "." inside a number stays.
    s = s
        .replaceAll(RegExp(r'[\n;،۔|!?]'), ' , ')
        .replaceAll(RegExp(r'(?<!\d)\.|\.(?!\d)'), ' , ')
        .replaceAll(',', ' , ')
        .replaceAll(RegExp(r'[^a-z0-9\s,.؀-ۿ]'), ' ');
    return s.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  }

  List<int> _segments(List<String> toks) {
    final seg = <int>[];
    var id = 0;
    for (final t in toks) {
      if (t == ',' || separatorWords.contains(t)) id++;
      seg.add(id);
    }
    return seg;
  }

  double? _numValue(List<String> t, int i) {
    final w = t[i];
    final digits = double.tryParse(w);
    if (digits != null) return digits;
    if (w == 'do' || w == 'دو') {
      // "de do" / "kar do" = "give" / "do it", not 2.
      final prev = i > 0 ? t[i - 1] : '';
      if (const {'de', 'kar', 'likh', 'دے', 'کر', 'لکھ'}.contains(prev) ||
          i == t.length - 1) {
        return null;
      }
    }
    return numberWords[w];
  }

  List<_Num> _numbers(List<String> t) {
    final out = <_Num>[];
    var i = 0;
    while (i < t.length) {
      if (_numValue(t, i) == null) {
        i++;
        continue;
      }
      final start = i;
      double total = 0, current = 0;
      var prevPlain = false;
      var j = i;
      while (j < t.length) {
        final v = _numValue(t, j);
        if (v == null) break;
        final multiplier = v == 100 || v == 1000;
        final isDigits = double.tryParse(t[j]) != null;
        if (j > start && !multiplier && (isDigits || prevPlain)) break;
        if (v == 100) {
          current = (current == 0 ? 1 : current) * 100;
        } else if (v == 1000) {
          total += (current == 0 ? 1 : current) * 1000;
          current = 0;
        } else {
          current += v;
        }
        prevPlain = !multiplier;
        j++;
      }
      final end = j - 1;
      final before = start > 0 ? t[start - 1] : '';
      final after = end + 1 < t.length ? t[end + 1] : '';
      final unit = unitWords[after];
      out.add(_Num(
        total + current,
        start,
        end,
        currency:
            currencyWords.contains(before) || currencyWords.contains(after),
        unit: unit?.$1,
        factor: unit?.$2 ?? 1,
        perUnit: unit == null && _isRate(t, end),
      ));
      i = j;
    }
    return out;
  }

  /// After the number at [end]: a currency word and / or "ka / ki / per /
  /// fi / har", then a unit ("140 rupay kilo", "140 ka kilo", "140 per kg",
  /// "140 روپے فی کلو"). A bare "140 kilo" is a quantity, not a rate.
  static bool _isRate(List<String> t, int end) {
    var j = end + 1;
    var linked = false;
    if (j < t.length && currencyWords.contains(t[j])) {
      j++;
      linked = true;
    }
    if (j < t.length && rateWords.contains(t[j])) {
      j++;
      linked = true;
    }
    return linked && j < t.length && unitWords.containsKey(t[j]);
  }

  List<_Hit> _productHits(List<String> t) {
    final hits = <_Hit>[];
    final taken = <int>{};
    _multiWordProducts.forEach((words, p) {
      for (var i = 0; i + words.length <= t.length; i++) {
        var match = true;
        for (var k = 0; k < words.length; k++) {
          if (t[i + k] != words[k]) match = false;
        }
        if (match && !taken.contains(i)) {
          hits.add(_Hit(i, p.name, p));
          for (var k = 0; k < words.length; k++) {
            taken.add(i + k);
          }
        }
      }
    });
    for (var i = 0; i < t.length; i++) {
      if (taken.contains(i)) continue;
      final p = _productIndex[t[i]];
      if (p != null) {
        hits.add(_Hit(i, p.name, p));
        continue;
      }
      for (final e in productWords.entries) {
        if (e.value.contains(t[i])) {
          hits.add(_Hit(i, e.key, null));
          break;
        }
      }
    }
    hits.sort((a, b) => a.index.compareTo(b.index));
    return hits;
  }

  // ---------------------------------------------------------------------
  // Tokens -> transaction parts

  /// "cash 400 easypaisa 300 udhaar 300" (or "400 cash ...") -> split.
  /// Only when two or more methods each have an amount next to them.
  Map<String, int> _split(
      List<String> t, List<_Num> nums, List<(int, String)> methods) {
    _Num? at(int start) {
      for (final n in nums) {
        if (n.start == start && !n.used && n.unit == null) return n;
      }
      return null;
    }

    _Num? endingAt(int end) {
      for (final n in nums) {
        if (n.end == end && !n.used && n.unit == null) return n;
      }
      return null;
    }

    _Num? after(int i) {
      if (i + 1 < t.length && currencyWords.contains(t[i + 1])) {
        return at(i + 2);
      }
      return at(i + 1);
    }

    _Num? before(int i) {
      if (i - 1 >= 0 && currencyWords.contains(t[i - 1])) {
        return endingAt(i - 2);
      }
      return endingAt(i - 1);
    }

    final withAmount = methods
        .where((m) => after(m.$1) != null || before(m.$1) != null)
        .toList();
    if (withAmount.length < 2) return const {};

    // Which side are the amounts on? Decided by the first method; when it
    // has numbers on both sides, by the last one.
    final first = withAmount.first.$1;
    final last = withAmount.last.$1;
    bool useAfter;
    if (after(first) != null && before(first) == null) {
      useAfter = true;
    } else if (before(first) != null && after(first) == null) {
      useAfter = false;
    } else {
      useAfter = after(last) != null;
    }

    final split = <String, int>{};
    for (final m in withAmount) {
      final n = useAfter ? after(m.$1) : before(m.$1);
      if (n == null) continue;
      n.used = true;
      split[m.$2] = (split[m.$2] ?? 0) + n.paisa;
    }
    return split;
  }

  List<ParsedItem> _items(List<String> t, List<int> seg, List<_Num> nums,
      List<_Hit> hits, List<String> notes) {
    final qty = <int, _Num>{};
    final line = <int, _Num>{};

    (int, int) window(int h) {
      final s = seg[hits[h].index];
      var from = 0, to = t.length - 1;
      while (from < t.length && seg[from] != s) {
        from++;
      }
      while (to >= 0 && seg[to] != s) {
        to--;
      }
      if (h > 0 && seg[hits[h - 1].index] == s) from = hits[h - 1].index + 1;
      if (h + 1 < hits.length && seg[hits[h + 1].index] == s) {
        to = hits[h + 1].index - 1;
      }
      return (from, to);
    }

    _Num? rightBefore(int i) {
      for (final n in nums) {
        if (n.used || n.currency || n.perUnit) continue;
        final end = n.unit != null ? n.end + 1 : n.end;
        if (end == i - 1 && seg[n.start] == seg[i]) return n;
      }
      return null;
    }

    // Pass 1: number right before the product ("teen kilo cheeni") — only
    // when the first item is said that way, else "cheeni 3 kilo tel"
    // would give cheeni's 3 kilo to tel.
    if (hits.isNotEmpty && rightBefore(hits.first.index) != null) {
      for (var h = 0; h < hits.length; h++) {
        final n = rightBefore(hits[h].index);
        if (n != null) qty[h] = n..used = true;
      }
    }
    // Pass 2: quantity after the product ("cheeni 3 kilo", "Oil 1 610").
    for (var h = 0; h < hits.length; h++) {
      if (qty.containsKey(h)) continue;
      final (_, to) = window(h);
      final i = hits[h].index;
      for (final n in nums) {
        if (n.used || n.currency || n.perUnit || n.start <= i || n.start > to) {
          continue;
        }
        if (n.unit != null || n.value <= 50) qty[h] = n..used = true;
        break;
      }
    }
    // Pass 3: the line's money ("cheeni 3 kilo 390 rupay").
    for (var h = 0; h < hits.length; h++) {
      final (from, to) = window(h);
      for (final n in nums) {
        if (n.used || n.unit != null || n.start < from || n.start > to) {
          continue;
        }
        if (_isTotal(t, n)) continue;
        line[h] = n..used = true;
        break;
      }
    }

    final items = <ParsedItem>[];
    for (var h = 0; h < hits.length; h++) {
      final hit = hits[h];
      final q = qty[h];
      final quantity = q == null ? 1.0 : q.value * q.factor;
      var unit = q?.unit ?? hit.product?.unit ?? 'piece';
      if (!_appUnits.contains(unit)) unit = 'piece';

      int? price;
      final spoken = line[h];
      if (spoken != null && quantity > 0) {
        // "140 rupay kilo" is the rate; "700 rupay" is the line's total.
        price =
            spoken.perUnit ? spoken.paisa : (spoken.paisa / quantity).round();
        final shop = hit.product?.pricePaisa;
        if (shop != null && shop > 0 && shop != price) {
          notes.add('${hit.name}: said price differs from the shop price.');
        }
      } else if (hit.product != null && hit.product!.pricePaisa > 0) {
        price = hit.product!.pricePaisa;
      }
      items.add(ParsedItem(
        name: hit.name,
        productId: hit.product?.id,
        quantity: double.parse(quantity.toStringAsFixed(3)),
        unit: unit,
        unitPricePaisa: price,
      ));
    }

    // One item without a price + a spoken total: the total is its price.
    final unpriced = items.where((i) => i.unitPricePaisa == null).toList();
    if (items.length == 1 && unpriced.length == 1) {
      final total = _amount(t, nums, peek: true);
      if (total != null) {
        final only = items.first;
        items[0] = ParsedItem(
          name: only.name,
          productId: only.productId,
          quantity: only.quantity,
          unit: only.unit,
          unitPricePaisa: (total / only.quantity).round(),
        );
        unpriced.clear();
      }
    }
    for (final i in unpriced) {
      notes.add('Price of ${i.name} not known.');
    }
    return items;
  }

  bool _isTotal(List<String> t, _Num n) {
    final b1 = n.start > 0 ? t[n.start - 1] : '';
    final b2 = n.start > 1 ? t[n.start - 2] : '';
    return totalWords.contains(b1) ||
        (currencyWords.contains(b1) && totalWords.contains(b2));
  }

  /// The amount left after items and split: a "total" one first, then a
  /// money one, else the last number.
  int? _amount(List<String> t, List<_Num> nums, {bool peek = false}) {
    final left = nums.where((n) => !n.used && n.unit == null).toList();
    if (left.isEmpty) return null;
    final pick = left.firstWhere((n) => _isTotal(t, n),
        orElse: () =>
            left.firstWhere((n) => n.currency, orElse: () => left.last));
    return pick.paisa > 0 ? pick.paisa : null;
  }

  bool _nameLike(String w) {
    if (w == ',' || double.tryParse(w) != null) return false;
    if (numberWords.containsKey(w) ||
        currencyWords.contains(w) ||
        unitWords.containsKey(w) ||
        methodWords.containsKey(w) ||
        expenseWords.containsKey(w) ||
        payerMarkers.contains(w) ||
        receiverMarkers.contains(w) ||
        englishNameBefore.containsKey(w) ||
        paymentVerbs.contains(w) ||
        separatorWords.contains(w) ||
        totalWords.contains(w) ||
        notNames.contains(w) ||
        _productIndex.containsKey(w)) {
      return false;
    }
    return !productWords.values.any((ws) => ws.contains(w));
  }

  /// Customer name and role: 'payer' ("Aslam ne"), 'receiver' ("Aslam ko").
  (String?, String?) _customer(List<String> t) {
    String? roleAt(int i) {
      if (i < 0 || i >= t.length) return null;
      if (payerMarkers.contains(t[i])) return 'payer';
      if (receiverMarkers.contains(t[i])) return 'receiver';
      return null;
    }

    // A name from the Khata, anywhere in the text (longest names first).
    (String, int)? known;
    for (final name in _customers) {
      final words = name.trim().toLowerCase().split(RegExp(r'\s+'));
      for (var i = 0; i + words.length <= t.length; i++) {
        var match = true;
        for (var k = 0; k < words.length; k++) {
          if (t[i + k] != words[k]) match = false;
        }
        if (match && (known == null || i < known.$2)) {
          known = (name, i);
          break;
        }
      }
    }
    if (known != null) {
      final end = known.$2 + known.$1.trim().split(RegExp(r'\s+')).length;
      final before = known.$2 > 0 ? t[known.$2 - 1] : '';
      final role = roleAt(end) ??
          (englishNameBefore[before] == 'ne' ? 'payer' : null) ??
          (englishNameBefore[before] == 'ko' ? 'receiver' : null);
      return (known.$1, role);
    }

    // A new name: the word(s) before "ko"/"ne"/"se", or after "to"/"from".
    for (var i = 0; i < t.length; i++) {
      final role = roleAt(i);
      if (role != null && i > 0 && _nameLike(t[i - 1])) {
        final words = [t[i - 1]];
        if (i > 1 && _nameLike(t[i - 2])) words.insert(0, t[i - 2]);
        // Said in Urdu script, kept in the Khata in English letters:
        // "اسلم کو" is the Khata's "Aslam" (two words first, then one).
        final khata = matchUrduName(words.join(' '), _customers) ??
            matchUrduName(words.last, _customers);
        if (khata != null) return (khata, role);
        return (_titleCase(words.join(' ')), role);
      }
      final english = englishNameBefore[t[i]];
      if (english != null && i + 1 < t.length && _nameLike(t[i + 1])) {
        return (_titleCase(t[i + 1]), english == 'ne' ? 'payer' : 'receiver');
      }
    }
    return (null, null);
  }

  String? _expenseCategory(List<String> t) {
    final found = {
      for (final w in t)
        if (expenseWords[w] != null) expenseWords[w]!,
    };
    if (found.isEmpty) return null;
    if (found.contains('transport')) return 'transport';
    final specific = found.where((c) => c != 'other');
    return specific.isNotEmpty ? specific.first : 'other';
  }

  static String _titleCase(String s) => s
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
      .join(' ');
}
