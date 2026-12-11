// ASKS — Transaction reversal (paper Step 12; Req. 24 "who reversed a
// transaction"). Owner only. Nothing is deleted: the transaction's status
// becomes 'reversed', so reports, Khata and the Dashboard stop counting it,
// and its effects are undone in ONE database transaction:
//   sale    : stock comes back, the Udhaar part leaves the customer's
//             balance, the cash part leaves the drawer (cash ledger 'out')
//   payment : the amount goes back on the customer's balance, a cash
//             payment leaves the drawer
// Easypaisa / JazzCash / Bank money is not in the drawer; giving it back is
// done outside the app and the audit reason says so.

import '../../../core/database/db_helper.dart';
import '../../../core/utils/money.dart';
import '../../audit/models/audit_entry.dart';
import '../../audit/services/audit_service.dart';
import '../../auth/models/user_model.dart';
import '../../closing/services/day_lock.dart';
import '../../payments/services/cash_ledger.dart';

const _transactionSql = '''
SELECT t.transaction_id, t.shop_id, t.customer_id, t.type, t.amount, t.status,
       c.name AS customer_name
FROM "transaction" t
LEFT JOIN customer c ON c.customer_id = t.customer_id
WHERE t.transaction_id = ?
''';
const _paymentsSql =
    'SELECT method, amount FROM payment WHERE transaction_id = ?';
const _itemsSql =
    'SELECT product_id, quantity FROM transaction_item WHERE transaction_id = ?';
const _addStockSql =
    "UPDATE product SET stock_quantity = ROUND(stock_quantity + ?, 3), updated_at = datetime('now') WHERE product_id = ?";
const _balanceSql =
    "UPDATE customer SET current_balance = current_balance + ?, updated_at = datetime('now') WHERE customer_id = ?";
const _reverseSql =
    "UPDATE \"transaction\" SET status = 'reversed' WHERE transaction_id = ? AND status = 'active'";

class ReversalException implements Exception {
  final String message;
  const ReversalException(this.message);

  @override
  String toString() => message;
}

class ReversalService {
  /// Reverses one active sale or Udhaar payment. [owner] must be the Owner
  /// (screens ask for the Owner's PIN); [reason] is required.
  Future<void> reverse({
    required String transactionId,
    required UserModel owner,
    required String reason,
  }) async {
    if (!owner.isOwner) {
      throw const ReversalException(
          'Only the Owner can reverse a transaction.');
    }
    final why = reason.trim();
    if (why.isEmpty) {
      throw const ReversalException('Please write why it is reversed.');
    }

    final db = await DbHelper.instance.database;
    await db.transaction((txn) async {
      final rows = await txn.rawQuery(_transactionSql, [transactionId]);
      if (rows.isEmpty) throw const ReversalException('Transaction not found.');
      final t = rows.first;
      final shopId = t['shop_id'] as String;
      await DayLock.ensureOpen(txn, shopId); // Step 10: Dukaan Band
      if (t['status'] != 'active') {
        throw const ReversalException('This transaction is already reversed.');
      }
      final type = t['type'] as String;
      if (type != 'sale' && type != 'payment') {
        throw const ReversalException(
            'Only sales and Udhaar payments can be reversed.');
      }
      final customerId = t['customer_id'] as String?;
      final name = t['customer_name'] as String?;

      final byMethod = <String, int>{};
      for (final p in await txn.rawQuery(_paymentsSql, [transactionId])) {
        final m = p['method'] as String;
        byMethod[m] = (byMethod[m] ?? 0) + (p['amount'] as num).toInt();
      }
      final cash = byMethod['cash'] ?? 0;
      final digital = byMethod.entries
          .where((e) => e.key != 'cash' && e.key != 'udhaar' && e.value > 0)
          .map((e) => '${e.key} ${formatRupees(e.value)}')
          .toList();

      if (type == 'sale') {
        for (final i in await txn.rawQuery(_itemsSql, [transactionId])) {
          await txn.rawUpdate(_addStockSql, [i['quantity'], i['product_id']]);
        }
        final udhaar = byMethod['udhaar'] ?? 0;
        if (udhaar > 0 && customerId != null) {
          await txn.rawUpdate(_balanceSql, [-udhaar, customerId]);
        }
      } else if (customerId != null) {
        await txn
            .rawUpdate(_balanceSql, [(t['amount'] as num).toInt(), customerId]);
      }

      await CashLedger.add(
        txn,
        shopId: shopId,
        direction: CashLedger.cashOut,
        amountPaisa: cash,
        transactionId: transactionId,
        note: 'Reversal: ${type == 'sale' ? 'Sale' : 'Udhaar payment'}'
            '${name == null ? '' : ' $name'}',
      );
      await txn.rawUpdate(_reverseSql, [transactionId]);

      await AuditService.record(
        txn,
        shopId: shopId,
        userId: owner.userId,
        action: AuditAction.transactionReversal,
        entityType: 'transaction',
        entityId: transactionId,
        reason: '$why | ${type == 'sale' ? 'Sale' : 'Udhaar payment'} '
            '${formatRupees((t['amount'] as num).toInt())}'
            '${name == null ? '' : ' ($name)'}'
            '${digital.isEmpty ? '' : ' | give back outside the app: ${digital.join(', ')}'}',
      );
    });
  }
}
