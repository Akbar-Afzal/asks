// ASKS — Sale service (Step 3: manual transaction entry)
//
// Ek sale ke saare hisse (customer, products, transaction, items,
// payments, udhaar balance) EK database transaction mein save hote hain:
// ya sab save hoga ya kuch bhi nahi.
// Step 9: Udhaar limit se upar ho to sale ruk jati hai (CreditBlockedException)
// jab tak Owner / Shopkeeper override na de; override AUDIT_LOG mein jata hai.

import 'package:uuid/uuid.dart';
import '../../../core/database/db_helper.dart';
import '../../closing/services/day_lock.dart';
import '../../customers/models/credit_check.dart';
import '../../customers/services/credit_service.dart';
import '../../payments/services/cash_ledger.dart';
import '../models/sale_item_input.dart';

const _findCustomerSql =
    'SELECT customer_id FROM customer WHERE shop_id = ? AND lower(name) = lower(?) LIMIT 1';
const _insertCustomerSql =
    'INSERT INTO customer (customer_id, shop_id, name) VALUES (?, ?, ?)';
const _findProductSql =
    'SELECT product_id FROM product WHERE shop_id = ? AND lower(name) = lower(?) LIMIT 1';
const _insertProductSql =
    'INSERT INTO product (product_id, shop_id, name, unit, price) VALUES (?, ?, ?, ?, ?)';
const _insertTransactionSql =
    'INSERT INTO "transaction" (transaction_id, shop_id, customer_id, type, amount, status, created_by) VALUES (?, ?, ?, ?, ?, ?, ?)';
const _insertItemSql =
    'INSERT INTO transaction_item (transaction_item_id, transaction_id, product_id, quantity, unit_price, line_total) VALUES (?, ?, ?, ?, ?, ?)';
const _insertPaymentSql =
    'INSERT INTO payment (payment_id, transaction_id, method, amount) VALUES (?, ?, ?, ?)';
// Step 5A: sale se stock kam hota hai, 0 se neeche nahi; sale kabhi nahi rukti.
const _reduceStockSql =
    "UPDATE product SET stock_quantity = MAX(0, ROUND(stock_quantity - ?, 3)), updated_at = datetime('now') WHERE product_id = ?";
// An archived customer / product used again in a sale is back in the lists.
const _unarchiveCustomerSql =
    'UPDATE customer SET archived = 0 WHERE customer_id = ? AND archived = 1';
const _unarchiveProductSql =
    'UPDATE product SET archived = 0 WHERE product_id = ? AND archived = 1';
const _addBalanceSql =
    "UPDATE customer SET current_balance = current_balance + ?, updated_at = datetime('now') WHERE customer_id = ?";

class SaleService {
  final _uuid = const Uuid();

  /// [payments]: method -> paise, sirf wo jin ka amount 0 se zyada ho.
  /// Methods: 'cash' | 'easypaisa' | 'jazzcash' | 'bank' | 'udhaar'.
  /// [creditOverride]: needed only when the Udhaar goes above the
  /// customer's credit limit (Step 9). Returns the new transaction id.
  Future<String> saveSale({
    required String shopId,
    required String userId,
    String? customerName,
    required List<SaleItemInput> items,
    required Map<String, int> payments,
    CreditOverride? creditOverride,
  }) async {
    if (items.isEmpty) throw ArgumentError('Add at least one item');

    final total = items.fold<int>(0, (sum, i) => sum + i.lineTotalPaisa);
    final paid = payments.values.fold<int>(0, (sum, p) => sum + p);
    if (total <= 0) throw ArgumentError('Total must be more than zero');
    if (paid != total) throw ArgumentError('Payments must add up to the total');

    final udhaar = payments['udhaar'] ?? 0;
    final name = (customerName ?? '').trim();
    if (udhaar > 0 && name.isEmpty) {
      throw ArgumentError('Udhaar needs a customer name');
    }

    final db = await DbHelper.instance.database;
    final transactionId = _uuid.v4();

    await db.transaction((txn) async {
      await DayLock.ensureOpen(txn, shopId); // Step 10: Dukaan Band
      // Step 9: credit check isi transaction mein, taake wahi balance dekha jaye
      // jo save hoga.
      CreditCheck? blockedCheck;
      if (udhaar > 0) {
        final check = await CreditService.checkIn(txn,
            shopId: shopId, customerName: name, newUdhaarPaisa: udhaar);
        if (check.isBlocked) {
          if (creditOverride == null) throw CreditBlockedException(check);
          blockedCheck = check;
        }
      }

      // Customer: pehle se hai to wahi, warna naya (Khata screen Step 4 mein aayegi).
      String? customerId;
      if (name.isNotEmpty) {
        final found = await txn.rawQuery(_findCustomerSql, [shopId, name]);
        if (found.isNotEmpty) {
          customerId = found.first['customer_id'] as String;
          await txn.rawUpdate(_unarchiveCustomerSql, [customerId]);
        } else {
          customerId = _uuid.v4();
          await txn.rawInsert(_insertCustomerSql, [customerId, shopId, name]);
        }
      }

      await txn.rawInsert(_insertTransactionSql, [
        transactionId,
        shopId,
        customerId,
        'sale',
        total,
        'active',
        userId,
      ]);

      // Items: product pehle se hai to wahi, warna naya (Inventory screen Step 5).
      for (final item in items) {
        final foundProduct =
            await txn.rawQuery(_findProductSql, [shopId, item.name]);
        final String productId;
        if (foundProduct.isNotEmpty) {
          productId = foundProduct.first['product_id'] as String;
          await txn.rawUpdate(_unarchiveProductSql, [productId]);
        } else {
          productId = _uuid.v4();
          await txn.rawInsert(_insertProductSql, [
            productId,
            shopId,
            item.name,
            item.unit,
            item.unitPricePaisa,
          ]);
        }
        await txn.rawInsert(_insertItemSql, [
          _uuid.v4(),
          transactionId,
          productId,
          item.quantity,
          item.unitPricePaisa,
          item.lineTotalPaisa,
        ]);
        await txn.rawUpdate(_reduceStockSql, [item.quantity, productId]);
      }

      for (final entry in payments.entries) {
        if (entry.value > 0) {
          await txn.rawInsert(_insertPaymentSql,
              [_uuid.v4(), transactionId, entry.key, entry.value]);
        }
      }

      if (udhaar > 0 && customerId != null) {
        await txn.rawUpdate(_addBalanceSql, [udhaar, customerId]);
      }

      if (blockedCheck != null) {
        await CreditService.recordOverride(txn,
            shopId: shopId,
            transactionId: transactionId,
            check: blockedCheck,
            override: creditOverride!);
      }

      // Step 6: sale ka cash hissa drawer mein aaya (Cash Book).
      await CashLedger.add(
        txn,
        shopId: shopId,
        direction: CashLedger.cashIn,
        amountPaisa: payments['cash'] ?? 0,
        transactionId: transactionId,
        note: name.isEmpty ? 'Sale' : 'Sale: $name',
      );
    });

    return transactionId;
  }
}
