import 'package:asks/features/customers/models/customer_transaction.dart'
    show parseDbTimestamp;
import 'package:asks/features/inventory/models/product_model.dart'
    show formatQty;

/// Ways money can be paid to / received from a supplier.
const supplierPaymentMethods = ['cash', 'easypaisa', 'jazzcash', 'bank'];

String supplierMethodLabel(String method) {
  switch (method) {
    case 'cash':
      return 'Cash';
    case 'easypaisa':
      return 'Easypaisa';
    case 'jazzcash':
      return 'JazzCash';
    case 'bank':
      return 'Bank';
    default:
      return method;
  }
}

/// One row of table SUPPLIER_PAYMENT.
///
/// direction:
///   paid     - the shop paid the supplier (balance goes down)
///   received - the supplier gave money to the shop (balance goes up)
///   return   - goods sent back to the supplier (balance goes down)
class SupplierPayment {
  final String id;
  final String supplierId;
  final String supplierName;
  final String direction;
  final int amountPaisa;
  final String? method;
  final String? note;

  /// Set only when this was the part paid at the time of a purchase.
  final String? purchaseId;

  /// Set only for a return.
  final String? productName;
  final String? unit;
  final double? quantity;

  final DateTime time;

  const SupplierPayment({
    required this.id,
    required this.supplierId,
    required this.supplierName,
    required this.direction,
    required this.amountPaisa,
    required this.method,
    required this.note,
    required this.purchaseId,
    required this.productName,
    required this.unit,
    required this.quantity,
    required this.time,
  });

  factory SupplierPayment.fromMap(Map<String, Object?> map) {
    final note = map['note'] as String?;
    return SupplierPayment(
      id: map['payment_id'] as String,
      supplierId: map['supplier_id'] as String,
      supplierName: map['supplier_name'] as String,
      direction: map['direction'] as String,
      amountPaisa: (map['amount'] as num).toInt(),
      method: map['method'] as String?,
      note: (note == null || note.trim().isEmpty) ? null : note.trim(),
      purchaseId: map['purchase_id'] as String?,
      productName: map['product_name'] as String?,
      unit: map['product_unit'] as String?,
      quantity: (map['quantity'] as num?)?.toDouble(),
      time: parseDbTimestamp(map['timestamp'] as String),
    );
  }

  String get directionLabel {
    switch (direction) {
      case 'paid':
        return 'Paid';
      case 'received':
        return 'Received';
      case 'return':
        return 'Return';
      default:
        return direction;
    }
  }

  /// "Sugar 10 kg" for a return, otherwise null.
  String? get returnedText {
    if (direction != 'return' || productName == null || quantity == null) {
      return null;
    }
    return '$productName ${formatQty(quantity!)} ${unit ?? ''}'.trim();
  }
}
