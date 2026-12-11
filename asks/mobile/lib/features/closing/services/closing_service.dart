import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/closing/models/closing_summary.dart';
import 'package:asks/features/closing/services/day_lock.dart';
import 'package:asks/features/reports/models/financials.dart';
import 'package:asks/features/reports/services/report_service.dart';

/// A readable error that screens can show to the shopkeeper.
class ClosingException implements Exception {
  final String message;
  const ClosingException(this.message);

  @override
  String toString() => message;
}

/// Dukaan Band (paper Step 10, Requirement 20, Screen 11, section 7.3):
/// today's summary, the actual cash counted, shortage / surplus, and
/// CONFIRM & CLOSE, which saves one CLOSING row and locks the day
/// ([DayLock]). The Owner can reopen it with the PIN; closing and
/// reopening are both written to AUDIT_LOG, so the history is never lost.
/// All SQL is kept in const strings so it can be tested outside Flutter.
class ClosingService {
  static const _shopSql = 'SELECT shop_id FROM shop LIMIT 1';

  static const _openingTodaySql = '''
SELECT amount FROM cash_ledger
WHERE shop_id = ? AND direction = 'opening'
  AND date(timestamp, 'localtime') = date('now', 'localtime')
ORDER BY timestamp DESC
LIMIT 1
''';

  static const _todayRecordSql = '''
SELECT * FROM closing
WHERE shop_id = ? AND closing_date = date('now', 'localtime')
''';

  static const _insertSql = '''
INSERT INTO closing (closing_id, shop_id, closing_date, total_sales, opening_cash,
  expected_cash, actual_cash, difference, new_udhaar, udhaar_recovered,
  total_expenses, confirmed, confirmed_at)
VALUES (?, ?, date('now', 'localtime'), ?, ?, ?, ?, ?, ?, ?, ?, 1, datetime('now'))
''';

  // A reopened day keeps its row (UNIQUE shop + date); closing again
  // writes the new figures into it.
  static const _updateSql = '''
UPDATE closing SET total_sales = ?, opening_cash = ?, expected_cash = ?,
  actual_cash = ?, difference = ?, new_udhaar = ?, udhaar_recovered = ?,
  total_expenses = ?, confirmed = 1, confirmed_at = datetime('now')
WHERE closing_id = ?
''';

  static const _reopenSql = '''
UPDATE closing SET confirmed = 0, confirmed_at = NULL WHERE closing_id = ?
''';

  static const _recentSql = '''
SELECT * FROM closing WHERE shop_id = ? AND confirmed = 1
ORDER BY closing_date DESC LIMIT ?
''';

  static const _auditSql = '''
INSERT INTO audit_log (audit_id, shop_id, user_id, action, entity_type, entity_id, reason)
VALUES (?, ?, ?, ?, 'closing', ?, ?)
''';

  Future<String> _shopId(DatabaseExecutor db) async {
    final rows = await db.rawQuery(_shopSql);
    if (rows.isEmpty) throw StateError('Shop is not registered yet.');
    return rows.first['shop_id'] as String;
  }

  Future<ClosingSummary> _summary(DatabaseExecutor db, String shopId) async {
    final opening = await db.rawQuery(_openingTodaySql, [shopId]);
    return ClosingSummary(
      day: await ReportService().forPeriod(ReportPeriod.today(), db: db),
      openingPaisa:
          opening.isEmpty ? null : (opening.first['amount'] as num).toInt(),
    );
  }

  Future<ClosingSummary> todaySummary() async {
    final db = await DbHelper.instance.database;
    return _summary(db, await _shopId(db));
  }

  /// Today's CLOSING row (closed, or reopened), or null.
  Future<ClosingRecord?> todayRecord() async {
    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(_todayRecordSql, [await _shopId(db)]);
    return rows.isEmpty ? null : ClosingRecord.fromMap(rows.first);
  }

  Future<bool> isClosedToday() async {
    final db = await DbHelper.instance.database;
    return DayLock.isClosedToday(db, await _shopId(db));
  }

  /// CONFIRM & CLOSE. The figures are taken again inside the database
  /// transaction, so the saved row is exactly what the day holds.
  Future<ClosingRecord> closeToday({
    required int actualCashPaisa,
    String? userId,
  }) async {
    if (actualCashPaisa < 0) {
      throw const ClosingException('Actual cash cannot be negative.');
    }
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);

    late ClosingRecord saved;
    await db.transaction((txn) async {
      final existing = await txn.rawQuery(_todayRecordSql, [shopId]);
      if (existing.isNotEmpty && (existing.first['confirmed'] as num) == 1) {
        throw const ClosingException('Today is already closed.');
      }
      final s = await _summary(txn, shopId);
      final d = s.day;
      final figures = [
        d.salesPaisa,
        s.openingPaisa ?? 0,
        s.expectedPaisa,
        actualCashPaisa,
        s.differenceFor(actualCashPaisa),
        d.udhaarGivenPaisa,
        d.udhaarRecoveredPaisa,
        d.expensesPaisa,
      ];
      final String closingId;
      if (existing.isEmpty) {
        closingId = const Uuid().v4();
        await txn.rawInsert(_insertSql, [closingId, shopId, ...figures]);
      } else {
        closingId = existing.first['closing_id'] as String;
        await txn.rawUpdate(_updateSql, [...figures, closingId]);
      }
      await txn.rawInsert(_auditSql, [
        const Uuid().v4(),
        shopId,
        userId,
        'day_close',
        closingId,
        'Expected ${formatRupees(s.expectedPaisa)}, actual '
            '${formatRupees(actualCashPaisa)}, '
            '${differenceLabel(s.differenceFor(actualCashPaisa), formatRupees)}',
      ]);
      saved = ClosingRecord.fromMap(
          (await txn.rawQuery(_todayRecordSql, [shopId])).first);
    });
    return saved;
  }

  /// Owner only (user decision): the Owner's PIN reopens today. The old
  /// figures go into AUDIT_LOG with the reason. Returns false for a wrong
  /// PIN or a PIN that is not the Owner's.
  Future<bool> reopenToday({required String pin, String? reason}) async {
    final owner = await AuthService().authorizeOwner(pin);
    if (owner == null) return false;

    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    await db.transaction((txn) async {
      final rows = await txn.rawQuery(_todayRecordSql, [shopId]);
      if (rows.isEmpty || (rows.first['confirmed'] as num) != 1) {
        throw const ClosingException('Today is not closed.');
      }
      final old = ClosingRecord.fromMap(rows.first);
      await txn.rawUpdate(_reopenSql, [old.id]);
      final why = (reason ?? '').trim();
      await txn.rawInsert(_auditSql, [
        const Uuid().v4(),
        shopId,
        owner.userId,
        'day_reopen',
        old.id,
        '${why.isEmpty ? '' : '$why | '}Was closed with expected '
            '${formatRupees(old.expectedPaisa)}, actual '
            '${formatRupees(old.actualPaisa)}, '
            '${differenceLabel(old.differencePaisa, formatRupees)}',
      ]);
    });
    return true;
  }

  /// Closed days, newest first (the cash report's closing history).
  Future<List<ClosingRecord>> recentClosings({int limit = 30}) async {
    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(_recentSql, [await _shopId(db), limit]);
    return rows.map(ClosingRecord.fromMap).toList();
  }
}
