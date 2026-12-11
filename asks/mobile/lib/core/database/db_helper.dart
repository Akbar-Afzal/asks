// ASKS — Local SQLite connection (Step 1)
//
// This is the single source of truth for opening the local database.
// Every feature's `services/` layer should go through DbHelper.database
// rather than opening its own connection.

import 'dart:async';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'db_upgrades.dart';

class DbHelper {
  DbHelper._internal();
  static final DbHelper instance = DbHelper._internal();

  static Database? _database;

  /// Database version of this app (raise it with every new onUpgrade step).
  /// Backup / Restore refuses a backup made by a newer app.
  static const schemaVersion = 7;

  static const fileName = 'asks.db';

  /// shared_preferences key: true once the main app has opened (and, on a
  /// fresh install, created) the database. The background reminder task
  /// does nothing until it is true, so two isolates never create the
  /// database at the same time.
  static const readyKey = 'db_ready';

  /// The open that is running right now: every caller waits for this one
  /// open instead of starting its own.
  Future<Database>? _opening;

  Future<Database> _openOnce() async {
    try {
      final db = await _initDatabase();
      _database = db;
      await _markReady(true);
      return db;
    } finally {
      _opening = null;
    }
  }

  static Future<void> _markReady(bool ready) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(readyKey, ready);
    } catch (_) {
      // No storage: the app still works, the background task just waits.
    }
  }

  /// Full path of the database file on this phone.
  static Future<String> path() async =>
      join(await getDatabasesPath(), fileName);

  Future<Database> get database async {
    if (_database != null) return _database!;
    return _opening ??= _openOnce();
  }

  /// "Register again" (Forgot PIN screen): closes and deletes the whole
  /// local database. The next [database] call creates an empty one.
  Future<void> deleteAll() async {
    final db = _database;
    _database = null;
    await db?.close();
    _opening = null;
    await _markReady(false);
    await deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'asks.db');

    return openDatabase(
      path,
      version: schemaVersion,
      onConfigure: _onConfigure,
      onCreate: (db, version) async {
        await _onCreate(db, version);
        await DbUpgrades.createStockAdjustment(db);
        await DbUpgrades.createSupplierPayment(db);
        await DbUpgrades.addUserAccess(db);
        await DbUpgrades.addCustomerReminders(db);
        await DbUpgrades.addArchived(db);
        await DbUpgrades.addSupplierDetails(db);
      },
      onUpgrade: DbUpgrades.onUpgrade,
      // Future schema changes must add a new onUpgrade step here —
      // never edit a version that has already shipped.
    );
  }

  // Runs every time the database is opened (not just on first create).
  // SQLite has foreign keys OFF by default per-connection — this turns
  // them on so invalid shop_id/customer_id references are rejected.
  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE shop (
        shop_id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        owner_name TEXT NOT NULL,
        phone TEXT,
        address TEXT,
        language TEXT NOT NULL DEFAULT 'en',
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        updated_at TEXT NOT NULL DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE user (
        user_id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        name TEXT NOT NULL,
        phone TEXT,
        pin_hash TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'shopkeeper',
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        FOREIGN KEY (shop_id) REFERENCES shop(shop_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE customer (
        customer_id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        name TEXT NOT NULL,
        phone TEXT,
        credit_limit INTEGER NOT NULL DEFAULT 0,
        current_balance INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        updated_at TEXT NOT NULL DEFAULT (datetime('now')),
        FOREIGN KEY (shop_id) REFERENCES shop(shop_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE product (
        product_id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        name TEXT NOT NULL,
        unit TEXT NOT NULL,
        price INTEGER NOT NULL,
        stock_quantity REAL NOT NULL DEFAULT 0,
        low_stock_limit REAL NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        updated_at TEXT NOT NULL DEFAULT (datetime('now')),
        FOREIGN KEY (shop_id) REFERENCES shop(shop_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE "transaction" (
        transaction_id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        customer_id TEXT,
        type TEXT NOT NULL,
        amount INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT 'active',
        created_by TEXT,
        timestamp TEXT NOT NULL DEFAULT (datetime('now')),
        FOREIGN KEY (shop_id) REFERENCES shop(shop_id),
        FOREIGN KEY (customer_id) REFERENCES customer(customer_id),
        FOREIGN KEY (created_by) REFERENCES user(user_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE transaction_item (
        transaction_item_id TEXT PRIMARY KEY,
        transaction_id TEXT NOT NULL,
        product_id TEXT NOT NULL,
        quantity REAL NOT NULL,
        unit_price INTEGER NOT NULL,
        line_total INTEGER NOT NULL,
        FOREIGN KEY (transaction_id) REFERENCES "transaction"(transaction_id),
        FOREIGN KEY (product_id) REFERENCES product(product_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE payment (
        payment_id TEXT PRIMARY KEY,
        transaction_id TEXT NOT NULL,
        method TEXT NOT NULL,
        amount INTEGER NOT NULL,
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        FOREIGN KEY (transaction_id) REFERENCES "transaction"(transaction_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE cash_ledger (
        cash_ledger_id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        transaction_id TEXT,
        direction TEXT NOT NULL,
        amount INTEGER NOT NULL,
        note TEXT,
        timestamp TEXT NOT NULL DEFAULT (datetime('now')),
        FOREIGN KEY (shop_id) REFERENCES shop(shop_id),
        FOREIGN KEY (transaction_id) REFERENCES "transaction"(transaction_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE closing (
        closing_id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        closing_date TEXT NOT NULL,
        total_sales INTEGER NOT NULL DEFAULT 0,
        opening_cash INTEGER NOT NULL DEFAULT 0,
        expected_cash INTEGER NOT NULL DEFAULT 0,
        actual_cash INTEGER NOT NULL DEFAULT 0,
        difference INTEGER NOT NULL DEFAULT 0,
        new_udhaar INTEGER NOT NULL DEFAULT 0,
        udhaar_recovered INTEGER NOT NULL DEFAULT 0,
        total_expenses INTEGER NOT NULL DEFAULT 0,
        confirmed INTEGER NOT NULL DEFAULT 0,
        confirmed_at TEXT,
        FOREIGN KEY (shop_id) REFERENCES shop(shop_id),
        UNIQUE (shop_id, closing_date)
      )
    ''');

    await db.execute('''
      CREATE TABLE supplier (
          supplier_id     TEXT PRIMARY KEY,
          shop_id         TEXT NOT NULL,
          name            TEXT NOT NULL,
          phone           TEXT,
          balance         INTEGER NOT NULL DEFAULT 0,
          created_at      TEXT NOT NULL DEFAULT (datetime('now')),
          updated_at      TEXT NOT NULL DEFAULT (datetime('now')),
          FOREIGN KEY (shop_id) REFERENCES shop(shop_id)
      );
    ''');

    await db.execute('''
      CREATE TABLE purchase (
          purchase_id     TEXT PRIMARY KEY,
          shop_id         TEXT NOT NULL,
          supplier_id     TEXT NOT NULL,
          total_cost      INTEGER NOT NULL,
          timestamp       TEXT NOT NULL DEFAULT (datetime('now')),
          FOREIGN KEY (shop_id) REFERENCES shop(shop_id),
          FOREIGN KEY (supplier_id) REFERENCES supplier(supplier_id)
      );
    ''');

    await db.execute('''
      CREATE TABLE purchase_item (
          purchase_item_id TEXT PRIMARY KEY,
          purchase_id      TEXT NOT NULL,
          product_id       TEXT NOT NULL,
          quantity         REAL NOT NULL,
          unit_cost        INTEGER NOT NULL,
          line_total       INTEGER NOT NULL,
          FOREIGN KEY (purchase_id) REFERENCES purchase(purchase_id),
          FOREIGN KEY (product_id) REFERENCES product(product_id)
      );
    ''');

    await db.execute('''
      CREATE TABLE expense (
          expense_id      TEXT PRIMARY KEY,
          shop_id         TEXT NOT NULL,
          category        TEXT NOT NULL,
          amount          INTEGER NOT NULL,
          note            TEXT,
          created_by      TEXT,
          timestamp       TEXT NOT NULL DEFAULT (datetime('now')),
          FOREIGN KEY (shop_id) REFERENCES shop(shop_id),
          FOREIGN KEY (created_by) REFERENCES user(user_id)
      );
    ''');

    await db.execute('''
      CREATE TABLE audit_log (
          audit_id        TEXT PRIMARY KEY,
          shop_id         TEXT NOT NULL,
          user_id         TEXT,
          action          TEXT NOT NULL,
          entity_type     TEXT,
          entity_id       TEXT,
          reason          TEXT,
          timestamp       TEXT NOT NULL DEFAULT (datetime('now')),
          FOREIGN KEY (shop_id) REFERENCES shop(shop_id),
          FOREIGN KEY (user_id) REFERENCES user(user_id)
      );
    ''');

    await db.execute('CREATE INDEX idx_customer_shop ON customer(shop_id)');
    await db.execute('CREATE INDEX idx_product_shop ON product(shop_id)');
    await db
        .execute('CREATE INDEX idx_transaction_shop ON "transaction"(shop_id)');
    await db.execute(
        'CREATE INDEX idx_transaction_customer ON "transaction"(customer_id)');
    await db.execute(
        'CREATE INDEX idx_transaction_item_transaction ON transaction_item(transaction_id)');
    await db.execute(
        'CREATE INDEX idx_payment_transaction ON payment(transaction_id)');
    await db.execute(
        'CREATE INDEX idx_cash_ledger_shop_date ON cash_ledger(shop_id, timestamp)');
    await db.execute(
        'CREATE INDEX idx_closing_shop_date ON closing(shop_id, closing_date)');
    await db.execute('CREATE INDEX idx_supplier_shop ON supplier(shop_id);');
    await db.execute('CREATE INDEX idx_purchase_shop ON purchase(shop_id);');
    await db.execute(
        'CREATE INDEX idx_purchase_supplier ON purchase(supplier_id);');
    await db.execute(
        'CREATE INDEX idx_purchase_item_purchase ON purchase_item(purchase_id);');
    await db.execute(
        'CREATE INDEX idx_expense_shop_date ON expense(shop_id, timestamp);');
    await db.execute(
        'CREATE INDEX idx_audit_log_shop_date ON audit_log(shop_id, timestamp);');
  }

  Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }
}
