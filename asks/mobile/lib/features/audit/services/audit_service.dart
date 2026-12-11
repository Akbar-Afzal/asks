// ASKS — Audit Trail (paper Step 12, Req. 24): every override, reversal,
// limit change, day close/reopen, stock adjustment and staff change keeps
// who did it, when, and why. Rows are only ever added, never changed.

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/db_helper.dart';
import '../models/audit_entry.dart';

class AuditService {
  static const _insertSql = '''
INSERT INTO audit_log (audit_id, shop_id, user_id, action, entity_type, entity_id, reason)
VALUES (?, ?, ?, ?, ?, ?, ?)
''';

  static const _shopSql = 'SELECT shop_id FROM shop LIMIT 1';

  static const _listSql = '''
SELECT a.audit_id, a.action, a.entity_type, a.entity_id, a.reason,
       a.timestamp, u.name AS user_name
FROM audit_log a
LEFT JOIN user u ON u.user_id = a.user_id
WHERE a.shop_id = ? AND (? IS NULL OR a.action = ?)
ORDER BY a.timestamp DESC, a.rowid DESC
LIMIT ?
''';

  /// Adds one row inside the caller's transaction ([db] may be a txn).
  /// [shopId] null = the shop on this phone.
  static Future<void> record(
    DatabaseExecutor db, {
    String? shopId,
    required String? userId,
    required String action,
    required String entityType,
    String? entityId,
    String? reason,
  }) async {
    var shop = shopId;
    if (shop == null) {
      final rows = await db.rawQuery(_shopSql);
      if (rows.isEmpty) throw StateError('Shop is not registered yet.');
      shop = rows.first['shop_id'] as String;
    }
    final why = reason?.trim();
    await db.rawInsert(_insertSql, [
      const Uuid().v4(),
      shop,
      userId,
      action,
      entityType,
      entityId,
      (why == null || why.isEmpty) ? null : why,
    ]);
  }

  /// Newest first; [action] null = all.
  Future<List<AuditEntry>> list({String? action, int limit = 300}) async {
    final db = await DbHelper.instance.database;
    final shop = await db.rawQuery(_shopSql);
    if (shop.isEmpty) return const [];
    final rows = await db
        .rawQuery(_listSql, [shop.first['shop_id'], action, action, limit]);
    return rows.map(AuditEntry.fromMap).toList();
  }
}
