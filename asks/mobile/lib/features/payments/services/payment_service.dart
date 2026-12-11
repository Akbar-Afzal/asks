import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/features/closing/services/day_lock.dart';
import 'package:asks/features/payments/models/payments_overview.dart';
import 'package:asks/features/payments/services/cash_ledger.dart';

/// A readable error that screens can show to the shopkeeper.
class PaymentException implements Exception {
  final String message;
  const PaymentException(this.message);

  @override
  String toString() => message;
}

/// Payments (paper Step 6, Requirement 6, Screens 6 and 9).
///
/// A customer paying back Udhaar is saved as a TRANSACTION of type 'payment'
/// with one PAYMENT row (the method), and lowers customer.current_balance.
/// A cash payment also goes into the cash ledger. All of it is one database
/// transaction. All SQL is kept in const strings so it can be tested outside
/// Flutter.
class PaymentService {
  static const _shopSql = 'SELECT shop_id FROM shop LIMIT 1';

  static const _customerSql = '''
SELECT name, current_balance FROM customer WHERE customer_id = ?
''';

  static const _insertTransactionSql = '''
INSERT INTO "transaction" (transaction_id, shop_id, customer_id, type, amount, status, created_by)
VALUES (?, ?, ?, 'payment', ?, 'active', ?)
''';

  static const _insertPaymentSql = '''
INSERT INTO payment (payment_id, transaction_id, method, amount) VALUES (?, ?, ?, ?)
''';

  static const _lowerBalanceSql = '''
UPDATE customer SET current_balance = current_balance - ?, updated_at = datetime('now')
WHERE customer_id = ?
''';

  // "Today" is the shop's LOCAL day, like the Dashboard.
  static const _receivedTodaySql = '''
SELECT p.method AS method, COALESCE(SUM(p.amount), 0) AS total
FROM payment p
JOIN "transaction" t ON t.transaction_id = p.transaction_id
WHERE t.shop_id = ? AND t.type IN ('sale', 'payment') AND t.status = 'active'
  AND date(t.timestamp, 'localtime') = date('now', 'localtime')
GROUP BY p.method
''';

  static const _recoveredTodaySql = '''
SELECT COALESCE(SUM(amount), 0) AS total
FROM "transaction"
WHERE shop_id = ? AND type = 'payment' AND status = 'active'
  AND date(timestamp, 'localtime') = date('now', 'localtime')
''';

  static const _entriesTodaySql = '''
SELECT t.transaction_id, t.type, c.name AS customer_name, p.method, p.amount, t.timestamp
FROM payment p
JOIN "transaction" t ON t.transaction_id = p.transaction_id
LEFT JOIN customer c ON c.customer_id = t.customer_id
WHERE t.shop_id = ? AND t.type IN ('sale', 'payment') AND t.status = 'active'
  AND date(t.timestamp, 'localtime') = date('now', 'localtime')
ORDER BY t.timestamp DESC, p.rowid DESC
''';

  // Payment history: every PAYMENT row in a LOCAL date range, reversed
  // ones included (shown crossed out, not counted).
  static const _historySql = '''
SELECT t.transaction_id, t.type, t.status, c.name AS customer_name, p.method, p.amount, t.timestamp
FROM payment p
JOIN "transaction" t ON t.transaction_id = p.transaction_id
LEFT JOIN customer c ON c.customer_id = t.customer_id
WHERE t.shop_id = ? AND t.type IN ('sale', 'payment')
  AND t.status IN ('active', 'reversed')
  AND date(t.timestamp, 'localtime') BETWEEN ? AND ?
ORDER BY t.timestamp DESC, p.rowid DESC
LIMIT 1000
''';

  static String _day(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Payment history from [from] to [to] (local days, both included; null =
  /// no limit). [method] (cash | easypaisa | jazzcash | bank | udhaar),
  /// [type] (sale | payment) and [search] (customer name) narrow it down.
  Future<PaymentHistory> history({
    DateTime? from,
    DateTime? to,
    String? method,
    String? type,
    String search = '',
  }) async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final rows = await db.rawQuery(_historySql, [
      shopId,
      from == null ? '0001-01-01' : _day(from),
      to == null ? '9999-12-31' : _day(to),
    ]);
    final s = search.trim().toLowerCase();
    return PaymentHistory([
      for (final e in rows.map(PaymentEntry.fromMap))
        if ((method == null || e.method == method) &&
            (type == null || e.type == type) &&
            (s.isEmpty || (e.customerName ?? '').toLowerCase().contains(s)))
          e,
    ]);
  }

  Future<String> _shopId(Database db) async {
    final rows = await db.rawQuery(_shopSql);
    if (rows.isEmpty) {
      throw const PaymentException('Shop is not registered yet.');
    }
    return rows.first['shop_id'] as String;
  }

  /// Customer pays back Udhaar. The amount cannot be more than the
  /// customer's balance. Returns the new transaction id.
  Future<String> recordCustomerPayment({
    required String customerId,
    required int amountPaisa,
    required String method,
    String? userId,
  }) async {
    if (amountPaisa <= 0) {
      throw const PaymentException('Please enter an amount above zero.');
    }
    if (!receiveMethods.contains(method)) {
      throw const PaymentException('Please choose how the customer paid.');
    }

    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final transactionId = const Uuid().v4();

    await db.transaction((txn) async {
      await DayLock.ensureOpen(txn, shopId); // Step 10: Dukaan Band
      final rows = await txn.rawQuery(_customerSql, [customerId]);
      if (rows.isEmpty) {
        throw const PaymentException('Customer not found.');
      }
      final name = rows.first['name'] as String;
      final balance = (rows.first['current_balance'] as num).toInt();
      if (balance <= 0) {
        throw PaymentException('$name has no Udhaar to pay.');
      }
      if (amountPaisa > balance) {
        throw PaymentException('Balance is only ${formatRupees(balance)}.');
      }

      await txn.rawInsert(_insertTransactionSql,
          [transactionId, shopId, customerId, amountPaisa, userId]);
      await txn.rawInsert(_insertPaymentSql,
          [const Uuid().v4(), transactionId, method, amountPaisa]);
      await txn.rawUpdate(_lowerBalanceSql, [amountPaisa, customerId]);

      if (method == 'cash') {
        await CashLedger.add(
          txn,
          shopId: shopId,
          direction: CashLedger.cashIn,
          amountPaisa: amountPaisa,
          transactionId: transactionId,
          note: 'Udhaar payment: $name',
        );
      }
    });
    return transactionId;
  }

  /// Paper Screen 9: today's money split by method.
  Future<PaymentsOverview> todayOverview() async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);

    final byMethod = <String, int>{
      for (final r in await db.rawQuery(_receivedTodaySql, [shopId]))
        r['method'] as String: (r['total'] as num).toInt(),
    };
    final recoveredRows = await db.rawQuery(_recoveredTodaySql, [shopId]);
    final entryRows = await db.rawQuery(_entriesTodaySql, [shopId]);

    return PaymentsOverview(
      receivedByMethod: {
        for (final m in receiveMethods) m: byMethod[m] ?? 0,
      },
      udhaarGiven: byMethod['udhaar'] ?? 0,
      udhaarRecovered: (recoveredRows.first['total'] as num).toInt(),
      entries: entryRows.map(PaymentEntry.fromMap).toList(),
    );
  }
}
