// ASKS — What the AI understood from one voice or photo text (paper Step 7)
// Nothing here is saved: the AI Verification screen (Step 8) shows it and
// saves it only after the shopkeeper confirms.

enum EntryKind { sale, payment, expense, unknown }

class ParsedItem {
  final String name;

  /// Id of the shop's product when the name matched one, else null.
  final String? productId;
  final double quantity;
  final String unit; // 'kg' | 'bottle' | 'pack' | 'piece'

  /// Null when neither the shop's price nor a spoken amount is known.
  final int? unitPricePaisa;

  const ParsedItem({
    required this.name,
    required this.productId,
    required this.quantity,
    required this.unit,
    required this.unitPricePaisa,
  });

  int? get lineTotalPaisa =>
      unitPricePaisa == null ? null : (quantity * unitPricePaisa!).round();
}

class ParsedEntry {
  final EntryKind kind;
  final String sourceText;

  /// The Khata name when it matched a customer, else the name as heard.
  final String? customerName;
  final bool customerKnown;

  final List<ParsedItem> items;

  /// Payment / expense amount, or the total said for a sale.
  final int? amountPaisa;

  /// One method for the whole amount ('cash', 'udhaar', ...), or null.
  final String? method;

  /// A spoken split ("cash 400 easypaisa 300 udhaar 300"), else empty.
  final Map<String, int> split;

  final String? expenseCategory;

  /// Things the shopkeeper must check or fill in (shown on screen).
  final List<String> notes;

  const ParsedEntry({
    required this.kind,
    required this.sourceText,
    this.customerName,
    this.customerKnown = false,
    this.items = const [],
    this.amountPaisa,
    this.method,
    this.split = const {},
    this.expenseCategory,
    this.notes = const [],
  });

  /// Sum of the item lines; null if any item has no price.
  int? get itemsTotalPaisa {
    if (items.isEmpty) return null;
    var sum = 0;
    for (final i in items) {
      final line = i.lineTotalPaisa;
      if (line == null) return null;
      sum += line;
    }
    return sum;
  }

  /// The sale total: from the items when all are priced, else as spoken.
  int? get saleTotalPaisa => itemsTotalPaisa ?? amountPaisa;
}
