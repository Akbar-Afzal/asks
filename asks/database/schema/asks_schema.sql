-- ASKS master schema (SQLite). Rebuilt from mobile/lib/core/database/db_helper.dart.
-- MONEY: INTEGER paisa (Rs. 500 = 50000). Quantities REAL.
-- amount is always positive; transaction.type decides the direction.
-- Payment method/amount live ONLY in the payment table (research paper).

CREATE TABLE shop (
        shop_id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        owner_name TEXT NOT NULL,
        phone TEXT,
        address TEXT,
        language TEXT NOT NULL DEFAULT 'en',
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        updated_at TEXT NOT NULL DEFAULT (datetime('now'))
      );

CREATE TABLE user (
        user_id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        name TEXT NOT NULL,
        phone TEXT,
        pin_hash TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'shopkeeper',
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        FOREIGN KEY (shop_id) REFERENCES shop(shop_id)
      );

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
      );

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
      );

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
      );

CREATE TABLE transaction_item (
        transaction_item_id TEXT PRIMARY KEY,
        transaction_id TEXT NOT NULL,
        product_id TEXT NOT NULL,
        quantity REAL NOT NULL,
        unit_price INTEGER NOT NULL,
        line_total INTEGER NOT NULL,
        FOREIGN KEY (transaction_id) REFERENCES "transaction"(transaction_id),
        FOREIGN KEY (product_id) REFERENCES product(product_id)
      );

CREATE TABLE payment (
        payment_id TEXT PRIMARY KEY,
        transaction_id TEXT NOT NULL,
        method TEXT NOT NULL,
        amount INTEGER NOT NULL,
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        FOREIGN KEY (transaction_id) REFERENCES "transaction"(transaction_id)
      );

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
      );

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
      );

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

CREATE TABLE purchase (
          purchase_id     TEXT PRIMARY KEY,
          shop_id         TEXT NOT NULL,
          supplier_id     TEXT NOT NULL,
          total_cost      INTEGER NOT NULL,
          timestamp       TEXT NOT NULL DEFAULT (datetime('now')),
          FOREIGN KEY (shop_id) REFERENCES shop(shop_id),
          FOREIGN KEY (supplier_id) REFERENCES supplier(supplier_id)
      );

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

CREATE INDEX idx_customer_shop ON customer(shop_id);

CREATE INDEX idx_product_shop ON product(shop_id);

CREATE INDEX idx_transaction_shop ON "transaction"(shop_id);

CREATE INDEX idx_transaction_customer ON "transaction"(customer_id);

CREATE INDEX idx_transaction_item_transaction ON transaction_item(transaction_id);

CREATE INDEX idx_payment_transaction ON payment(transaction_id);

CREATE INDEX idx_cash_ledger_shop_date ON cash_ledger(shop_id, timestamp);

CREATE INDEX idx_closing_shop_date ON closing(shop_id, closing_date);

CREATE INDEX idx_supplier_shop ON supplier(shop_id);

CREATE INDEX idx_purchase_shop ON purchase(shop_id);

CREATE INDEX idx_purchase_supplier ON purchase(supplier_id);

CREATE INDEX idx_purchase_item_purchase ON purchase_item(purchase_id);

CREATE INDEX idx_expense_shop_date ON expense(shop_id, timestamp);

CREATE INDEX idx_audit_log_shop_date ON audit_log(shop_id, timestamp);
