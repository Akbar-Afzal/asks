import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/features/closing/services/day_lock.dart';
import 'package:asks/features/customers/models/customer_transaction.dart'
    show isSameLocalDay;
import 'package:asks/features/expenses/models/expense_model.dart';
import 'package:asks/features/payments/services/cash_ledger.dart';

/// A readable error that screens can show to the shopkeeper.
class ExpenseException implements Exception {
  final String message;
  const ExpenseException(this.message);

  @override
  String toString() => message;
}

/// Expenses (paper Step 6, Requirement 14).
///
/// INTERPRETATION: table EXPENSE has no payment-method column, so every
/// expense is treated as paid in cash from the drawer and is written to the
/// cash ledger as cash out, in the same database transaction.
/// All SQL is kept in const strings so it can be tested outside Flutter.
class ExpenseService {
  static const _shopSql = 'SELECT shop_id FROM shop LIMIT 1';

  static const _insertSql = '''
INSERT INTO expense (expense_id, shop_id, category, amount, note, created_by)
VALUES (?, ?, ?, ?, ?, ?)
''';

  // This month = the shop's LOCAL calendar month.
  static const _monthSql = '''
SELECT expense_id, category, amount, note, timestamp FROM expense
WHERE shop_id = ?
  AND strftime('%Y-%m', timestamp, 'localtime') = strftime('%Y-%m', 'now', 'localtime')
ORDER BY timestamp DESC, rowid DESC
''';

  // Expenses of local days ?2..?3 (both included), newest first.
  static const _betweenSql = '''
SELECT expense_id, category, amount, note, timestamp FROM expense
WHERE shop_id = ?1
  AND date(timestamp, 'localtime') BETWEEN ?2 AND ?3
ORDER BY timestamp DESC, rowid DESC
''';

  Future<String> _shopId(Database db) async {
    final rows = await db.rawQuery(_shopSql);
    if (rows.isEmpty) {
      throw const ExpenseException('Shop is not registered yet.');
    }
    return rows.first['shop_id'] as String;
  }

  /// Saves an expense and its cash-out line. Returns the new expense id.
  Future<String> addExpense({
    required String category,
    required int amountPaisa,
    String? note,
    String? userId,
  }) async {
    if (!expenseCategories.containsKey(category)) {
      throw const ExpenseException('Please choose what the expense was for.');
    }
    if (amountPaisa <= 0) {
      throw const ExpenseException('Please enter an amount above zero.');
    }
    final cleanNote =
        (note == null || note.trim().isEmpty) ? null : note.trim();

    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final id = const Uuid().v4();

    await db.transaction((txn) async {
      await DayLock.ensureOpen(txn, shopId); // Step 10: Dukaan Band
      await txn.rawInsert(
          _insertSql, [id, shopId, category, amountPaisa, cleanNote, userId]);
      await CashLedger.add(
        txn,
        shopId: shopId,
        direction: CashLedger.cashOut,
        amountPaisa: amountPaisa,
        note: 'Expense: ${expenseCategoryLabel(category)}'
            '${cleanNote == null ? '' : ' - $cleanNote'}',
      );
    });
    return id;
  }

  /// Expenses from [from] to [to] (local days, both included), newest
  /// first: History's "any day / month" view.
  Future<List<Expense>> between(DateTime from, DateTime to) async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final rows =
        await db.rawQuery(_betweenSql, [shopId, _sqlDay(from), _sqlDay(to)]);
    return rows.map(Expense.fromMap).toList();
  }

  static String _sqlDay(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// This month's expenses, newest first, with today's and the month's totals.
  Future<ExpenseSummary> thisMonth() async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final expenses =
        (await db.rawQuery(_monthSql, [shopId])).map(Expense.fromMap).toList();

    final now = DateTime.now();
    var today = 0;
    var month = 0;
    for (final e in expenses) {
      month += e.amountPaisa;
      if (isSameLocalDay(e.time, now)) today += e.amountPaisa;
    }
    return ExpenseSummary(
      todayPaisa: today,
      monthPaisa: month,
      monthExpenses: expenses,
    );
  }
}
