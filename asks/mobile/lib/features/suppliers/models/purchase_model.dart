import 'package:asks/features/customers/models/customer_transaction.dart'
    show parseDbTimestamp;
import 'package:asks/features/inventory/models/product_model.dart'
    show formatQty;

/// One product line the shopkeeper typed on the New Purchase screen.
class PurchaseLineInput {
  final String productId;
  final double quantity;
  final int unitCostPaisa;

  const PurchaseLineInput({
    required this.productId,
    required this.quantity,
    required this.unitCostPaisa,
  });

  /// Quantity times cost, rounded to whole paisa.
  int get lineTotalPaisa => (quantity * unitCostPaisa).round();
}

/// One saved line of a purchase (table PURCHASE_ITEM).
class PurchaseItem {
  final String productName;
  final String unit;
  final double quantity;
  final int unitCostPaisa;
  final int lineTotalPaisa;

  const PurchaseItem({
    required this.productName,
    required this.unit,
    required this.quantity,
    required this.unitCostPaisa,
    required this.lineTotalPaisa,
  });

  factory PurchaseItem.fromMap(Map<String, Object?> map) {
    return PurchaseItem(
      productName: map['name'] as String,
      unit: map['unit'] as String,
      quantity: (map['quantity'] as num).toDouble(),
      unitCostPaisa: (map['unit_cost'] as num).toInt(),
      lineTotalPaisa: (map['line_total'] as num).toInt(),
    );
  }

  /// "Sugar 50 kg"
  String get text => '$productName ${formatQty(quantity)} $unit';
}

/// Stock bought from a supplier (table PURCHASE).
/// [paidPaisa] is the part paid at the time of the purchase.
class Purchase {
  final String id;
  final String supplierId;
  final String supplierName;
  final int totalPaisa;
  final int paidPaisa;
  final DateTime time;
  final List<PurchaseItem> items;

  const Purchase({
    required this.id,
    required this.supplierId,
    required this.supplierName,
    required this.totalPaisa,
    required this.paidPaisa,
    required this.time,
    required this.items,
  });

  factory Purchase.fromMap(
    Map<String, Object?> map,
    List<PurchaseItem> items,
  ) {
    return Purchase(
      id: map['purchase_id'] as String,
      supplierId: map['supplier_id'] as String,
      supplierName: map['supplier_name'] as String,
      totalPaisa: (map['total_cost'] as num).toInt(),
      paidPaisa: (map['paid'] as num).toInt(),
      time: parseDbTimestamp(map['timestamp'] as String),
      items: items,
    );
  }

  /// The part that became payable.
  int get duePaisa {
    final due = totalPaisa - paidPaisa;
    return due < 0 ? 0 : due;
  }

  /// "Sugar 50 kg, Oil 10 bottle"
  String get itemsText => items.map((i) => i.text).join(', ');
}
