-- ASKS SQLite migration: database version 3 -> 4 (paper Step 12, Roles).
-- Applied by mobile/lib/core/database/db_upgrades.dart (onUpgrade and
-- onCreate). Versions 2 (stock_adjustment) and 3 (supplier_payment) live
-- only in that file. Existing rows are kept: the Owner gets NULL
-- permissions (= full access) and active = 1.
ALTER TABLE user ADD COLUMN permissions TEXT;               -- comma list; NULL = role defaults
ALTER TABLE user ADD COLUMN active INTEGER NOT NULL DEFAULT 1; -- 0 = switched off by the Owner
