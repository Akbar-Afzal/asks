// ASKS — Dashboard service (Step 3)
// "Aaj" dukaandar ke LOCAL din ke hisaab se hai (UTC ke nahi), warna
// Pakistan mein raat 12 se subah 5 tak ka hisaab kal mein chala jata.

import '../../../core/database/db_helper.dart';
import '../models/today_summary.dart';

const _salesTodaySql = '''
SELECT COALESCE(SUM(amount), 0) AS total
FROM "transaction"
WHERE shop_id = ? AND type = 'sale' AND status = 'active'
  AND date(timestamp, 'localtime') = date('now', 'localtime')
''';

const _paymentsTodaySql = '''
SELECT p.method AS method, COALESCE(SUM(p.amount), 0) AS total
FROM payment p
JOIN "transaction" t ON t.transaction_id = p.transaction_id
WHERE t.shop_id = ? AND t.type = 'sale' AND t.status = 'active'
  AND date(t.timestamp, 'localtime') = date('now', 'localtime')
GROUP BY p.method
''';

class DashboardService {
  Future<TodaySummary> loadToday(String shopId) async {
    final db = await DbHelper.instance.database;

    final salesRows = await db.rawQuery(_salesTodaySql, [shopId]);
    final sales = (salesRows.first['total'] as num).toInt();

    final paymentRows = await db.rawQuery(_paymentsTodaySql, [shopId]);
    final byMethod = <String, int>{
      for (final r in paymentRows)
        r['method'] as String: (r['total'] as num).toInt(),
    };

    return TodaySummary(
      sales: sales,
      cash: byMethod['cash'] ?? 0,
      easypaisa: byMethod['easypaisa'] ?? 0,
      jazzcash: byMethod['jazzcash'] ?? 0,
      bank: byMethod['bank'] ?? 0,
      udhaar: byMethod['udhaar'] ?? 0,
    );
  }
}
