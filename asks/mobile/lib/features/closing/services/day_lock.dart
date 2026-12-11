import 'package:sqflite/sqflite.dart';

/// Paper section 7.3: after Dukaan Band "the day's record is locked and
/// saved -- it cannot be silently changed afterward".
///
/// USER DECISION (Step 10): on a closed day new money / stock entries are
/// refused; the Owner can reopen the day with the PIN (Audit Log) and close
/// it again. Every service that writes a sale, payment, expense, cash,
/// purchase, supplier payment or stock change calls [ensureOpen] FIRST,
/// inside its own database transaction.
class DayLock {
  static const _closedTodaySql = '''
SELECT 1 FROM closing
WHERE shop_id = ? AND closing_date = date('now', 'localtime') AND confirmed = 1
LIMIT 1
''';

  static Future<bool> isClosedToday(DatabaseExecutor db, String shopId) async =>
      (await db.rawQuery(_closedTodaySql, [shopId])).isNotEmpty;

  static Future<void> ensureOpen(DatabaseExecutor db, String shopId) async {
    if (await isClosedToday(db, shopId)) throw const DayClosedException();
  }
}

class DayClosedException implements Exception {
  const DayClosedException();

  String get message => 'Day Summary: today is closed. The Owner can reopen it '
      'on the Day Summary screen.';

  @override
  String toString() => message;
}
