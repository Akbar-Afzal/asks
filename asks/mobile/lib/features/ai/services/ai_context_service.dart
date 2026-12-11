// ASKS — Shop data the NLU needs: language, Khata names and products,
// so "cheeni" maps to the shop's own "Sugar" and its price.

import '../../../core/database/db_helper.dart';
import '../../customers/services/customer_service.dart';
import '../../inventory/services/inventory_service.dart';
import '../nlu/transaction_parser.dart';

class AiContext {
  final String language; // 'en' | 'ur' | 'roman_ur'
  final TransactionParser parser;
  const AiContext(this.language, this.parser);
}

class AiContextService {
  static const _languageSql = 'SELECT language FROM shop WHERE shop_id = ?';

  Future<AiContext> load(String shopId) async {
    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(_languageSql, [shopId]);
    final language =
        rows.isEmpty ? 'en' : (rows.first['language'] as String? ?? 'en');
    final customers = await CustomerService().listCustomers();
    final products = await InventoryService().listProducts();
    return AiContext(
      language,
      TransactionParser(
        customerNames: [for (final c in customers) c.name],
        products: products,
      ),
    );
  }
}
