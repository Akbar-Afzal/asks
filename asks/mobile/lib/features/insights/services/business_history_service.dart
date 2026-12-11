// ASKS — Reads the shop's sales for Business History: totals of the range
// and the range before, daily sales, and each product's demand.

import 'package:sqflite/sqflite.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/features/insights/models/business_history.dart';
import 'package:asks/features/reports/models/financials.dart';
import 'package:asks/features/reports/services/report_service.dart';

class BusinessHistoryService {
  static const _shopSql = 'SELECT shop_id FROM shop LIMIT 1';

  static const _dailySql = '''
SELECT date(timestamp, 'localtime') AS d, COALESCE(SUM(amount), 0) AS total
FROM "transaction"
WHERE shop_id = ? AND type = 'sale' AND status = 'active'
  AND date(timestamp, 'localtime') BETWEEN ? AND ?
GROUP BY d
''';

  // Every product, with what it sold in the range, the range before and
  // the last 7 days.
  static const _productsSql = '''
SELECT p.product_id, p.name, p.unit, p.stock_quantity, p.low_stock_limit,
  COALESCE(SUM(CASE WHEN s.d BETWEEN ? AND ? THEN s.qty END), 0) AS qty,
  COALESCE(SUM(CASE WHEN s.d BETWEEN ? AND ? THEN s.total END), 0) AS amount,
  COALESCE(SUM(CASE WHEN s.d BETWEEN ? AND ? THEN s.qty END), 0) AS prev_qty,
  COALESCE(SUM(CASE WHEN s.d BETWEEN ? AND ? THEN s.total END), 0)
    AS prev_amount,
  COALESCE(SUM(CASE WHEN s.d BETWEEN ? AND ? THEN s.qty END), 0)
    AS recent_qty
FROM product p
LEFT JOIN (
  SELECT ti.product_id, ti.quantity AS qty, ti.line_total AS total,
         date(t.timestamp, 'localtime') AS d
  FROM transaction_item ti
  JOIN "transaction" t ON t.transaction_id = ti.transaction_id
  WHERE t.shop_id = ? AND t.type = 'sale' AND t.status = 'active'
) s ON s.product_id = p.product_id
WHERE p.shop_id = ?
GROUP BY p.product_id
ORDER BY p.name COLLATE NOCASE
''';

  static const _productDailySql = '''
SELECT date(t.timestamp, 'localtime') AS d, SUM(ti.quantity) AS qty,
       SUM(ti.line_total) AS total
FROM transaction_item ti
JOIN "transaction" t ON t.transaction_id = ti.transaction_id
WHERE t.shop_id = ? AND t.type = 'sale' AND t.status = 'active'
  AND ti.product_id = ? AND date(t.timestamp, 'localtime') BETWEEN ? AND ?
GROUP BY d
''';

  static String _sql(DateTime d) => ReportPeriod.sqlDate(d);
  static int _int(Object? v) => (v as num?)?.toInt() ?? 0;
  static double _num(Object? v) => (v as num?)?.toDouble() ?? 0;

  Future<String> _shopId(DatabaseExecutor db) async {
    final rows = await db.rawQuery(_shopSql);
    if (rows.isEmpty) throw StateError('Shop is not registered yet.');
    return rows.first['shop_id'] as String;
  }

  static PeriodTotals _totals(ReportData d) => PeriodTotals(
        salesPaisa: d.salesPaisa,
        saleCount: d.saleCount,
        grossProfitPaisa: d.grossProfitPaisa,
        netProfitPaisa: d.netProfitPaisa,
        expensesPaisa: d.expensesPaisa,
        udhaarGivenPaisa: d.udhaarGivenPaisa,
        udhaarRecoveredPaisa: d.udhaarRecoveredPaisa,
        purchasedPaisa: d.purchasedPaisa,
      );

  Future<BusinessHistory> load(HistoryRange r, [DateTime? today]) async {
    final reports = ReportService();
    final now = await reports.forPeriod(ReportPeriod(r.label, r.from, r.to));
    final before = await reports
        .forPeriod(ReportPeriod(r.previousLabel, r.prevFrom, r.prevTo));
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final daily = {
      for (final row in await db
          .rawQuery(_dailySql, [shopId, _sql(r.prevFrom), _sql(r.to)]))
        row['d'] as String: _int(row['total']),
    };
    final t = today ?? DateTime.now();
    final recentTo = DateTime(t.year, t.month, t.day);
    final recentFrom = DateTime(t.year, t.month, t.day - 6);
    final cur = [_sql(r.from), _sql(r.to)];
    final prev = [_sql(r.prevFrom), _sql(r.prevTo)];
    final rows = await db.rawQuery(_productsSql, [
      ...cur, ...cur, ...prev, ...prev, //
      _sql(recentFrom), _sql(recentTo),
      shopId, shopId,
    ]);
    return BusinessHistory(
      range: r,
      now: _totals(now),
      before: _totals(before),
      buckets: bucketize(daily, r.from, r.to, r.monthly),
      prevBuckets: bucketize(daily, r.prevFrom, r.prevTo, r.monthly),
      weekdayAveragePaisa: weekdayAverages(daily, r.from, r.to),
      products: [
        for (final p in rows)
          ProductTrend(
            productId: p['product_id'] as String,
            name: p['name'] as String,
            unit: p['unit'] as String,
            stock: _num(p['stock_quantity']),
            lowLimit: _num(p['low_stock_limit']),
            qty: _num(p['qty']),
            amountPaisa: _int(p['amount']),
            prevQty: _num(p['prev_qty']),
            prevAmountPaisa: _int(p['prev_amount']),
            recentQty: _num(p['recent_qty']),
            days: r.days,
          ),
      ],
    );
  }

  /// Year of the shop's first sale (null if nothing sold yet): the month /
  /// year picker goes back to it.
  Future<int?> firstSaleYear() async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final rows = await db.rawQuery(
        "SELECT MIN(date(timestamp, 'localtime')) AS d FROM \"transaction\" "
        "WHERE shop_id = ? AND type = 'sale'",
        [shopId]);
    final d = rows.isEmpty ? null : rows.first['d'] as String?;
    return d == null ? null : int.tryParse(d.substring(0, 4));
  }

  /// One product's sales per day / month in the range: (qty, amount).
  Future<List<(HistoryBucket qty, int amountPaisa)>> productBuckets(
      String productId, HistoryRange r) async {
    final db = await DbHelper.instance.database;
    final shopId = await _shopId(db);
    final rows = await db.rawQuery(
        _productDailySql, [shopId, productId, _sql(r.from), _sql(r.to)]);
    // Quantities kept x1000 as whole numbers so bucketize can add them.
    final qty = {
      for (final row in rows)
        row['d'] as String: (_num(row['qty']) * 1000).round()
    };
    final amount = {
      for (final row in rows) row['d'] as String: _int(row['total'])
    };
    final q = bucketize(qty, r.from, r.to, r.monthly);
    final a = bucketize(amount, r.from, r.to, r.monthly);
    return [for (var i = 0; i < q.length; i++) (q[i], a[i].salesPaisa)];
  }
}
