import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/database/removal.dart';
import 'package:asks/core/session/session.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/features/audit/models/audit_entry.dart';
import 'package:asks/features/audit/services/audit_service.dart';
import 'package:asks/features/closing/services/day_lock.dart';
import 'package:asks/features/inventory/models/product_model.dart'
    show formatQty;
import 'package:asks/features/payments/services/cash_ledger.dart';
import 'package:asks/features/suppliers/models/purchase_model.dart';
import 'package:asks/features/suppliers/models/supplier_model.dart';
import 'package:asks/features/suppliers/models/supplier_payment.dart';

/// A readable error that screens can show to the shopkeeper.
class SupplierException implements Exception {
  final String message;
  const SupplierException(this.message);

  @override
  String toString() => message;
}

/// Suppliers (paper Step 5B): supplier profile, purchases, supplier payments,
/// supplier balance and history (paper Requirement 12, Screen 8).
///
/// supplier.balance is the net balance and is changed only here, always in
/// the same database transaction as the row that causes the change:
///   balance = purchases - paid - returns + received
/// above 0 = Payable (shop owes supplier), below 0 = Receivable.
///
/// All SQL is kept in const strings so it can be tested outside Flutter.
class SupplierService {
  /// supplier_payment.method is NOT NULL (already so on phones that ran the
  /// first Step 5B build), so a return, which has no payment method, stores
  /// this marker instead.
  static const returnMethod = 'none';

  static const _shopSql = 'SELECT shop_id FROM shop LIMIT 1';

  static const _listSql = '''
SELECT supplier_id, name, phone, balance,
       company, contact_person, email, address, supplies, notes
FROM supplier
WHERE shop_id = ? AND archived = ?
  AND (? = '' OR instr(lower(name), lower(?)) > 0
       OR instr(lower(COALESCE(company, '')), lower(?)) > 0
       OR instr(COALESCE(phone, ''), ?) > 0)
ORDER BY name COLLATE NOCASE
''';

  static const _duplicateOtherSql = '''
SELECT 1 FROM supplier
WHERE shop_id = ? AND lower(name) = lower(?) AND supplier_id <> ? LIMIT 1
''';

  static const _supplierHistorySql = '''
SELECT
  (SELECT COUNT(*) FROM purchase WHERE supplier_id = ?) +
  (SELECT COUNT(*) FROM supplier_payment WHERE supplier_id = ?) AS n
''';

  static const _getSql = '''
SELECT supplier_id, name, phone, balance,
       company, contact_person, email, address, supplies, notes
FROM supplier WHERE supplier_id = ?
''';

  static const _duplicateSql = '''
SELECT archived FROM supplier WHERE shop_id = ? AND lower(name) = lower(?) LIMIT 1
''';

  static const _insertSupplierSql = '''
INSERT INTO supplier (supplier_id, shop_id, name, phone,
  company, contact_person, email, address, supplies, notes)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
''';

  static const _totalsSql = '''
SELECT
  COALESCE(SUM(CASE WHEN balance > 0 THEN balance END), 0) AS payable,
  COALESCE(SUM(CASE WHEN balance < 0 THEN -balance END), 0) AS receivable
FROM supplier
WHERE shop_id = ?
''';

  static const _insertPurchaseSql = '''
INSERT INTO purchase (purchase_id, shop_id, supplier_id, total_cost)
VALUES (?, ?, ?, ?)
''';

  static const _insertPurchaseItemSql = '''
INSERT INTO purchase_item
  (purchase_item_id, purchase_id, product_id, quantity, unit_cost, line_total)
VALUES (?, ?, ?, ?, ?, ?)
''';

  static const _productStockSql = '''
SELECT name, unit, stock_quantity FROM product WHERE product_id = ?
''';

  static const _setStockSql = '''
UPDATE product SET stock_quantity = ?, updated_at = datetime('now')
WHERE product_id = ?
''';

  static const _insertAdjustmentSql = '''
INSERT INTO stock_adjustment
  (adjustment_id, shop_id, product_id, quantity_change, reason, note)
VALUES (?, ?, ?, ?, ?, ?)
''';

  static const _insertPaymentSql = '''
INSERT INTO supplier_payment
  (payment_id, shop_id, supplier_id, purchase_id, direction, amount, method,
   product_id, quantity, note)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
''';

  static const _balanceChangeSql = '''
UPDATE supplier SET balance = balance + ?, updated_at = datetime('now')
WHERE supplier_id = ?
''';

  static const _purchasesSql = '''
SELECT pu.purchase_id, pu.supplier_id, s.name AS supplier_name,
       pu.total_cost, pu.timestamp,
       COALESCE((SELECT SUM(sp.amount) FROM supplier_payment sp
                 WHERE sp.purchase_id = pu.purchase_id
                   AND sp.direction = 'paid'), 0) AS paid
FROM purchase pu
JOIN supplier s ON s.supplier_id = pu.supplier_id
WHERE pu.shop_id = ? AND (? = '' OR pu.supplier_id = ?)
ORDER BY pu.timestamp DESC, pu.rowid DESC
''';

  static const _purchaseItemsSql = '''
SELECT pi.purchase_id, pr.name, pr.unit, pi.quantity, pi.unit_cost,
       pi.line_total
FROM purchase_item pi
JOIN product pr ON pr.product_id = pi.product_id
WHERE pi.purchase_id IN (
  SELECT purchase_id FROM purchase
  WHERE shop_id = ? AND (? = '' OR supplier_id = ?)
)
ORDER BY pi.rowid
''';

  static const _paymentsSql = '''
SELECT sp.payment_id, sp.supplier_id, s.name AS supplier_name, sp.direction,
       sp.amount, sp.method, sp.note, sp.purchase_id, sp.quantity,
       sp.timestamp, pr.name AS product_name, pr.unit AS product_unit
FROM supplier_payment sp
JOIN supplier s ON s.supplier_id = sp.supplier_id
LEFT JOIN product pr ON pr.product_id = sp.product_id
WHERE sp.shop_id = ? AND (? = '' OR sp.supplier_id = ?)
ORDER BY sp.timestamp DESC, sp.rowid DESC
''';

  Future<String> _shopId(Database db) async {
    final rows = await db.rawQuery(_shopSql);
    if (rows.isEmpty) {
      throw const SupplierException('Shop is not registered yet.');
    }
    return rows.first['shop_id'] as String;
  }

  String? _cleanNote(String? note) {
    if (note == null || note.trim().isEmpty) return null;
    return note.trim();
  }

  /// Suppliers of this shop, optionally filtered by [search] (name).
  /// Archived suppliers only when [archived] is true.
  Future<List<Supplier>> listSuppliers(
      {String search = '', bool archived = false}) async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final q = search.trim();
    final rows =
        await db.rawQuery(_listSql, [shopId, archived ? 1 : 0, q, q, q, q]);
    return rows.map(Supplier.fromMap).toList();
  }

  /// Changes the supplier's name, phone and details; balance and history
  /// stay. [details] null keeps the saved details.
  Future<void> updateSupplier({
    required String supplierId,
    required String name,
    String? phone,
    SupplierDetails? details,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const SupplierException('Please enter the supplier name.');
    }
    final newDetails = details?.cleaned;
    _checkEmail(newDetails);
    final cleanPhone =
        (phone == null || phone.trim().isEmpty) ? null : phone.trim();
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final old = await getSupplier(supplierId);
    if ((await db.rawQuery(_duplicateOtherSql, [shopId, cleanName, supplierId]))
        .isNotEmpty) {
      throw const SupplierException('Another supplier has this name.');
    }
    final oldCols = old.details.toColumns();
    final newCols = newDetails?.toColumns() ?? oldCols;
    final changedDetails = [
      for (final k in newCols.keys)
        if (oldCols[k] != newCols[k]) k,
    ];
    if (old.name == cleanName &&
        old.phone == cleanPhone &&
        changedDetails.isEmpty) {
      return;
    }
    await db.transaction((txn) async {
      await txn.rawUpdate(
          'UPDATE supplier SET name = ?, phone = ?, company = ?, '
          'contact_person = ?, email = ?, address = ?, supplies = ?, '
          "notes = ?, updated_at = datetime('now') WHERE supplier_id = ?",
          [cleanName, cleanPhone, ...newCols.values, supplierId]);
      await AuditService.record(
        txn,
        userId: Session.userId,
        action: AuditAction.recordEdit,
        entityType: 'supplier',
        entityId: supplierId,
        reason: [
          if (old.name != cleanName) 'name: ${old.name} -> $cleanName',
          if (old.phone != cleanPhone)
            'phone: ${old.phone ?? 'none'} -> ${cleanPhone ?? 'none'}',
          for (final k in changedDetails)
            '${k.replaceAll('_', ' ')}: ${oldCols[k] ?? 'none'} -> '
                '${newCols[k] ?? 'none'}',
        ].join(', '),
      );
    });
  }

  /// Removes a supplier: deleted with no purchases / payments, archived
  /// (history kept) otherwise. Refused while the balance is not 0.
  Future<RemoveResult> deleteSupplier(String supplierId) async {
    final s = await getSupplier(supplierId);
    if (s.balancePaisa > 0) {
      throw SupplierException('You still owe ${s.name} '
          '${formatRupees(s.balancePaisa)}. Pay it first.');
    }
    if (s.balancePaisa < 0) {
      throw SupplierException('${s.name} still owes you '
          '${formatRupees(-s.balancePaisa)}. Settle it first.');
    }
    final db = await DbHelper.instance.database;
    return db.transaction((txn) async {
      final n =
          ((await txn.rawQuery(_supplierHistorySql, [supplierId, supplierId]))
                  .first['n'] as num)
              .toInt();
      final RemoveResult result;
      if (n == 0) {
        await txn.rawDelete(
            'DELETE FROM supplier WHERE supplier_id = ?', [supplierId]);
        result = RemoveResult.deleted;
      } else {
        await txn.rawUpdate(
            "UPDATE supplier SET archived = 1, updated_at = datetime('now') "
            'WHERE supplier_id = ?',
            [supplierId]);
        result = RemoveResult.archived;
      }
      await AuditService.record(
        txn,
        userId: Session.userId,
        action: result == RemoveResult.deleted
            ? AuditAction.recordDelete
            : AuditAction.recordArchive,
        entityType: 'supplier',
        entityId: supplierId,
        reason: 'Supplier ${s.name}',
      );
      return result;
    });
  }

  /// Brings an archived supplier back to the Suppliers list.
  Future<void> restoreSupplier(String supplierId) async {
    final s = await getSupplier(supplierId);
    final db = await DbHelper.instance.database;
    await db.transaction((txn) async {
      await txn.rawUpdate(
          "UPDATE supplier SET archived = 0, updated_at = datetime('now') "
          'WHERE supplier_id = ?',
          [supplierId]);
      await AuditService.record(
        txn,
        userId: Session.userId,
        action: AuditAction.recordRestore,
        entityType: 'supplier',
        entityId: supplierId,
        reason: 'Supplier ${s.name}',
      );
    });
  }

  Future<Supplier> getSupplier(String supplierId) async {
    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(_getSql, [supplierId]);
    if (rows.isEmpty) {
      throw const SupplierException('Supplier not found.');
    }
    return Supplier.fromMap(rows.first);
  }

  /// Total payable and total receivable over all suppliers.
  Future<SupplierTotals> totals() async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final rows = await db.rawQuery(_totalsSql, [shopId]);
    final row = rows.first;
    return SupplierTotals(
      payablePaisa: (row['payable'] as num).toInt(),
      receivablePaisa: (row['receivable'] as num).toInt(),
    );
  }

  static void _checkEmail(SupplierDetails? d) {
    final email = d?.email;
    if (email != null && !isValidEmail(email)) {
      throw const SupplierException(
          'Email does not look right (example: name@gmail.com).');
    }
  }

  /// Creates a supplier with a balance of 0. Returns the new supplier id.
  Future<String> addSupplier({
    required String name,
    String? phone,
    SupplierDetails details = const SupplierDetails(),
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const SupplierException('Please enter the supplier name.');
    }
    final d = details.cleaned;
    _checkEmail(d);
    final cleanPhone =
        (phone == null || phone.trim().isEmpty) ? null : phone.trim();

    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);

    final duplicate = await db.rawQuery(_duplicateSql, [shopId, cleanName]);
    if (duplicate.isNotEmpty) {
      throw SupplierException(duplicate.first['archived'] == 1
          ? 'This supplier is archived. Restore them from Archived.'
          : 'This supplier already exists.');
    }

    final id = const Uuid().v4();
    await db.rawInsert(_insertSupplierSql,
        [id, shopId, cleanName, cleanPhone, ...d.toColumns().values]);
    return id;
  }

  /// Stock bought from a supplier. In one database transaction it:
  ///  - saves the purchase and its items,
  ///  - adds each quantity to the product's stock and records it in
  ///    stock_adjustment (reason 'purchase'),
  ///  - saves the part paid now ([paidPaisa]) as a 'paid' supplier_payment,
  ///  - adds the unpaid part to the supplier's balance (payable).
  /// If anything fails nothing is saved.
  Future<String> addPurchase({
    required String supplierId,
    required List<PurchaseLineInput> lines,
    int paidPaisa = 0,
    String? method,
  }) async {
    if (lines.isEmpty) {
      throw const SupplierException('Please add at least one item.');
    }
    for (final l in lines) {
      if (l.quantity <= 0) {
        throw const SupplierException('Quantity must be above zero.');
      }
      if (l.unitCostPaisa <= 0) {
        throw const SupplierException('Please enter the cost of each item.');
      }
    }
    final total = lines.fold<int>(0, (sum, l) => sum + l.lineTotalPaisa);
    if (paidPaisa < 0) {
      throw const SupplierException('Paid amount cannot be negative.');
    }
    if (paidPaisa > total) {
      throw const SupplierException(
        'Paid amount cannot be more than the total. '
        'Use Paid on the supplier screen for an advance.',
      );
    }
    if (paidPaisa > 0 && !supplierPaymentMethods.contains(method)) {
      throw const SupplierException('Please choose how you paid.');
    }

    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final purchaseId = const Uuid().v4();

    await db.transaction((txn) async {
      await DayLock.ensureOpen(txn, shopId); // Step 10: Dukaan Band
      final supplierRows = await txn.rawQuery(_getSql, [supplierId]);
      if (supplierRows.isEmpty) {
        throw const SupplierException('Supplier not found.');
      }
      final supplierName = supplierRows.first['name'] as String;

      await txn.rawInsert(
        _insertPurchaseSql,
        [purchaseId, shopId, supplierId, total],
      );

      for (final l in lines) {
        final stockRows = await txn.rawQuery(_productStockSql, [l.productId]);
        if (stockRows.isEmpty) {
          throw const SupplierException('Product not found.');
        }
        final current = (stockRows.first['stock_quantity'] as num).toDouble();
        final updated = double.parse((current + l.quantity).toStringAsFixed(3));

        await txn.rawInsert(_insertPurchaseItemSql, [
          const Uuid().v4(),
          purchaseId,
          l.productId,
          l.quantity,
          l.unitCostPaisa,
          l.lineTotalPaisa,
        ]);
        await txn.rawUpdate(_setStockSql, [updated, l.productId]);
        await txn.rawInsert(_insertAdjustmentSql, [
          const Uuid().v4(),
          shopId,
          l.productId,
          l.quantity,
          'purchase',
          'Supplier: $supplierName',
        ]);
      }

      if (paidPaisa > 0) {
        await txn.rawInsert(_insertPaymentSql, [
          const Uuid().v4(),
          shopId,
          supplierId,
          purchaseId,
          'paid',
          paidPaisa,
          method,
          null,
          null,
          null,
        ]);
        if (method == 'cash') {
          await CashLedger.add(
            txn,
            shopId: shopId,
            direction: CashLedger.cashOut,
            amountPaisa: paidPaisa,
            note: 'Purchase: $supplierName',
          );
        }
      }

      final due = total - paidPaisa;
      if (due != 0) {
        await txn.rawUpdate(_balanceChangeSql, [due, supplierId]);
      }
    });
    return purchaseId;
  }

  /// Money paid to the supplier ('paid') or given by the supplier
  /// ('received'). Paying more than is payable leaves a receivable (advance).
  Future<void> recordPayment({
    required String supplierId,
    required int amountPaisa,
    required String direction,
    required String method,
    String? note,
  }) async {
    if (direction != 'paid' && direction != 'received') {
      throw ArgumentError('direction must be paid or received');
    }
    if (amountPaisa <= 0) {
      throw const SupplierException('Please enter an amount above zero.');
    }
    if (!supplierPaymentMethods.contains(method)) {
      throw const SupplierException('Please choose the payment method.');
    }

    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);

    await db.transaction((txn) async {
      await DayLock.ensureOpen(txn, shopId); // Step 10: Dukaan Band
      final supplierRows = await txn.rawQuery(_getSql, [supplierId]);
      if (supplierRows.isEmpty) {
        throw const SupplierException('Supplier not found.');
      }
      await txn.rawInsert(_insertPaymentSql, [
        const Uuid().v4(),
        shopId,
        supplierId,
        null,
        direction,
        amountPaisa,
        method,
        null,
        null,
        _cleanNote(note),
      ]);
      final change = direction == 'paid' ? -amountPaisa : amountPaisa;
      await txn.rawUpdate(_balanceChangeSql, [change, supplierId]);
      if (method == 'cash') {
        final supplierName = supplierRows.first['name'] as String;
        await CashLedger.add(
          txn,
          shopId: shopId,
          direction:
              direction == 'paid' ? CashLedger.cashOut : CashLedger.cashIn,
          amountPaisa: amountPaisa,
          note: direction == 'paid'
              ? 'Paid to supplier: $supplierName'
              : 'Received from supplier: $supplierName',
        );
      }
    });
  }

  /// Goods sent back to the supplier. Takes [quantity] out of stock (never
  /// below 0), records it in stock_adjustment (reason 'supplier_return') and
  /// lowers the supplier's balance by [valuePaisa].
  Future<void> recordReturn({
    required String supplierId,
    required String productId,
    required double quantity,
    required int valuePaisa,
    String? note,
  }) async {
    if (quantity <= 0) {
      throw const SupplierException('Please enter a quantity above zero.');
    }
    if (valuePaisa <= 0) {
      throw const SupplierException('Please enter the value of the goods.');
    }

    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final cleanNote = _cleanNote(note);

    await db.transaction((txn) async {
      await DayLock.ensureOpen(txn, shopId); // Step 10: Dukaan Band
      final supplierRows = await txn.rawQuery(_getSql, [supplierId]);
      if (supplierRows.isEmpty) {
        throw const SupplierException('Supplier not found.');
      }
      final supplierName = supplierRows.first['name'] as String;

      final stockRows = await txn.rawQuery(_productStockSql, [productId]);
      if (stockRows.isEmpty) {
        throw const SupplierException('Product not found.');
      }
      final current = (stockRows.first['stock_quantity'] as num).toDouble();
      final updated = double.parse((current - quantity).toStringAsFixed(3));
      if (updated < 0) {
        throw SupplierException('Only ${formatQty(current)} in stock.');
      }

      await txn.rawUpdate(_setStockSql, [updated, productId]);
      await txn.rawInsert(_insertAdjustmentSql, [
        const Uuid().v4(),
        shopId,
        productId,
        -quantity,
        'supplier_return',
        cleanNote == null
            ? 'Supplier: $supplierName'
            : 'Supplier: $supplierName - $cleanNote',
      ]);
      await txn.rawInsert(_insertPaymentSql, [
        const Uuid().v4(),
        shopId,
        supplierId,
        null,
        'return',
        valuePaisa,
        returnMethod,
        productId,
        quantity,
        cleanNote,
      ]);
      await txn.rawUpdate(_balanceChangeSql, [-valuePaisa, supplierId]);
    });
  }

  /// Purchases with their items, newest first. Pass [supplierId] for one
  /// supplier, or nothing for all suppliers.
  Future<List<Purchase>> purchases({String supplierId = ''}) async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final rows =
        await db.rawQuery(_purchasesSql, [shopId, supplierId, supplierId]);
    final itemRows =
        await db.rawQuery(_purchaseItemsSql, [shopId, supplierId, supplierId]);

    final itemsByPurchase = <String, List<PurchaseItem>>{};
    for (final r in itemRows) {
      final key = r['purchase_id'] as String;
      itemsByPurchase.putIfAbsent(key, () => []).add(PurchaseItem.fromMap(r));
    }
    return rows
        .map((r) => Purchase.fromMap(
              r,
              itemsByPurchase[r['purchase_id'] as String] ?? const [],
            ))
        .toList();
  }

  /// Paid, received and return rows, newest first. Pass [supplierId] for
  /// one supplier, or nothing for all suppliers.
  Future<List<SupplierPayment>> payments({String supplierId = ''}) async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final rows =
        await db.rawQuery(_paymentsSql, [shopId, supplierId, supplierId]);
    return rows.map(SupplierPayment.fromMap).toList();
  }
}
