// ASKS — Ask from a photo (Screen 12): the text ML Kit read from a parchi /
// bill / receipt is checked here. Pure Dart: flutter test test/ask_smart_test.dart
//
// What it finds:
//   * item lines: words + an amount ("Sugar 2kg 260"); the LAST number on
//     a line is its amount ("Oil 2 x 305 610" -> 610)
//   * the stated total ("Total", "Grand Total", "Net", "Kul", "ٹوٹل")
//   * whether the items add up to that total (a wrong total on a supplier
//     bill is money lost)
//   * a Khata customer / supplier named on it, so Ask can add their balance
// Dates, times, phone and bill numbers, cash given / change, discount and
// tax lines are not items.

import '../../inventory/models/product_model.dart';
import 'lexicon.dart';
import 'transaction_parser.dart';

class ReceiptLine {
  final String label;
  final int paisa;
  const ReceiptLine(this.label, this.paisa);
}

class ReceiptReading {
  final List<ReceiptLine> items;

  /// The total written on the receipt, if any.
  final int? statedTotalPaisa;

  final String? customer;
  final String? supplier;

  const ReceiptReading(
      {this.items = const [],
      this.statedTotalPaisa,
      this.customer,
      this.supplier});

  int get itemsTotalPaisa => items.fold(0, (s, l) => s + l.paisa);

  bool get isEmpty => items.isEmpty && statedTotalPaisa == null;

  /// Items total minus the stated total (0 when they agree or no total).
  int get differencePaisa => statedTotalPaisa == null || items.isEmpty
      ? 0
      : itemsTotalPaisa - statedTotalPaisa!;
}

final _amount =
    RegExp(r'(?<!\d)(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{1,2}))?(?!\d)');
final _countLine =
    RegExp(r'\b(qty|quantity|items?|pcs)\b', caseSensitive: false);
final _date = RegExp(r'\b\d{1,2}\s*[/\-.]\s*\d{1,2}\s*[/\-.]\s*\d{2,4}\b');
final _time = RegExp(r'\b\d{1,2}:\d{2}(?::\d{2})?\b');
final _phone = RegExp(r'(\+?92|0)3\d{2}[\s-]?\d{7}|\d{10,}');
final _letters = RegExp(r'[a-zA-Z؀-ۿ]{2,}');
final _totalLine = RegExp(
    r'\b(grand\s*total|net\s*total|net\s*amount|total|kul|payable|amount\s*due)\b|ٹوٹل|کل\s*رقم',
    caseSensitive: false);
final _subTotal = RegExp(r'\bsub\s*-?\s*total\b', caseSensitive: false);
final _grand = RegExp(r'\b(grand|net)\b', caseSensitive: false);
final _notItem = RegExp(
    r'\b(cash|change|tendered|received|paid|balance|discount|disc|tax|gst|'
    r'vat|invoice|inv|bill\s*no|receipt\s*no|ntn|strn|tel|phone|mob|'
    r'cell|date|time|qty|quantity|rate|price|amount|thank|thanks|shukriya)\b|'
    r'#|شکریہ|تاریخ',
    caseSensitive: false);

int? _lastAmount(String line) {
  final clean = line
      .replaceAll(_date, ' ')
      .replaceAll(_time, ' ')
      .replaceAll(_phone, ' ');
  final ms = _amount.allMatches(clean).toList();
  if (ms.isEmpty) return null;
  final m = ms.last;
  final rupees = int.parse(m[1]!.replaceAll(',', ''));
  final paisa = m[2] == null ? 0 : int.parse(m[2]!.padRight(2, '0'));
  return rupees * 100 + paisa;
}

/// The first of [names] written in [tokens] (whole words, any case).
String? _named(List<String> tokens, List<String> names) {
  final sorted = [...names]..sort((a, b) => b.length.compareTo(a.length));
  for (final name in sorted) {
    final words = name.trim().toLowerCase().split(RegExp(r'\s+'));
    for (var i = 0; i + words.length <= tokens.length; i++) {
      var ok = true;
      for (var k = 0; k < words.length && ok; k++) {
        if (tokens[i + k] != words[k]) ok = false;
      }
      if (ok) return name;
    }
  }
  return null;
}

/// The shop's product on [tokens], by its name or a common word for it.
String? _productOn(List<String> tokens, List<Product> products) {
  final own = _named(tokens, [for (final p in products) p.name]);
  if (own != null) return own;
  for (final e in productWords.entries) {
    if (!e.value.any(tokens.contains)) continue;
    for (final p in products) {
      final pn = p.name.toLowerCase();
      if (pn == e.key.toLowerCase() || e.value.contains(pn)) return p.name;
    }
    return e.key;
  }
  return null;
}

ReceiptReading readReceipt(
  String text, {
  List<String> customerNames = const [],
  List<String> supplierNames = const [],
  List<Product> products = const [],
}) {
  final lines = text
      .split(RegExp(r'[\r\n]+'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();

  final items = <ReceiptLine>[];
  final bareAmounts = <int>[];
  int? total;
  var totalIsGrand = false;

  for (final line in lines) {
    final amount = _lastAmount(line);
    if (_totalLine.hasMatch(line) && !_subTotal.hasMatch(line)) {
      // "Total Items 5" is a count, not money.
      if (amount != null && amount > 0 && !_countLine.hasMatch(line)) {
        final grand = _grand.hasMatch(line);
        // A Grand / Net total wins over a plain "Total" line.
        if (total == null || grand || !totalIsGrand) {
          total = amount;
          totalIsGrand = totalIsGrand || grand;
        }
      }
      continue;
    }
    if (_subTotal.hasMatch(line) || amount == null || amount <= 0) continue;
    if (_notItem.hasMatch(line)) continue;
    if (!_letters.hasMatch(
        line.replaceAll(RegExp(r'\b(rs|pkr)\b', caseSensitive: false), ''))) {
      bareAmounts.add(amount);
      continue;
    }
    final tokens = TransactionParser.tokenize(line);
    final product = _productOn(tokens, products);
    final label = product ??
        line
            .replaceAll(_amount, '')
            .replaceAll(RegExp(r'\b(rs|pkr|x)\b\.?', caseSensitive: false), '')
            .replaceAll(RegExp(r'[^\w\s؀-ۿ]'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
    items.add(ReceiptLine(label.isEmpty ? line : label, amount));
  }

  // ML Kit often reads the price column apart from the names: only
  // numbers. If the largest is the sum of the others, it is the total.
  if (items.isEmpty && bareAmounts.length >= 2) {
    final sorted = [...bareAmounts]..sort();
    final largest = sorted.removeLast();
    final rest = sorted.fold(0, (s, v) => s + v);
    if (largest == rest) {
      total ??= largest;
      for (final v in sorted) {
        items.add(ReceiptLine('', v));
      }
    }
  }

  final all = TransactionParser.tokenize(text);
  return ReceiptReading(
    items: items,
    statedTotalPaisa: total,
    customer: _named(all, customerNames),
    supplier: _named(all, supplierNames),
  );
}

String _rs(int paisa, String lang) {
  final whole = paisa % 100 == 0;
  final n = (whole ? paisa ~/ 100 : paisa / 100)
      .toString()
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return switch (lang) {
    'ur' => '$n روپے',
    'roman_ur' => '$n rupay',
    _ => 'Rs. $n',
  };
}

/// What Ask says about a photographed receipt.
String receiptSentence(ReceiptReading r, String lang) {
  final ur = lang == 'ur';
  final roman = lang == 'roman_ur';
  if (r.isEmpty) {
    return ur
        ? 'اس تصویر میں کوئی رقم نہیں ملی۔ صاف اور سیدھی تصویر لیں۔'
        : roman
            ? 'Is photo mein koi raqam nahi mili. Saaf aur seedhi photo lein.'
            : 'No amounts were found in this photo. Take a clear, straight photo.';
  }
  final parts = <String>[];
  final n = r.items.length;
  final named = [
    for (final l in r.items.take(4))
      if (l.label.isNotEmpty) '${l.label} ${_rs(l.paisa, lang)}',
  ];
  final more = n > 4 ? (ur ? '، ...' : ', ...') : '';
  if (n > 0) {
    final jor = _rs(r.itemsTotalPaisa, lang);
    parts.add(ur
        ? 'پرچی پڑھ لی: $n چیزیں، جوڑ $jor۔'
        : roman
            ? 'Parchi parh li: $n cheezen, jor $jor.'
            : 'Receipt read: $n ${n == 1 ? 'item' : 'items'}, adding up to $jor.');
    if (named.isNotEmpty) {
      parts.add('${named.join(ur ? '، ' : ', ')}$more${ur ? '۔' : '.'}');
    }
  } else {
    parts.add(ur
        ? 'پرچی پڑھ لی۔'
        : roman
            ? 'Parchi parh li.'
            : 'Receipt read.');
  }
  final total = r.statedTotalPaisa;
  if (total != null) {
    final t = _rs(total, lang);
    final diff = r.differencePaisa;
    if (n == 0) {
      parts.add(ur
          ? 'پرچی کا ٹوٹل $t ہے۔'
          : roman
              ? 'Parchi ka total $t hai.'
              : 'The receipt total is $t.');
    } else if (diff == 0) {
      parts.add(ur
          ? 'ٹوٹل $t، جوڑ ٹھیک ہے۔'
          : roman
              ? 'Total $t, jor theek hai.'
              : 'Total $t: it adds up.');
    } else {
      final d = _rs(diff.abs(), lang);
      parts.add(ur
          ? 'پرچی پر ٹوٹل $t لکھا ہے، $d کا فرق ہے۔ دوبارہ چیک کریں۔'
          : roman
              ? 'Parchi par total $t likha hai, $d ka farq hai. Dobara check karein.'
              : 'The receipt says $t: a difference of $d. Please check it again.');
    }
  }
  return parts.join(' ');
}
