// ASKS — Builds the accounting cycle of a period from the shop's records:
// one journal entry per sale, Udhaar payment, expense, purchase, supplier
// payment / receipt / return and stock change. Read only.

import 'package:sqflite/sqflite.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/features/customers/models/customer_transaction.dart'
    show parseDbTimestamp;
import 'package:asks/features/accounting/models/accounting.dart';
import 'package:asks/features/expenses/models/expense_model.dart'
    show expenseCategoryLabel;
import 'package:asks/features/reports/models/financials.dart';
import 'package:asks/features/reports/services/report_service.dart';

class AccountingService {
  static const _shopSql = 'SELECT shop_id FROM shop LIMIT 1';

  static const _txSql = '''
SELECT t.transaction_id, t.type, t.amount, t.timestamp, c.name AS customer
FROM "transaction" t
LEFT JOIN customer c ON c.customer_id = t.customer_id
WHERE t.shop_id = ? AND t.status = 'active' AND t.type IN ('sale', 'payment')
  AND date(t.timestamp, 'localtime') BETWEEN ? AND ?
''';

  static const _txPaymentsSql = '''
SELECT p.transaction_id, p.method, p.amount
FROM payment p JOIN "transaction" t ON t.transaction_id = p.transaction_id
WHERE t.shop_id = ? AND t.status = 'active' AND t.type IN ('sale', 'payment')
  AND date(t.timestamp, 'localtime') BETWEEN ? AND ?
''';

  static const _txItemsSql = '''
SELECT ti.transaction_id, ti.product_id, ti.quantity
FROM transaction_item ti JOIN "transaction" t
  ON t.transaction_id = ti.transaction_id
WHERE t.shop_id = ? AND t.status = 'active' AND t.type = 'sale'
  AND date(t.timestamp, 'localtime') BETWEEN ? AND ?
''';

  static const _expensesSql = '''
SELECT category, amount, note, timestamp FROM expense
WHERE shop_id = ? AND date(timestamp, 'localtime') BETWEEN ? AND ?
''';

  static const _purchasesSql = '''
SELECT p.total_cost, p.timestamp, s.name AS supplier
FROM purchase p JOIN supplier s ON s.supplier_id = p.supplier_id
WHERE p.shop_id = ? AND date(p.timestamp, 'localtime') BETWEEN ? AND ?
''';

  static const _supplierMoneySql = '''
SELECT sp.direction, sp.method, sp.amount, sp.timestamp, s.name AS supplier
FROM supplier_payment sp JOIN supplier s ON s.supplier_id = sp.supplier_id
WHERE sp.shop_id = ? AND date(sp.timestamp, 'localtime') BETWEEN ? AND ?
''';

  // Stock changes that are not a sale, purchase or supplier return.
  static const _stockSql = '''
SELECT a.product_id, a.quantity_change, a.reason, a.timestamp,
       p.name, p.price
FROM stock_adjustment a JOIN product p ON p.product_id = a.product_id
WHERE a.shop_id = ?
  AND a.reason IN ('stock_in', 'damaged', 'expired', 'correction')
  AND date(a.timestamp, 'localtime') BETWEEN ? AND ?
''';

  static int _int(Object? v) => (v as num?)?.toInt() ?? 0;
  static double _num(Object? v) => (v as num?)?.toDouble() ?? 0;
  static DateTime _time(Object? v) => parseDbTimestamp(v as String);

  /// The book and the report figures it was built from.
  Future<(AccountingBook, ReportData)> load(ReportPeriod period,
      {DatabaseExecutor? db}) async {
    final d = db ?? await DbHelper.instance.database;
    final report = await ReportService().forPeriod(period, db: d);
    final shopRows = await d.rawQuery(_shopSql);
    if (shopRows.isEmpty) throw StateError('Shop is not registered yet.');
    final shopId = shopRows.first['shop_id'] as String;
    final args = [shopId, period.fromSql, period.toSql];
    final costs = await ReportService.latestCosts(d, shopId);

    final payments = <String, Map<String, int>>{};
    for (final r in await d.rawQuery(_txPaymentsSql, args)) {
      final m = payments.putIfAbsent(r['transaction_id'] as String, () => {});
      final method = r['method'] as String;
      m[method] = (m[method] ?? 0) + _int(r['amount']);
    }
    final cost = <String, int>{};
    for (final r in await d.rawQuery(_txItemsSql, args)) {
      final c = costs[r['product_id'] as String];
      if (c == null) continue;
      final id = r['transaction_id'] as String;
      cost[id] = (cost[id] ?? 0) + (_num(r['quantity']) * c).round();
    }

    final regular = <JournalEntry?>[
      for (final r in await d.rawQuery(_txSql, args))
        r['type'] == 'sale'
            ? saleEntry(
                _time(r['timestamp']),
                r['customer'] as String?,
                _int(r['amount']),
                payments[r['transaction_id']] ?? const {},
                cost[r['transaction_id']] ?? 0)
            : customerPaymentEntry(
                _time(r['timestamp']),
                r['customer'] as String?,
                payments[r['transaction_id']] ?? {'cash': _int(r['amount'])}),
      for (final r in await d.rawQuery(_expensesSql, args))
        expenseEntry(
            _time(r['timestamp']),
            r['category'] as String,
            expenseCategoryLabel(r['category'] as String),
            _int(r['amount']),
            r['note'] as String?),
      for (final r in await d.rawQuery(_purchasesSql, args))
        purchaseEntry(_time(r['timestamp']), r['supplier'] as String,
            _int(r['total_cost'])),
      for (final r in await d.rawQuery(_supplierMoneySql, args))
        supplierEntry(_time(r['timestamp']), r['supplier'] as String,
            r['direction'] as String, r['method'] as String, _int(r['amount'])),
      for (final r in await d.rawQuery(_stockSql, args)) _stockEntry(r, costs),
    ];

    final book = AccountingBook.build(
      periodLabel: '${period.label} (${period.range})',
      from: period.from,
      to: period.to,
      regular: regular.whereType<JournalEntry>().toList(),
      closing: ClosingBalances(
        cash: report.cashInHandPaisa,
        digital: report.digitalBalancePaisa,
        receivable: report.receivablesPaisa,
        inventory: report.stock.valuePaisa,
        payable: report.payablesPaisa - report.supplierAdvancesPaisa,
      ),
    );
    return (book, report);
  }

  static JournalEntry? _stockEntry(
      Map<String, Object?> r, Map<String, int> costs) {
    final unit = costs[r['product_id'] as String] ?? _int(r['price']);
    final qty = _num(r['quantity_change']);
    final value = (qty.abs() * unit).round();
    final reason = r['reason'] as String;
    final name = r['name'] as String;
    final time = _time(r['timestamp']);
    if (reason == 'damaged' || reason == 'expired') {
      return stockLossEntry(time, name, reason, value);
    }
    return ownerStockEntry(time, name, qty >= 0 ? value : -value);
  }
}
