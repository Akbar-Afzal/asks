import 'package:sqflite/sqflite.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/features/reports/models/financials.dart';

/// Reports (paper Step 10, Requirement 17): sales, expenses, customer
/// credit, supplier payable, cash, stock and profit for a period of the
/// shop's LOCAL days. Read only. Dukaan Band and the Formal Financial View
/// use the same figures, so every screen shows the same numbers.
/// All SQL is kept in const strings so it can be tested outside Flutter.
class ReportService {
  static const _shopSql = 'SELECT shop_id FROM shop LIMIT 1';

  // "In the period" = local date of the row between ?2 and ?3.
  static const _salesSql = '''
SELECT COUNT(*) AS n, COALESCE(SUM(amount), 0) AS total FROM "transaction"
WHERE shop_id = ? AND type = 'sale' AND status = 'active'
  AND date(timestamp, 'localtime') BETWEEN ? AND ?
''';

  static const _paymentsByMethodSql = '''
SELECT t.type AS type, p.method AS method, COALESCE(SUM(p.amount), 0) AS total
FROM payment p
JOIN "transaction" t ON t.transaction_id = p.transaction_id
WHERE t.shop_id = ? AND t.type IN ('sale', 'payment') AND t.status = 'active'
  AND date(t.timestamp, 'localtime') BETWEEN ? AND ?
GROUP BY t.type, p.method
''';

  static const _soldLinesSql = '''
SELECT ti.product_id, ti.quantity, ti.line_total
FROM transaction_item ti
JOIN "transaction" t ON t.transaction_id = ti.transaction_id
WHERE t.shop_id = ? AND t.type = 'sale' AND t.status = 'active'
  AND date(t.timestamp, 'localtime') BETWEEN ? AND ?
''';

  static const _expensesSql = '''
SELECT category, COALESCE(SUM(amount), 0) AS total FROM expense
WHERE shop_id = ? AND date(timestamp, 'localtime') BETWEEN ? AND ?
GROUP BY category
''';

  static const _cashSql = '''
SELECT direction, COALESCE(SUM(amount), 0) AS total FROM cash_ledger
WHERE shop_id = ? AND direction IN ('in', 'out')
  AND date(timestamp, 'localtime') BETWEEN ? AND ?
GROUP BY direction
''';

  // Newest purchase first; the first row per product is its latest cost.
  static const _latestCostSql = '''
SELECT pi.product_id, pi.unit_cost FROM purchase_item pi
JOIN purchase p ON p.purchase_id = pi.purchase_id
WHERE p.shop_id = ?
ORDER BY p.timestamp DESC, pi.rowid DESC
''';

  static const _stockSql = '''
SELECT product_id, stock_quantity, price, low_stock_limit FROM product
WHERE shop_id = ? AND archived = 0
''';

  static const _customersOwingSql = '''
SELECT name, current_balance FROM customer
WHERE shop_id = ? AND current_balance > 0
ORDER BY current_balance DESC, name
''';

  static const _suppliersOwedSql = '''
SELECT name, balance FROM supplier
WHERE shop_id = ? AND balance > 0
ORDER BY balance DESC, name
''';

  static const _shopInfoSql = 'SELECT name, language FROM shop LIMIT 1';

  // Sales per hour (one day) / per local day (longer periods).
  static const _trendHourSql = '''
SELECT CAST(strftime('%H', timestamp, 'localtime') AS INTEGER) AS k,
       COALESCE(SUM(amount), 0) AS total
FROM "transaction"
WHERE shop_id = ? AND type = 'sale' AND status = 'active'
  AND date(timestamp, 'localtime') BETWEEN ? AND ?
GROUP BY k
''';

  static const _trendDaySql = '''
SELECT date(timestamp, 'localtime') AS k, COALESCE(SUM(amount), 0) AS total
FROM "transaction"
WHERE shop_id = ? AND type = 'sale' AND status = 'active'
  AND date(timestamp, 'localtime') BETWEEN ? AND ?
GROUP BY k
''';

  static const _productsSoldSql = '''
SELECT pr.name, pr.unit, SUM(ti.quantity) AS qty, SUM(ti.line_total) AS total
FROM transaction_item ti
JOIN "transaction" t ON t.transaction_id = ti.transaction_id
JOIN product pr ON pr.product_id = ti.product_id
WHERE t.shop_id = ? AND t.type = 'sale' AND t.status = 'active'
  AND date(t.timestamp, 'localtime') BETWEEN ? AND ?
GROUP BY ti.product_id
ORDER BY total DESC, pr.name
''';

  static const _stockItemsSql = '''
SELECT name, unit, stock_quantity, low_stock_limit FROM product
WHERE shop_id = ? AND archived = 0
ORDER BY name COLLATE NOCASE
''';

  static const _lossesSql = '''
SELECT p.name, p.unit, a.quantity_change, a.reason, a.note
FROM stock_adjustment a
JOIN product p ON p.product_id = a.product_id
WHERE a.shop_id = ? AND a.reason IN ('damaged', 'expired')
  AND date(a.timestamp, 'localtime') BETWEEN ? AND ?
ORDER BY a.timestamp DESC
''';

  static const _purchasedSql = '''
SELECT COALESCE(SUM(total_cost), 0) AS total FROM purchase
WHERE shop_id = ? AND date(timestamp, 'localtime') BETWEEN ? AND ?
''';

  static const _supplierMoneySql = '''
SELECT direction, COALESCE(SUM(amount), 0) AS total FROM supplier_payment
WHERE shop_id = ? AND direction IN ('paid', 'received')
  AND date(timestamp, 'localtime') BETWEEN ? AND ?
GROUP BY direction
''';

  // ---- Balance sheet (now) ----
  static const _openingTodaySql = '''
SELECT amount FROM cash_ledger
WHERE shop_id = ? AND direction = 'opening'
  AND date(timestamp, 'localtime') = date('now', 'localtime')
ORDER BY timestamp DESC LIMIT 1
''';

  static const _lastClosingCashSql = '''
SELECT actual_cash FROM closing
WHERE shop_id = ? AND confirmed = 1
  AND closing_date < date('now', 'localtime')
ORDER BY closing_date DESC LIMIT 1
''';

  static const _cashTodaySql = '''
SELECT direction, COALESCE(SUM(amount), 0) AS total FROM cash_ledger
WHERE shop_id = ? AND direction IN ('in', 'out')
  AND date(timestamp, 'localtime') = date('now', 'localtime')
GROUP BY direction
''';

  static const _digitalInSql = '''
SELECT COALESCE(SUM(p.amount), 0) AS total
FROM payment p JOIN "transaction" t ON t.transaction_id = p.transaction_id
WHERE t.shop_id = ? AND t.status = 'active'
  AND t.type IN ('sale', 'payment')
  AND p.method IN ('easypaisa', 'jazzcash', 'bank')
''';

  static const _digitalSupplierSql = '''
SELECT direction, COALESCE(SUM(amount), 0) AS total FROM supplier_payment
WHERE shop_id = ? AND method IN ('easypaisa', 'jazzcash', 'bank')
  AND direction IN ('paid', 'received')
GROUP BY direction
''';

  static const _supplierAdvancesSql = '''
SELECT COALESCE(SUM(-balance), 0) AS total FROM supplier
WHERE shop_id = ? AND balance < 0
''';

  static const _hours = [
    '12a',
    '1a',
    '2a',
    '3a',
    '4a',
    '5a',
    '6a',
    '7a',
    '8a',
    '9a',
    '10a',
    '11a',
    '12p',
    '1p',
    '2p',
    '3p',
    '4p',
    '5p',
    '6p',
    '7p',
    '8p',
    '9p',
    '10p',
    '11p',
  ];

  /// Hours with sales (at least 8 AM to 8 PM) or every day of the period.
  static Future<List<TrendPoint>> _trend(
      DatabaseExecutor d, List<Object> args, ReportPeriod period) async {
    if (period.from == period.to) {
      final byHour = {
        for (final r in await d.rawQuery(_trendHourSql, args))
          _int(r['k']): _int(r['total']),
      };
      var first = 8, last = 20;
      for (final h in byHour.keys) {
        if (h < first) first = h;
        if (h > last) last = h;
      }
      return [
        for (var h = first; h <= last; h++)
          TrendPoint(_hours[h], byHour[h] ?? 0),
      ];
    }
    final byDay = {
      for (final r in await d.rawQuery(_trendDaySql, args))
        r['k'] as String: _int(r['total']),
    };
    final out = <TrendPoint>[];
    for (var day = period.from;
        !day.isAfter(period.to);
        day = DateTime(day.year, day.month, day.day + 1)) {
      out.add(TrendPoint('${day.day}', byDay[ReportPeriod.sqlDate(day)] ?? 0));
    }
    return out;
  }

  /// Shop name (report heading) and language (spoken summary).
  Future<({String name, String language})> shopInfo() async {
    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(_shopInfoSql);
    if (rows.isEmpty) return (name: 'Shop', language: 'en');
    return (
      name: rows.first['name'] as String,
      language: rows.first['language'] as String? ?? 'en',
    );
  }

  Future<String> _shopId(DatabaseExecutor db) async {
    final rows = await db.rawQuery(_shopSql);
    if (rows.isEmpty) throw StateError('Shop is not registered yet.');
    return rows.first['shop_id'] as String;
  }

  static int _int(Object? v) => (v as num?)?.toInt() ?? 0;

  /// Latest purchase unit cost per product id.
  static Future<Map<String, int>> latestCosts(
      DatabaseExecutor db, String shopId) async {
    final costs = <String, int>{};
    for (final r in await db.rawQuery(_latestCostSql, [shopId])) {
      costs.putIfAbsent(r['product_id'] as String, () => _int(r['unit_cost']));
    }
    return costs;
  }

  Future<ReportData> forPeriod(ReportPeriod period,
      {DatabaseExecutor? db}) async {
    final d = db ?? await DbHelper.instance.database;
    final shopId = await _shopId(d);
    final args = [shopId, period.fromSql, period.toSql];

    final sales = (await d.rawQuery(_salesSql, args)).first;

    final salesByMethod = <String, int>{};
    final receivedByMethod = <String, int>{};
    var recovered = 0;
    for (final r in await d.rawQuery(_paymentsByMethodSql, args)) {
      final method = r['method'] as String;
      final total = _int(r['total']);
      if (r['type'] == 'sale') {
        salesByMethod[method] = total;
      } else {
        recovered += total;
      }
      if (method != 'udhaar') {
        receivedByMethod[method] = (receivedByMethod[method] ?? 0) + total;
      }
    }

    final expensesByCategory = {
      for (final r in await d.rawQuery(_expensesSql, args))
        r['category'] as String: _int(r['total']),
    };
    final cash = {
      for (final r in await d.rawQuery(_cashSql, args))
        r['direction'] as String: _int(r['total']),
    };

    final costs = await latestCosts(d, shopId);
    final sold = [
      for (final r in await d.rawQuery(_soldLinesSql, args))
        SoldLine(r['product_id'] as String, (r['quantity'] as num).toDouble(),
            _int(r['line_total'])),
    ];

    final products = await d.rawQuery(_stockSql, [shopId]);
    final stock = stockValue([
      for (final r in products)
        StockLine(r['product_id'] as String,
            (r['stock_quantity'] as num).toDouble(), _int(r['price'])),
    ], costs);
    final low = products.where((r) {
      final limit = (r['low_stock_limit'] as num).toDouble();
      return limit > 0 && (r['stock_quantity'] as num).toDouble() <= limit;
    }).length;

    final customers = [
      for (final r in await d.rawQuery(_customersOwingSql, [shopId]))
        MapEntry(r['name'] as String, _int(r['current_balance'])),
    ];
    final suppliers = [
      for (final r in await d.rawQuery(_suppliersOwedSql, [shopId]))
        MapEntry(r['name'] as String, _int(r['balance'])),
    ];

    final suppliersMoney = {
      for (final r in await d.rawQuery(_supplierMoneySql, args))
        r['direction'] as String: _int(r['total']),
    };
    final opening = await d.rawQuery(_openingTodaySql, [shopId]);
    final lastClose = await d.rawQuery(_lastClosingCashSql, [shopId]);
    final cashToday = {
      for (final r in await d.rawQuery(_cashTodaySql, [shopId]))
        r['direction'] as String: _int(r['total']),
    };
    final start = opening.isNotEmpty
        ? _int(opening.first['amount'])
        : lastClose.isNotEmpty
            ? _int(lastClose.first['actual_cash'])
            : 0;
    final digitalSup = {
      for (final r in await d.rawQuery(_digitalSupplierSql, [shopId]))
        r['direction'] as String: _int(r['total']),
    };
    final digitalIn =
        _int((await d.rawQuery(_digitalInSql, [shopId])).first['total']);

    return ReportData(
      trend: await _trend(d, args, period),
      productsSold: [
        for (final r in await d.rawQuery(_productsSoldSql, args))
          ProductSale(r['name'] as String, r['unit'] as String,
              (r['qty'] as num).toDouble(), _int(r['total'])),
      ],
      stockItems: [
        for (final r in await d.rawQuery(_stockItemsSql, [shopId]))
          StockItem(
              r['name'] as String,
              r['unit'] as String,
              (r['stock_quantity'] as num).toDouble(),
              (r['low_stock_limit'] as num).toDouble()),
      ],
      losses: [
        for (final r in await d.rawQuery(_lossesSql, args))
          LossLine(
              r['name'] as String,
              r['unit'] as String,
              (r['quantity_change'] as num).toDouble().abs(),
              r['reason'] as String,
              r['note'] as String?),
      ],
      purchasedPaisa:
          _int((await d.rawQuery(_purchasedSql, args)).first['total']),
      paidToSuppliersPaisa: suppliersMoney['paid'] ?? 0,
      receivedFromSuppliersPaisa: suppliersMoney['received'] ?? 0,
      cashInHandPaisa: start + (cashToday['in'] ?? 0) - (cashToday['out'] ?? 0),
      digitalBalancePaisa:
          digitalIn - (digitalSup['paid'] ?? 0) + (digitalSup['received'] ?? 0),
      supplierAdvancesPaisa: _int(
          (await d.rawQuery(_supplierAdvancesSql, [shopId])).first['total']),
      period: period,
      salesPaisa: _int(sales['total']),
      saleCount: _int(sales['n']),
      salesByMethod: salesByMethod,
      receivedByMethod: receivedByMethod,
      udhaarGivenPaisa: salesByMethod['udhaar'] ?? 0,
      udhaarRecoveredPaisa: recovered,
      expensesPaisa: expensesByCategory.values.fold<int>(0, (s, v) => s + v),
      expensesByCategory: expensesByCategory,
      cashInPaisa: cash['in'] ?? 0,
      cashOutPaisa: cash['out'] ?? 0,
      cost: costOfSales(sold, costs),
      receivablesPaisa: customers.fold<int>(0, (s, e) => s + e.value),
      payablesPaisa: suppliers.fold<int>(0, (s, e) => s + e.value),
      stock: stock,
      lowStockCount: low,
      topCustomers: customers.take(5).toList(),
      topSuppliers: suppliers.take(5).toList(),
    );
  }
}
