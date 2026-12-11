// ASKS — Stock changes of a day for Full Day: stock in, sold, damaged,
// expired, returned to supplier and corrections, per product and in total.
// Pure Dart.

import 'package:asks/features/inventory/models/stock_adjustment.dart';

/// Buckets in the order they are shown.
const stockChangeKinds = [
  'in',
  'sold',
  'damaged',
  'expired',
  'returned',
  'corrected',
];

const stockChangeLabels = {
  'in': 'Stock in',
  'sold': 'Sold',
  'damaged': 'Damaged',
  'expired': 'Expired',
  'returned': 'Returned to supplier',
  'corrected': 'Correction (less)',
};

/// stock_in / purchase / a correction up = 'in'; correction down = 'corrected'.
String stockChangeKind(StockAdjustment m) => switch (m.reason) {
      'stock_in' || 'purchase' => 'in',
      'sale' => 'sold',
      'damaged' => 'damaged',
      'expired' => 'expired',
      'supplier_return' => 'returned',
      _ => m.quantityChange >= 0 ? 'in' : 'corrected',
    };

class ProductStockChange {
  final String name;
  final String unit;

  /// kind -> quantity, always positive.
  final Map<String, double> byKind;

  /// Reasons given for damaged / expired.
  final List<String> notes;

  const ProductStockChange(this.name, this.unit, this.byKind, this.notes);

  double get netChange =>
      (byKind['in'] ?? 0) -
      byKind.entries
          .where((e) => e.key != 'in')
          .fold<double>(0, (s, e) => s + e.value);
}

class StockChanges {
  final List<ProductStockChange> products;

  /// kind -> number of products with that change.
  final Map<String, int> productCounts;

  const StockChanges(this.products, this.productCounts);

  bool get isEmpty => products.isEmpty;

  /// [movements] should already be only the day's rows.
  factory StockChanges.from(List<StockAdjustment> movements) {
    final byName = <String, (String, Map<String, double>, List<String>)>{};
    for (final m in movements) {
      final kind = stockChangeKind(m);
      final row =
          byName.putIfAbsent(m.productName, () => (m.unit, {}, <String>[]));
      row.$2[kind] = (row.$2[kind] ?? 0) + m.quantityChange.abs();
      if ((kind == 'damaged' || kind == 'expired') &&
          m.note != null &&
          m.note!.trim().isNotEmpty) {
        row.$3.add(m.note!.trim());
      }
    }
    final products = [
      for (final e in byName.entries)
        ProductStockChange(e.key, e.value.$1, e.value.$2, e.value.$3),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final counts = <String, int>{
      for (final k in stockChangeKinds)
        k: products.where((p) => (p.byKind[k] ?? 0) > 0).length,
    };
    return StockChanges(products, counts);
  }
}
