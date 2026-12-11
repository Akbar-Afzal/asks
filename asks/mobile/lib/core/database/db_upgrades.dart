// ASKS - Database upgrades (paper Step 5A: Inventory, Step 5B: Suppliers,
// Step 12: Roles)
//
// Version 2 adds the stock_adjustment table (stock in, damaged, expired and
// count corrections). Version 3 adds the supplier_payment table (money paid
// to a supplier, money received from a supplier, and goods returned to a
// supplier). Version 4 adds two columns to 'user': permissions (what each
// person may open; NULL = the role's defaults) and active (0 = switched off
// by the Owner). Existing data is not touched: an upgrade only runs
// CREATE TABLE / CREATE INDEX / ADD COLUMN (user approved, Step 12). New installs get the same tables through
// onCreate, so both paths end with the same database.

import 'package:sqflite/sqflite.dart';

class DbUpgrades {
  static const createStockAdjustmentSql = '''
CREATE TABLE IF NOT EXISTS stock_adjustment (
  adjustment_id   TEXT PRIMARY KEY,
  shop_id         TEXT NOT NULL,
  product_id      TEXT NOT NULL,
  quantity_change REAL NOT NULL,
  reason          TEXT NOT NULL,
  note            TEXT,
  timestamp       TEXT NOT NULL DEFAULT (datetime('now')),
  FOREIGN KEY (shop_id) REFERENCES shop(shop_id),
  FOREIGN KEY (product_id) REFERENCES product(product_id)
)
''';

  // direction: 'paid' (shop paid the supplier), 'received' (supplier gave
  // money to the shop) or 'return' (goods sent back; amount = their value,
  // method = 'none'). purchase_id is set only for the part paid at the time
  // of a purchase; product_id and quantity are set only for a return.
  static const createSupplierPaymentSql = '''
CREATE TABLE IF NOT EXISTS supplier_payment (
  payment_id   TEXT PRIMARY KEY,
  shop_id      TEXT NOT NULL,
  supplier_id  TEXT NOT NULL,
  purchase_id  TEXT,
  direction    TEXT NOT NULL,
  amount       INTEGER NOT NULL,
  method       TEXT NOT NULL,
  product_id   TEXT,
  quantity     REAL,
  note         TEXT,
  timestamp    TEXT NOT NULL DEFAULT (datetime('now')),
  FOREIGN KEY (shop_id) REFERENCES shop(shop_id),
  FOREIGN KEY (supplier_id) REFERENCES supplier(supplier_id),
  FOREIGN KEY (purchase_id) REFERENCES purchase(purchase_id),
  FOREIGN KEY (product_id) REFERENCES product(product_id)
)
''';

  static const createSupplierPaymentIndexSql = '''
CREATE INDEX IF NOT EXISTS idx_supplier_payment_supplier
  ON supplier_payment(supplier_id)
''';

  static const addUserPermissionsSql =
      'ALTER TABLE user ADD COLUMN permissions TEXT';
  static const addUserActiveSql =
      'ALTER TABLE user ADD COLUMN active INTEGER NOT NULL DEFAULT 1';

  static Future<void> addUserAccess(Database db) async {
    await db.execute(addUserPermissionsSql);
    await db.execute(addUserActiveSql);
  }

  static Future<void> createStockAdjustment(Database db) {
    return db.execute(createStockAdjustmentSql);
  }

  static Future<void> createSupplierPayment(Database db) async {
    await db.execute(createSupplierPaymentSql);
    await db.execute(createSupplierPaymentIndexSql);
  }

  /// Version 5: payment reminders. auto_reminder_days = send a reminder
  /// every N days while the customer owes money (0 = off);
  /// last_reminder_at = UTC time of the last reminder sent.
  static Future<void> addCustomerReminders(Database db) async {
    await db.execute('ALTER TABLE customer '
        'ADD COLUMN auto_reminder_days INTEGER NOT NULL DEFAULT 0');
    await db.execute('ALTER TABLE customer ADD COLUMN last_reminder_at TEXT');
  }

  /// Version 6: remove customers / products / suppliers. A row with no
  /// history is deleted; a row with history is archived (hidden from lists,
  /// history kept, can be restored).
  static Future<void> addArchived(Database db) async {
    for (final t in ['customer', 'product', 'supplier']) {
      await db.execute(
          'ALTER TABLE $t ADD COLUMN archived INTEGER NOT NULL DEFAULT 0');
    }
  }

  /// Version 7: more about each supplier: business / company name,
  /// contact person, email, address, what they supply and a note.
  static const supplierDetailColumns = [
    'company',
    'contact_person',
    'email',
    'address',
    'supplies',
    'notes',
  ];

  static Future<void> addSupplierDetails(Database db) async {
    for (final c in supplierDetailColumns) {
      await db.execute('ALTER TABLE supplier ADD COLUMN $c TEXT');
    }
  }

  /// Called by sqflite when the phone has an older database version.
  static Future<void> onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await createStockAdjustment(db);
    }
    if (oldVersion < 3) {
      await createSupplierPayment(db);
    }
    if (oldVersion < 4) {
      await addUserAccess(db);
    }
    if (oldVersion < 5) {
      await addCustomerReminders(db);
    }
    if (oldVersion < 6) {
      await addArchived(db);
    }
    if (oldVersion < 7) {
      await addSupplierDetails(db);
    }
  }
}
