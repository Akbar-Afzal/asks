import 'package:asks/features/customers/models/customer_transaction.dart'
    show parseDbTimestamp;

/// Today's cash drawer (paper Requirement 15). Amounts in paisa.
///
/// Actual closing cash and shortage/surplus are counted at Dukaan Band
/// (paper Screen 11, Step 10), not here.
class CashBook {
  /// Null when the opening cash has not been entered today.
  final int? openingPaisa;
  final int cashInPaisa;
  final int cashOutPaisa;
  final List<CashEntry> entries;

  const CashBook({
    required this.openingPaisa,
    required this.cashInPaisa,
    required this.cashOutPaisa,
    required this.entries,
  });

  int get expectedPaisa => (openingPaisa ?? 0) + cashInPaisa - cashOutPaisa;
}

/// One CASH_LEDGER row (in or out; the opening row is shown separately).
class CashEntry {
  /// in | out
  final String direction;
  final int amountPaisa;
  final String? note;
  final DateTime time;

  const CashEntry({
    required this.direction,
    required this.amountPaisa,
    required this.note,
    required this.time,
  });

  factory CashEntry.fromMap(Map<String, Object?> map) {
    return CashEntry(
      direction: map['direction'] as String,
      amountPaisa: (map['amount'] as num).toInt(),
      note: map['note'] as String?,
      time: parseDbTimestamp(map['timestamp'] as String),
    );
  }

  bool get isIn => direction == 'in';
}
