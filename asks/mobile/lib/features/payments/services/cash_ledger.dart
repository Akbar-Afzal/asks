import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Cash drawer book (paper Step 6, Requirement 15, table CASH_LEDGER).
///
/// Only CASH is written here; Easypaisa, JazzCash and Bank never touch the
/// drawer. Every write runs inside the caller's database transaction, so the
/// ledger line is saved together with the sale / payment / expense that
/// caused it, or not at all.
///
/// direction:
///   opening - cash in the drawer when the day starts (one per local day)
///   in      - cash came into the drawer (sale, Udhaar payment, supplier gave)
///   out     - cash left the drawer (expense, supplier paid)
///
/// Expected cash for a day = opening + in - out.
class CashLedger {
  static const opening = 'opening';
  static const cashIn = 'in';
  static const cashOut = 'out';

  static const _insertSql = '''
INSERT INTO cash_ledger (cash_ledger_id, shop_id, transaction_id, direction, amount, note)
VALUES (?, ?, ?, ?, ?, ?)
''';

  /// Adds one ledger line. Does nothing for a zero amount.
  static Future<void> add(
    DatabaseExecutor db, {
    required String shopId,
    required String direction,
    required int amountPaisa,
    String? transactionId,
    String? note,
  }) async {
    if (amountPaisa <= 0) return;
    await db.rawInsert(_insertSql, [
      const Uuid().v4(),
      shopId,
      transactionId,
      direction,
      amountPaisa,
      note,
    ]);
  }
}
