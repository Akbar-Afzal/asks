import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/database/removal.dart';
import 'package:asks/core/session/session.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/features/audit/models/audit_entry.dart';
import 'package:asks/features/audit/services/audit_service.dart';
import 'package:asks/features/customers/models/customer_model.dart';
import 'package:asks/features/customers/models/customer_transaction.dart';

/// A readable error that screens can show to the shopkeeper.
class CustomerException implements Exception {
  final String message;
  const CustomerException(this.message);

  @override
  String toString() => message;
}

/// Customer Khata (paper Step 4): list, add, credit limit, history.
/// All SQL is kept in const strings so it can be tested outside Flutter.
class CustomerService {
  static const _shopSql = 'SELECT shop_id FROM shop LIMIT 1';

  static const _listSql = '''
SELECT customer_id, name, phone, credit_limit, current_balance,
       auto_reminder_days, last_reminder_at, archived
FROM customer
WHERE shop_id = ? AND archived = ?
  AND (? = '' OR instr(lower(name), lower(?)) > 0)
ORDER BY name COLLATE NOCASE
''';

  static const _historyCountSql =
      'SELECT COUNT(*) AS n FROM "transaction" WHERE customer_id = ?';
  static const _deleteSql = 'DELETE FROM customer WHERE customer_id = ?';
  static const _setArchivedSql = '''
UPDATE customer SET archived = ?, auto_reminder_days = 0,
  updated_at = datetime('now')
WHERE customer_id = ?
''';

  static const _getSql = '''
SELECT customer_id, name, phone, credit_limit, current_balance,
       auto_reminder_days, last_reminder_at, archived
FROM customer
WHERE customer_id = ?
''';

  static const _duplicateSql = '''
SELECT archived FROM customer WHERE shop_id = ? AND lower(name) = lower(?) LIMIT 1
''';

  static const _insertSql = '''
INSERT INTO customer (customer_id, shop_id, name, phone, credit_limit, current_balance)
VALUES (?, ?, ?, ?, ?, 0)
''';

  static const _duplicateOtherSql = '''
SELECT 1 FROM customer
WHERE shop_id = ? AND lower(name) = lower(?) AND customer_id <> ? LIMIT 1
''';

  static const _updateDetailsSql = '''
UPDATE customer SET name = ?, phone = ?, updated_at = datetime('now')
WHERE customer_id = ?
''';

  static const _updateLimitSql = '''
UPDATE customer SET credit_limit = ?, updated_at = datetime('now')
WHERE customer_id = ?
''';

  static const _firstUserSql = '''
SELECT user_id FROM user WHERE shop_id = ? ORDER BY created_at LIMIT 1
''';

  static const _transactionsSql = '''
SELECT t.transaction_id, t.type, t.amount, t.status, t.timestamp,
       COALESCE(SUM(CASE WHEN p.method = 'udhaar' THEN p.amount END), 0) AS udhaar
FROM "transaction" t
LEFT JOIN payment p ON p.transaction_id = t.transaction_id
WHERE t.customer_id = ?
GROUP BY t.transaction_id
ORDER BY t.timestamp DESC, t.transaction_id DESC
''';

  static const _itemsSql = '''
SELECT ti.transaction_id, p.name, p.unit, ti.quantity, ti.unit_price,
       ti.line_total
FROM transaction_item ti
JOIN "transaction" t ON t.transaction_id = ti.transaction_id
JOIN product p ON p.product_id = ti.product_id
WHERE t.customer_id = ?
ORDER BY ti.rowid
''';

  Future<String> _shopId(Database db) async {
    final rows = await db.rawQuery(_shopSql);
    if (rows.isEmpty) {
      throw const CustomerException('Shop is not registered yet.');
    }
    return rows.first['shop_id'] as String;
  }

  /// Customers of this shop, optionally filtered by [search] (name).
  /// Archived customers only when [archived] is true.
  Future<List<Customer>> listCustomers(
      {String search = '', bool archived = false}) async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final q = search.trim();
    final rows = await db.rawQuery(_listSql, [shopId, archived ? 1 : 0, q, q]);
    return rows.map(Customer.fromMap).toList();
  }

  /// Removes a customer: deleted when they have no transactions, archived
  /// (history kept) when they have. Refused while the balance is not 0.
  Future<RemoveResult> deleteCustomer(String customerId) async {
    final db = await DbHelper.instance.database;
    return db.transaction((txn) async {
      final rows = await txn.rawQuery(_getSql, [customerId]);
      if (rows.isEmpty) throw const CustomerException('Customer not found.');
      final c = Customer.fromMap(rows.first);
      if (c.balancePaisa > 0) {
        throw CustomerException('${c.name} still owes '
            '${formatRupees(c.balancePaisa)}. Record the payment first.');
      }
      if (c.balancePaisa < 0) {
        throw CustomerException('${c.name} has an advance of '
            '${formatRupees(-c.balancePaisa)}. Settle it first.');
      }
      final n = ((await txn.rawQuery(_historyCountSql, [customerId])).first['n']
              as num)
          .toInt();
      final RemoveResult result;
      if (n == 0) {
        await txn.rawDelete(_deleteSql, [customerId]);
        result = RemoveResult.deleted;
      } else {
        await txn.rawUpdate(_setArchivedSql, [1, customerId]);
        result = RemoveResult.archived;
      }
      await AuditService.record(
        txn,
        userId: Session.userId,
        action: result == RemoveResult.deleted
            ? AuditAction.recordDelete
            : AuditAction.recordArchive,
        entityType: 'customer',
        entityId: customerId,
        reason: 'Customer ${c.name}'
            '${n == 0 ? '' : ' ($n transactions kept)'}',
      );
      return result;
    });
  }

  /// Brings an archived customer back to the Khata list.
  Future<void> restoreCustomer(String customerId) async {
    final db = await DbHelper.instance.database;
    await db.transaction((txn) async {
      final rows = await txn.rawQuery(_getSql, [customerId]);
      if (rows.isEmpty) throw const CustomerException('Customer not found.');
      await txn.rawUpdate(
          "UPDATE customer SET archived = 0, updated_at = datetime('now') "
          'WHERE customer_id = ?',
          [customerId]);
      await AuditService.record(
        txn,
        userId: Session.userId,
        action: AuditAction.recordRestore,
        entityType: 'customer',
        entityId: customerId,
        reason: 'Customer ${rows.first['name']}',
      );
    });
  }

  Future<Customer> getCustomer(String customerId) async {
    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(_getSql, [customerId]);
    if (rows.isEmpty) {
      throw const CustomerException('Customer not found.');
    }
    return Customer.fromMap(rows.first);
  }

  /// Creates a customer with balance 0. Returns the new customer id.
  Future<String> addCustomer({
    required String name,
    String? phone,
    required int creditLimitPaisa,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const CustomerException('Please enter the customer name.');
    }
    if (creditLimitPaisa < 0) {
      throw const CustomerException('Credit limit cannot be negative.');
    }
    final cleanPhone =
        (phone == null || phone.trim().isEmpty) ? null : phone.trim();

    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);

    final duplicate = await db.rawQuery(_duplicateSql, [shopId, cleanName]);
    if (duplicate.isNotEmpty) {
      throw CustomerException(duplicate.first['archived'] == 1
          ? 'This customer is archived. Restore them from Archived.'
          : 'This customer already exists.');
    }

    final id = const Uuid().v4();
    await db.rawInsert(
      _insertSql,
      [id, shopId, cleanName, cleanPhone, creditLimitPaisa],
    );
    return id;
  }

  /// Khata "Edit customer": name, phone and credit limit. Balance and
  /// history stay as they are; the change goes to the Audit Trail.
  Future<void> updateCustomer({
    required String customerId,
    required String name,
    String? phone,
    required int creditLimitPaisa,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const CustomerException('Please enter the customer name.');
    }
    final cleanPhone =
        (phone == null || phone.trim().isEmpty) ? null : phone.trim();
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final rows = await db.rawQuery(_getSql, [customerId]);
    if (rows.isEmpty) throw const CustomerException('Customer not found.');
    final old = rows.first;
    if ((await db.rawQuery(_duplicateOtherSql, [shopId, cleanName, customerId]))
        .isNotEmpty) {
      throw const CustomerException('Another customer has this name.');
    }
    final oldName = old['name'] as String;
    final oldPhone = old['phone'] as String?;
    if (oldName != cleanName || oldPhone != cleanPhone) {
      await db.transaction((txn) async {
        await txn
            .rawUpdate(_updateDetailsSql, [cleanName, cleanPhone, customerId]);
        await AuditService.record(
          txn,
          userId: Session.userId,
          action: AuditAction.customerEdit,
          entityType: 'customer',
          entityId: customerId,
          reason: [
            if (oldName != cleanName) 'name: $oldName -> $cleanName',
            if (oldPhone != cleanPhone)
              'phone: ${oldPhone ?? 'none'} -> ${cleanPhone ?? 'none'}',
          ].join(', '),
        );
      });
    }
    await updateCreditLimit(
        customerId: customerId, creditLimitPaisa: creditLimitPaisa);
  }

  Future<void> updateCreditLimit({
    required String customerId,
    required int creditLimitPaisa,
  }) async {
    if (creditLimitPaisa < 0) {
      throw const CustomerException('Credit limit cannot be negative.');
    }
    final db = await DbHelper.instance.database;
    await db.transaction((txn) async {
      final rows = await txn.rawQuery(_getSql, [customerId]);
      if (rows.isEmpty) throw const CustomerException('Customer not found.');
      final old = (rows.first['credit_limit'] as num).toInt();
      if (old == creditLimitPaisa) return;
      await txn.rawUpdate(_updateLimitSql, [creditLimitPaisa, customerId]);
      // Step 12: a limit change is in the Audit Trail.
      String text(int p) => p > 0 ? formatRupees(p) : 'not set';
      await AuditService.record(
        txn,
        userId: Session.userId,
        action: AuditAction.creditLimitChange,
        entityType: 'customer',
        entityId: customerId,
        reason: '${rows.first['name']}: ${text(old)} -> '
            '${text(creditLimitPaisa)}',
      );
    });
  }

  /// Shop and user for a sale started from the Customer screen: the
  /// logged-in person (Step 12); the shop's first user when nobody is
  /// logged in (service tests).
  Future<({String shopId, String userId})> saleContext() async {
    final me = Session.current;
    if (me != null) return (shopId: me.shopId, userId: me.userId);
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final rows = await db.rawQuery(_firstUserSql, [shopId]);
    if (rows.isEmpty) {
      throw const CustomerException('No user found for this shop.');
    }
    return (shopId: shopId, userId: rows.first['user_id'] as String);
  }

  /// Transaction history of one customer, newest first, each sale with
  /// the products sold.
  Future<List<CustomerTransaction>> transactionsFor(String customerId) async {
    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(_transactionsSql, [customerId]);
    final items = <String, List<SoldItem>>{};
    for (final r in await db.rawQuery(_itemsSql, [customerId])) {
      items
          .putIfAbsent(r['transaction_id'] as String, () => [])
          .add(SoldItem.fromMap(r));
    }
    return [
      for (final r in rows)
        CustomerTransaction.fromMap(
            r, items[r['transaction_id'] as String] ?? const []),
    ];
  }
}
