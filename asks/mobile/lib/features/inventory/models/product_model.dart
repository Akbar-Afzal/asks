/// One product of the shop (paper Screen 7: Inventory).
class Product {
  final String id;
  final String name;
  final String unit;
  final int pricePaisa;
  final double stockQuantity;

  /// 0 means "no low-stock warning".
  final double lowStockLimit;

  const Product({
    required this.id,
    required this.name,
    required this.unit,
    required this.pricePaisa,
    required this.stockQuantity,
    required this.lowStockLimit,
  });

  factory Product.fromMap(Map<String, Object?> map) {
    return Product(
      id: map['product_id'] as String,
      name: map['name'] as String,
      unit: map['unit'] as String,
      pricePaisa: map['price'] as int,
      stockQuantity: (map['stock_quantity'] as num).toDouble(),
      lowStockLimit: (map['low_stock_limit'] as num).toDouble(),
    );
  }

  /// Low when a limit is set and stock is at or below it.
  bool get isLow => lowStockLimit > 0 && stockQuantity <= lowStockLimit;

  bool get isOut => stockQuantity <= 0;
}

/// 24.0 -> "24", 2.5 -> "2.5", 1.250 -> "1.25"
String formatQty(double q) {
  if (q == q.roundToDouble()) return q.toInt().toString();
  return q
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}
