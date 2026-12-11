import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/database/removal.dart';
import 'package:asks/core/session/session.dart';
import 'package:asks/features/audit/models/audit_entry.dart';
import 'package:asks/features/audit/services/audit_service.dart';
import 'package:asks/features/closing/services/day_lock.dart';
import 'package:asks/features/inventory/models/product_model.dart';
import 'package:asks/features/inventory/models/stock_adjustment.dart';
import 'package:asks/features/reports/models/financials.dart';
import 'package:asks/features/reports/services/report_service.dart';

/// A readable error that screens can show to the shopkeeper.
class InventoryException implements Exception {
  final String message;
  const InventoryException(this.message);

  @override
  String toString() => message;
}

/// Removing a product that still has stock: the screen can offer to set
/// the stock to 0 (recorded as a correction) and then remove it.
class StockLeftException extends InventoryException {
  final Product product;
  const StockLeftException(this.product, String message) : super(message);
}

/// Inventory (paper Step 5A): products, stock in/out, low stock, damaged.
/// All SQL is kept in const strings so it can be tested outside Flutter.
/// Stock never goes below 0, and every stock change that is not a sale is
/// recorded in stock_adjustment.
class InventoryService {
  static const _shopSql = 'SELECT shop_id FROM shop LIMIT 1';

  static const _listSql = '''
SELECT product_id, name, unit, price, stock_quantity, low_stock_limit
FROM product
WHERE shop_id = ? AND archived = ?
  AND (? = '' OR instr(lower(name), lower(?)) > 0)
ORDER BY name COLLATE NOCASE
''';

  static const _getSql = '''
SELECT product_id, name, unit, price, stock_quantity, low_stock_limit
FROM product WHERE product_id = ?
''';

  // Any history of a product: sold, bought, stock moved, returned.
  static const _productHistorySql = '''
SELECT
  (SELECT COUNT(*) FROM transaction_item WHERE product_id = ?) +
  (SELECT COUNT(*) FROM purchase_item WHERE product_id = ?) +
  (SELECT COUNT(*) FROM stock_adjustment WHERE product_id = ?) +
  (SELECT COUNT(*) FROM supplier_payment WHERE product_id = ?) AS n
''';

  static const _duplicateSql = '''
SELECT archived FROM product
WHERE shop_id = ? AND lower(name) = lower(?) AND product_id <> ? LIMIT 1
''';

  static const _insertSql = '''
INSERT INTO product
  (product_id, shop_id, name, unit, price, stock_quantity, low_stock_limit)
VALUES (?, ?, ?, ?, ?, ?, ?)
''';

  static const _updateSql = '''
UPDATE product
SET name = ?, unit = ?, price = ?, low_stock_limit = ?,
    updated_at = datetime('now')
WHERE product_id = ?
''';

  static const _stockSql =
      'SELECT stock_quantity, name FROM product WHERE product_id = ?';

  static const _setStockSql = '''
UPDATE product SET stock_quantity = ?, updated_at = datetime('now')
WHERE product_id = ?
''';

  static const _insertAdjustmentSql = '''
INSERT INTO stock_adjustment
  (adjustment_id, shop_id, product_id, quantity_change, reason, note)
VALUES (?, ?, ?, ?, ?, ?)
''';

  static const _damagedSql = '''
SELECT a.adjustment_id, a.quantity_change, a.reason, a.note, a.timestamp,
       p.name, p.unit
FROM stock_adjustment a
JOIN product p ON p.product_id = a.product_id
WHERE a.shop_id = ? AND a.reason IN ('damaged', 'expired')
  AND (? = '' OR instr(lower(p.name), lower(?)) > 0)
ORDER BY a.timestamp DESC, a.rowid DESC
''';

  static const _historySql = '''
SELECT a.adjustment_id, a.quantity_change, a.reason, a.note, a.timestamp,
       p.name, p.unit
FROM stock_adjustment a
JOIN product p ON p.product_id = a.product_id
WHERE a.product_id = ?
ORDER BY a.timestamp DESC, a.rowid DESC
''';

  // Every stock movement: adjustments (stock in, damaged, expired,
  // correction, purchase, supplier return) + sales. ?1 shop, ?2 product
  // ('' = all), ?3 reason ('' = all), ?4 name search, ?5..?6 local days
  // ('' = any day), ?7 most rows.
  static const _movementsSql = '''
SELECT * FROM (
  SELECT a.adjustment_id, a.quantity_change, a.reason, a.note, a.timestamp,
         p.name, p.unit, NULL AS customer_name, NULL AS amount
  FROM stock_adjustment a
  JOIN product p ON p.product_id = a.product_id
  WHERE a.shop_id = ?1 AND (?2 = '' OR a.product_id = ?2)
  UNION ALL
  SELECT ti.transaction_item_id, -ti.quantity, 'sale', NULL, t.timestamp,
         p.name, p.unit, c.name, ti.line_total
  FROM transaction_item ti
  JOIN "transaction" t ON t.transaction_id = ti.transaction_id
  JOIN product p ON p.product_id = ti.product_id
  LEFT JOIN customer c ON c.customer_id = t.customer_id
  WHERE t.shop_id = ?1 AND t.type = 'sale' AND t.status = 'active'
    AND (?2 = '' OR ti.product_id = ?2)
)
WHERE (?3 = '' OR reason = ?3)
  AND (?4 = '' OR instr(lower(name), lower(?4)) > 0)
  AND (?5 = '' OR date(timestamp, 'localtime') BETWEEN ?5 AND ?6)
ORDER BY timestamp DESC, adjustment_id DESC
LIMIT ?7
''';

  Future<String> _shopId(Database db) async {
    final rows = await db.rawQuery(_shopSql);
    if (rows.isEmpty) {
      throw const InventoryException('Shop is not registered yet.');
    }
    return rows.first['shop_id'] as String;
  }

  /// Products of this shop, optionally filtered by [search] (name).
  /// Archived products only when [archived] is true.
  Future<List<Product>> listProducts(
      {String search = '', bool archived = false}) async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final q = search.trim();
    final rows = await db.rawQuery(_listSql, [shopId, archived ? 1 : 0, q, q]);
    return rows.map(Product.fromMap).toList();
  }

  Future<Product> getProduct(String productId) async {
    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(_getSql, [productId]);
    if (rows.isEmpty) throw const InventoryException('Product not found.');
    return Product.fromMap(rows.first);
  }

  /// Removes a product: deleted when it was never sold, bought or moved,
  /// archived (history kept) otherwise. Refused while stock is left
  /// ([StockLeftException]); with [clearStock] the stock is first set to 0
  /// as a recorded correction.
  Future<RemoveResult> deleteProduct(String productId,
      {bool clearStock = false}) async {
    var p = await getProduct(productId);
    if (p.stockQuantity > 0) {
      if (!clearStock) {
        throw StockLeftException(
            p,
            '${p.name} still has ${formatQty(p.stockQuantity)} ${p.unit} '
            'in stock.');
      }
      await correctStock(
          productId: productId, actualQuantity: 0, note: 'Product removed');
      p = await getProduct(productId);
    }
    final db = await DbHelper.instance.database;
    return db.transaction((txn) async {
      final n = ((await txn.rawQuery(_productHistorySql,
                  [productId, productId, productId, productId]))
              .first['n'] as num)
          .toInt();
      final RemoveResult result;
      if (n == 0) {
        await txn
            .rawDelete('DELETE FROM product WHERE product_id = ?', [productId]);
        result = RemoveResult.deleted;
      } else {
        await txn.rawUpdate(
            "UPDATE product SET archived = 1, updated_at = datetime('now') "
            'WHERE product_id = ?',
            [productId]);
        result = RemoveResult.archived;
      }
      await AuditService.record(
        txn,
        userId: Session.userId,
        action: result == RemoveResult.deleted
            ? AuditAction.recordDelete
            : AuditAction.recordArchive,
        entityType: 'product',
        entityId: productId,
        reason: 'Product ${p.name}',
      );
      return result;
    });
  }

  /// Brings an archived product back to the Inventory list.
  Future<void> restoreProduct(String productId) async {
    final p = await getProduct(productId);
    final db = await DbHelper.instance.database;
    await db.transaction((txn) async {
      await txn.rawUpdate(
          "UPDATE product SET archived = 0, updated_at = datetime('now') "
          'WHERE product_id = ?',
          [productId]);
      await AuditService.record(
        txn,
        userId: Session.userId,
        action: AuditAction.recordRestore,
        entityType: 'product',
        entityId: productId,
        reason: 'Product ${p.name}',
      );
    });
  }

  /// Products whose stock is at or below their low-stock limit.
  Future<List<Product>> lowStockProducts({String search = ''}) async {
    final all = await listProducts(search: search);
    return all.where((p) => p.isLow).toList();
  }

  /// Creates a product. If [openingStock] is above 0 it is also recorded as
  /// a stock-in. Returns the new product id.
  Future<String> addProduct({
    required String name,
    required String unit,
    required int pricePaisa,
    double lowStockLimit = 0,
    double openingStock = 0,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const InventoryException('Please enter the product name.');
    }
    if (pricePaisa <= 0) {
      throw const InventoryException('Please enter a valid price.');
    }
    if (lowStockLimit < 0 || openingStock < 0) {
      throw const InventoryException('Quantities cannot be negative.');
    }

    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);

    final duplicate = await db.rawQuery(_duplicateSql, [shopId, cleanName, '']);
    if (duplicate.isNotEmpty) {
      throw InventoryException(duplicate.first['archived'] == 1
          ? 'This product is archived. Restore it from Archived.'
          : 'This product already exists.');
    }

    final id = const Uuid().v4();
    await db.transaction((txn) async {
      if (openingStock > 0) await DayLock.ensureOpen(txn, shopId);
      await txn.rawInsert(
        _insertSql,
        [id, shopId, cleanName, unit, pricePaisa, openingStock, lowStockLimit],
      );
      if (openingStock > 0) {
        await txn.rawInsert(
          _insertAdjustmentSql,
          [
            const Uuid().v4(),
            shopId,
            id,
            openingStock,
            'stock_in',
            'Opening stock'
          ],
        );
      }
    });
    return id;
  }

  /// Changes name, unit, price and low-stock limit. Stock is changed only
  /// through stockIn / reduceStock / correctStock so it is always recorded.
  Future<void> updateProduct({
    required String productId,
    required String name,
    required String unit,
    required int pricePaisa,
    required double lowStockLimit,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const InventoryException('Please enter the product name.');
    }
    if (pricePaisa <= 0) {
      throw const InventoryException('Please enter a valid price.');
    }
    if (lowStockLimit < 0) {
      throw const InventoryException('Quantities cannot be negative.');
    }

    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);

    final duplicate =
        await db.rawQuery(_duplicateSql, [shopId, cleanName, productId]);
    if (duplicate.isNotEmpty) {
      throw const InventoryException('This product already exists.');
    }

    await db.rawUpdate(
      _updateSql,
      [cleanName, unit, pricePaisa, lowStockLimit, productId],
    );
  }

  /// Adds [quantity] to stock (bought or counted in by hand).
  Future<void> stockIn({
    required String productId,
    required double quantity,
    String? note,
  }) {
    if (quantity <= 0) {
      throw const InventoryException('Please enter a quantity above zero.');
    }
    return _adjust(
      productId: productId,
      reason: 'stock_in',
      note: note,
      changeFor: (current) => quantity,
    );
  }

  /// Takes [quantity] out of stock. [reason] is 'damaged' or 'expired'.
  Future<void> reduceStock({
    required String productId,
    required double quantity,
    required String reason,
    String? note,
  }) {
    if (reason != 'damaged' && reason != 'expired') {
      throw ArgumentError('reason must be damaged or expired');
    }
    if (quantity <= 0) {
      throw const InventoryException('Please enter a quantity above zero.');
    }
    return _adjust(
      productId: productId,
      reason: reason,
      note: note,
      changeFor: (current) => -quantity,
    );
  }

  /// Sets stock to the counted [actualQuantity]; the difference is recorded.
  Future<void> correctStock({
    required String productId,
    required double actualQuantity,
    String? note,
  }) {
    if (actualQuantity < 0) {
      throw const InventoryException('Stock cannot be negative.');
    }
    return _adjust(
      productId: productId,
      reason: 'correction',
      note: note,
      changeFor: (current) => actualQuantity - current,
    );
  }

  /// Damaged and expired entries, newest first.
  Future<List<StockAdjustment>> damagedList({String search = ''}) async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final q = search.trim();
    final rows = await db.rawQuery(_damagedSql, [shopId, q, q]);
    return rows.map(StockAdjustment.fromMap).toList();
  }

  /// Every stock change of one product (stock in, damaged, expired,
  /// correction), newest first. Sales are not listed here.
  Future<List<StockAdjustment>> historyFor(String productId) async {
    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(_historySql, [productId]);
    return rows.map(StockAdjustment.fromMap).toList();
  }

  /// Inventory history: every stock movement (sales included), newest
  /// first. [productId] '' = all products; [reason] '' = all kinds.
  /// [from] / [to]: only those local days (History's day / month view);
  /// then up to 5000 rows instead of the latest 500.
  Future<List<StockAdjustment>> movements({
    String productId = '',
    String reason = '',
    String search = '',
    DateTime? from,
    DateTime? to,
  }) async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    String day(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    final ranged = from != null || to != null;
    final rows = await db.rawQuery(_movementsSql, [
      shopId,
      productId,
      reason,
      search.trim(),
      ranged ? day(from ?? DateTime(1)) : '',
      ranged ? day(to ?? DateTime(9999, 12, 31)) : '',
      ranged ? 5000 : 500,
    ]);
    return rows.map(StockAdjustment.fromMap).toList();
  }

  /// Stock value now at the latest purchase cost (sale price when a
  /// product was never bought), same as Reports.
  Future<int> stockValuePaisa() async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final costs = await ReportService.latestCosts(db, shopId);
    final rows = await db.rawQuery(
        'SELECT product_id, stock_quantity, price FROM product '
        'WHERE shop_id = ? AND archived = 0',
        [shopId]);
    return stockValue([
      for (final r in rows)
        StockLine(
            r['product_id'] as String,
            (r['stock_quantity'] as num).toDouble(),
            (r['price'] as num).toInt()),
    ], costs)
        .valuePaisa;
  }

  /// One stock change = new stock on the product + a stock_adjustment row,
  /// saved together or not at all.
  Future<void> _adjust({
    required String productId,
    required String reason,
    required String? note,
    required double Function(double current) changeFor,
  }) async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final cleanNote =
        (note == null || note.trim().isEmpty) ? null : note.trim();

    await db.transaction((txn) async {
      await DayLock.ensureOpen(txn, shopId); // Step 10: Dukaan Band
      final rows = await txn.rawQuery(_stockSql, [productId]);
      if (rows.isEmpty) {
        throw const InventoryException('Product not found.');
      }
      final current = (rows.first['stock_quantity'] as num).toDouble();
      final change = changeFor(current);
      if (change.abs() < 1e-9) {
        throw InventoryException('Stock is already ${formatQty(current)}.');
      }
      final updated = double.parse((current + change).toStringAsFixed(3));
      if (updated < 0) {
        throw InventoryException('Only ${formatQty(current)} in stock.');
      }
      await txn.rawUpdate(_setStockSql, [updated, productId]);
      final adjustmentId = const Uuid().v4();
      await txn.rawInsert(
        _insertAdjustmentSql,
        [adjustmentId, shopId, productId, change, reason, cleanNote],
      );
      // Step 12: damaged / expired / correction change the stock value, so
      // they are financial adjustments in the Audit Trail.
      if (reason != 'stock_in') {
        await AuditService.record(
          txn,
          shopId: shopId,
          userId: Session.userId,
          action: AuditAction.stockAdjustment,
          entityType: 'stock_adjustment',
          entityId: adjustmentId,
          reason: '${rows.first['name'] ?? 'Product'} $reason '
              '${change > 0 ? '+' : ''}${formatQty(change)}'
              '${cleanNote == null ? '' : ' | $cleanNote'}',
        );
      }
    });
  }
}
