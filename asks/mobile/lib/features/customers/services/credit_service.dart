import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/features/customers/models/credit_check.dart';

/// Credit engine (paper Step 9, section 7.2): reads the customer's balance
/// and limit, and records an override in AUDIT_LOG ("credit override is
/// always recorded in the Audit Log", paper section 8).
/// SaleService calls [checkIn] and [recordOverride] inside the sale's own
/// database transaction, so the check and the save see the same balance
/// and an override is never saved without its sale (or the other way).
class CreditService {
  // Same name match as SaleService (ignoring case).
  static const _customerSql = '''
SELECT name, current_balance, credit_limit FROM customer
WHERE shop_id = ? AND lower(name) = lower(?) LIMIT 1
''';

  static const _shopSql = 'SELECT shop_id FROM shop LIMIT 1';

  static const _insertAuditSql = '''
INSERT INTO audit_log (audit_id, shop_id, user_id, action, entity_type, entity_id, reason)
VALUES (?, ?, ?, 'credit_override', 'transaction', ?, ?)
''';

  static Future<CreditCheck> checkIn(
    DatabaseExecutor db, {
    required String shopId,
    required String customerName,
    required int newUdhaarPaisa,
  }) async {
    final name = customerName.trim();
    final rows = await db.rawQuery(_customerSql, [shopId, name]);
    if (rows.isEmpty) {
      return CreditCheck(
        customerName: name,
        knownCustomer: false,
        balancePaisa: 0,
        limitPaisa: 0,
        newUdhaarPaisa: newUdhaarPaisa,
      );
    }
    final r = rows.first;
    return CreditCheck(
      customerName: r['name'] as String,
      knownCustomer: true,
      balancePaisa: (r['current_balance'] as num).toInt(),
      limitPaisa: (r['credit_limit'] as num).toInt(),
      newUdhaarPaisa: newUdhaarPaisa,
    );
  }

  /// The check for a sale not saved yet (AI Verification screen).
  Future<CreditCheck> check({
    required String customerName,
    required int newUdhaarPaisa,
  }) async {
    final db = await DbHelper.instance.database;
    final shops = await db.rawQuery(_shopSql);
    final shopId = shops.isEmpty ? '' : shops.first['shop_id'] as String;
    return checkIn(db,
        shopId: shopId,
        customerName: customerName,
        newUdhaarPaisa: newUdhaarPaisa);
  }

  /// One AUDIT_LOG row: who, which sale, and the explanation + reason.
  static Future<void> recordOverride(
    DatabaseExecutor txn, {
    required String shopId,
    required String transactionId,
    required CreditCheck check,
    required CreditOverride override,
  }) async {
    final reason = (override.reason ?? '').trim();
    await txn.rawInsert(_insertAuditSql, [
      const Uuid().v4(),
      shopId,
      override.userId,
      transactionId,
      reason.isEmpty ? check.explanation : '$reason | ${check.explanation}',
    ]);
  }
}
