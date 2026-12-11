import 'package:asks/features/customers/models/customer_transaction.dart'
    show parseDbTimestamp;

/// One stock change that is not a sale: stock in, damaged, expired, a
/// count correction, or (Step 5B) goods bought from / returned to a
/// supplier. quantityChange is negative when stock went down.
class StockAdjustment {
  final String id;
  final String productName;
  final String unit;
  final double quantityChange;

  /// stock_in | damaged | expired | correction | purchase | supplier_return
  /// | sale (sales only appear in the inventory history)
  final String reason;
  final String? note;

  /// Already converted to the phone's local time.
  final DateTime time;

  /// Sales only: who bought it (null = walk-in) and the line total.
  final String? customerName;
  final int? amountPaisa;

  const StockAdjustment({
    required this.id,
    required this.productName,
    required this.unit,
    required this.quantityChange,
    required this.reason,
    required this.note,
    required this.time,
    this.customerName,
    this.amountPaisa,
  });

  factory StockAdjustment.fromMap(Map<String, Object?> map) {
    return StockAdjustment(
      id: map['adjustment_id'] as String,
      productName: map['name'] as String,
      unit: map['unit'] as String,
      quantityChange: (map['quantity_change'] as num).toDouble(),
      reason: map['reason'] as String,
      note: map['note'] as String?,
      time: parseDbTimestamp(map['timestamp'] as String),
      customerName: map['customer_name'] as String?,
      amountPaisa: (map['amount'] as num?)?.toInt(),
    );
  }

  bool get isLoss => reason == 'damaged' || reason == 'expired';

  String get reasonLabel {
    switch (reason) {
      case 'stock_in':
        return 'Stock in';
      case 'damaged':
        return 'Damaged';
      case 'expired':
        return 'Expired';
      case 'correction':
        return 'Correction';
      case 'purchase':
        return 'Purchase';
      case 'supplier_return':
        return 'Supplier return';
      case 'sale':
        return 'Sold';
      default:
        return reason;
    }
  }
}
