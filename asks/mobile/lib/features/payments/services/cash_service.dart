import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/session/session.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/features/audit/models/audit_entry.dart';
import 'package:asks/features/audit/services/audit_service.dart';
import 'package:asks/features/closing/services/day_lock.dart';
import 'package:asks/features/payments/models/cash_book.dart';

/// Cash Book (paper Step 6, Requirement 15): opening cash, cash received,
/// cash spent and expected closing cash for today (shop's LOCAL day).
/// All SQL is kept in const strings so it can be tested outside Flutter.
class CashService {
  static const _shopSql = 'SELECT shop_id FROM shop LIMIT 1';

  static const _openingTodaySql = '''
SELECT cash_ledger_id, amount FROM cash_ledger
WHERE shop_id = ? AND direction = 'opening'
  AND date(timestamp, 'localtime') = date('now', 'localtime')
ORDER BY timestamp DESC
LIMIT 1
''';

  static const _updateOpeningSql = '''
UPDATE cash_ledger SET amount = ? WHERE cash_ledger_id = ?
''';

  static const _insertOpeningSql = '''
INSERT INTO cash_ledger (cash_ledger_id, shop_id, transaction_id, direction, amount, note)
VALUES (?, ?, NULL, 'opening', ?, 'Opening cash')
''';

  static const _entriesTodaySql = '''
SELECT direction, amount, note, timestamp FROM cash_ledger
WHERE shop_id = ? AND direction IN ('in', 'out')
  AND date(timestamp, 'localtime') = date('now', 'localtime')
ORDER BY timestamp DESC, rowid DESC
''';

  Future<String> _shopId(Database db) async {
    final rows = await db.rawQuery(_shopSql);
    if (rows.isEmpty) throw StateError('Shop is not registered yet.');
    return rows.first['shop_id'] as String;
  }

  Future<CashBook> today() async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);

    final openingRows = await db.rawQuery(_openingTodaySql, [shopId]);
    final entries = (await db.rawQuery(_entriesTodaySql, [shopId]))
        .map(CashEntry.fromMap)
        .toList();

    var cashIn = 0;
    var cashOut = 0;
    for (final e in entries) {
      if (e.isIn) {
        cashIn += e.amountPaisa;
      } else {
        cashOut += e.amountPaisa;
      }
    }

    return CashBook(
      openingPaisa: openingRows.isEmpty
          ? null
          : (openingRows.first['amount'] as num).toInt(),
      cashInPaisa: cashIn,
      cashOutPaisa: cashOut,
      entries: entries,
    );
  }

  /// Sets today's opening cash. Entering it again corrects today's value
  /// (one opening line per day). Not allowed once the day is closed.
  Future<void> setOpeningCash(int amountPaisa) async {
    if (amountPaisa < 0) {
      throw ArgumentError('Opening cash cannot be negative.');
    }
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);

    await db.transaction((txn) async {
      await DayLock.ensureOpen(txn, shopId); // Step 10: Dukaan Band
      final rows = await txn.rawQuery(_openingTodaySql, [shopId]);
      if (rows.isNotEmpty) {
        final old = (rows.first['amount'] as num).toInt();
        if (old == amountPaisa) return;
        await txn.rawUpdate(
            _updateOpeningSql, [amountPaisa, rows.first['cash_ledger_id']]);
        // Step 12: correcting the opening cash is in the Audit Trail.
        await AuditService.record(
          txn,
          shopId: shopId,
          userId: Session.userId,
          action: AuditAction.openingCashChange,
          entityType: 'cash_ledger',
          entityId: rows.first['cash_ledger_id'] as String,
          reason: '${formatRupees(old)} -> ${formatRupees(amountPaisa)}',
        );
      } else {
        await txn.rawInsert(
            _insertOpeningSql, [const Uuid().v4(), shopId, amountPaisa]);
      }
    });
  }
}
