import 'package:asks/features/inventory/models/product_model.dart'
    show formatQty;

/// One product line of a sale (TRANSACTION_ITEM), for the history cards.
class SoldItem {
  final String productName;
  final String unit;
  final double quantity;
  final int unitPricePaisa;
  final int lineTotalPaisa;

  const SoldItem({
    required this.productName,
    required this.unit,
    required this.quantity,
    required this.unitPricePaisa,
    required this.lineTotalPaisa,
  });

  factory SoldItem.fromMap(Map<String, Object?> m) => SoldItem(
        productName: m['name'] as String,
        unit: m['unit'] as String,
        quantity: (m['quantity'] as num).toDouble(),
        unitPricePaisa: (m['unit_price'] as num).toInt(),
        lineTotalPaisa: (m['line_total'] as num).toInt(),
      );

  /// "2 kg"
  String get qtyText => '${formatQty(quantity)} $unit';
}

/// One row of a customer's transaction history (paper Screen 6).
class CustomerTransaction {
  final String id;

  /// sale | credit | payment | return | expense
  final String type;
  final int amountPaisa;

  /// Part of this transaction that was given on Udhaar (credit).
  final int udhaarPaisa;
  final String status;

  /// Already converted to the phone's local time.
  final DateTime time;

  /// Products of a sale (empty for payments).
  final List<SoldItem> items;

  const CustomerTransaction({
    required this.id,
    required this.type,
    required this.amountPaisa,
    required this.udhaarPaisa,
    required this.status,
    required this.time,
    this.items = const [],
  });

  factory CustomerTransaction.fromMap(Map<String, Object?> map,
      [List<SoldItem> items = const []]) {
    return CustomerTransaction(
      id: map['transaction_id'] as String,
      type: map['type'] as String,
      amountPaisa: map['amount'] as int,
      udhaarPaisa: map['udhaar'] as int,
      status: map['status'] as String,
      time: parseDbTimestamp(map['timestamp'] as String),
      items: items,
    );
  }

  String get typeLabel {
    switch (type) {
      case 'sale':
        return 'Sale';
      case 'credit':
        return 'Credit';
      case 'payment':
        return 'Payment';
      case 'return':
        return 'Return';
      case 'expense':
        return 'Expense';
      default:
        return type;
    }
  }
}

/// The database stores UTC as "YYYY-MM-DD HH:MM:SS" (SQLite datetime('now')).
DateTime parseDbTimestamp(String value) {
  return DateTime.parse('${value.replaceFirst(' ', 'T')}Z').toLocal();
}

bool isSameLocalDay(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}
