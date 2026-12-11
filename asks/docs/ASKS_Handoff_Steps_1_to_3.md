# ASKS — Project Handoff (state as of 2026-10-10)

Paste this whole file into a new conversation, or upload it as Project knowledge. It is written so a fresh Claude can continue the work. Also needed: the research paper (research-paper.pdf), docs/decisions.md and, ideally, asks_code_snapshot.zip.

---------------------------------------------------------------------
## 0. TL;DR
- **ASKS** = AI-Powered Smart Khata System, a digital ledger (Khata/Udhaar) app for Kiryana (general) stores in Pakistan. A university research project that must also be built production-level.
- **Rule #1 (user decision 2026-10-09): the research paper is the ONLY source of truth.** roadmap.docx (22 steps, from supervisor feedback) and prompt-guide.md are kept for reference only and are NOT followed.
- **Done:** paper Step 1 (database), Step 2 (backend skeleton), Step 3 (app screens + manual transaction entry: Login/Shop Setup, Dashboard, New Sale).
- **Verified:** backend (curl, in sandbox), SQL logic (run against the real schema), money helper, Dart syntax (real parser).
- **Phone run CONFIRMED (2026-10-14, user screenshot):** the app compiles and runs on the Infinix X6835; register/login reached the Dashboard; one sale of Rs. 800 (all cash) was saved and the Dashboard shows Sales Rs. 800, Cash Rs. 800, others Rs. 0. This also proves the 14-table schema is created on the phone and the Android/Java/Gradle toolchain works.
- **Still NOT confirmed:** a split-payment + Udhaar sale, restart going straight to Login, the wrong-PIN message, and the six backend routes in a browser.
- **Next:** finish the remaining phone checks (section 9, item 1), then paper Step 4 (Customer Khata + credit limit). Open decisions are in section 9.

---------------------------------------------------------------------
## 1. The project (from the research paper)
**Problems solved:** untracked customer debt, too much credit, tiring manual typing, risky paper notebooks, unknown profit, no formal records for financing, awkward payment collection, forgotten payments, stock problems, transaction mistakes.

**Honest research position:** digital Khata, voice entry, AI assistant, inventory, customer credit, reminders, cash book, reports, offline operation, cloud backup and end-of-day reconciliation already exist in UdhaarBook AI, DigiKhata, Pakka Khata and Munshi, so ASKS does NOT claim them as new. Its claimed contribution is how they are combined and controlled:
1. AI transaction verification BEFORE saving ("I am adding Rs. 500 Udhaar to Kamran. Is this correct?" -> Haan/Nahi/edit)
2. AI data-error checking (warns, never silently changes records)
3. Credit decision support WITH explanation
4. Voice-based "Dukaan Band" end-of-day workflow
5. Simple Shopkeeper View + Formal Financial View (never claims a bank accepts it)
6. One complete flow: daily transactions -> verified records -> closing -> financial reports

**Architecture (4 layers):** Frontend (Flutter/Dart) -> Backend (NestJS/TypeScript REST: rules, saving, connects app with AI and DB) -> AI layer (STT, OCR, NLU/LLM) -> Database (SQLite on phone + PostgreSQL cloud backup/sync). Notifications: WhatsApp Business API / SMS. Security: HTTPS + PIN/fingerprint/OTP.

**Roles:** Owner (everything incl. staff roles, credit override, Formal View, audit trail), Shopkeeper (sales, Khata, payments, inventory, suppliers, Dukaan Band), Staff (only what the Owner allows).

**26 functional requirements (paper section 3):** 1 shop registration & login (PIN/fingerprint where supported, OTP account recovery, voice-assisted registration, preferred language) - 2 voice transaction entry - 3 OCR entry - 4 AI verification (confirm/reject/edit) - 5 manual entry (always available) - 6 payment tracking (Cash, Easypaisa, JazzCash, Bank Transfer, Udhaar) - 7 customer Khata - 8 credit limit & risk - 9 credit auto-block + authorized override - 10 customer reminders/receipts/confirmations (with consent) - 11 product & stock - 12 suppliers - 13 returns/refunds/reversal (original stays traceable) - 14 expenses - 15 cash management (opening, expected, actual, shortage/surplus) - 16 customer/supplier/product/transaction/payment search & filter - 17 reports (daily sales, expenses, credit, supplier payable, cash, stock, profit) - 18 Shopkeeper View (large buttons, simple words, icons, voice assistance, simple colors) - 19 Formal Financial View - 20 voice Dukaan Band - 21 AI data-quality check (duplicates, unclear entries, stock/cash mismatch, unusual balance changes) - 22 AI business questions ("Aaj kitni sale hui?") - 23 offline operation + sync - 24 backup & recovery - 25 roles & permissions - 26 audit trail (reversal, credit override, financial adjustment, permission changes).

**Non-functional:** voice/OCR result in about 2 s on low-cost Android phones; secure auth, encrypted communication, protected local data, secure cloud backup; customer data only for needed functions, reminder consent; no lost transactions offline, safe sync; large buttons, simple language, low text, voice support, English and Urdu initially (design phase also lists Roman Urdu), more regional languages later.

**12 wireframe screens:** 1 Login/Shop Setup - 2 Dashboard - 3 New Sale - 4 AI Verification - 5 Customers/Khata list - 6 Customer Detail (balance, limit, risk colour green/yellow/red) - 7 Inventory - 8 Suppliers - 9 Payments Overview - 10 Formal Financial View (Export PDF/CSV) - 11 Dukaan Band - 12 AI Business Assistant. **Built so far: 1, 2, 3.**

**Paper's build order (section 9, 14 steps):** 1 DB design + local SQLite - 2 backend API basic structure - 3 app screens with manual transaction entry first - 4 Customer Khata + credit limit - 5 Inventory + Suppliers - 6 Payments, Cash, Expense tracking - 7 AI: STT, OCR, NLU - 8 AI Verification screen - 9 Credit engine (limit, warning, block, override) - 10 Dukaan Band closing + Reports + Formal Financial View - 11 Offline + cloud sync + backup - 12 Roles, permissions, Audit Trail - 13 AI Business Assistant - 14 Pilot test with a real Kiryana store.
The paper's order does NOT schedule: AI data-quality check, customer reminders, returns/refunds, search/filter. Place them when reached (ask the user).

---------------------------------------------------------------------
## 2. HOW TO WORK WITH THIS USER (important)
- User writes **Roman Urdu**; reply in Roman Urdu (technical words/commands in English).
- After EVERY step explain: what happened, which new files (exact path), what is inside each file; THEN an error-removal / optimization pass, so small errors never pile up.
- **Do not add anything the paper does not contain.** Where the paper is silent, state it is an interpretation, log it in docs/decisions.md, flag it. **Ask before adding any third-party package** (uuid and crypto were added without asking, still awaiting approval).
- For every command say EXACTLY where to run it (PowerShell / VS Code terminal, which folder, which second terminal).
- Deliver ONLY new/changed files, with the exact path of each, in a small zip, plus an explicit delete-list; give PowerShell `Test-Path` checks. Never tell the user to delete and re-paste whole folders (it would wipe android/, node_modules). Full-project zip only when asked or at a phase end.
- Always separate "verified" from "not verified"; never say "done/perfect" before the phone test. At most ONE question per reply. No flip-flopping on decisions already made.
- The sandbox container RESETS (it did once, mid-session, and erased the working project). The user's disk is the source of truth. Re-sync from asks_code_snapshot.zip or ask the user to paste files.
- Flutter is not installed in the sandbox, so Dart cannot be compiled there. What can be done: run the SQL strings (taken out of the Dart files) against the real schema in Python/sqlite; port pure helpers to Python and test; run a real Dart syntax parser (`pip install tree-sitter tree-sitter-language-pack`, use `timeout`, parse each .dart file for ERROR nodes); check bracket balance and that every relative import resolves. Syntax parser does not catch type errors. The phone run is the real test.
- Keep long commands under the 300 s tool limit (use `timeout`).

---------------------------------------------------------------------
## 3. User's environment (Windows)
- Windows 10, project at `F:\asks`, editor VS Code, shell PowerShell.
- Flutter 3.47.5 (at `C:\flutter`, on PATH). `flutter doctor`: all OK except "Visual Studio" (ignore: only for Windows desktop apps).
- Android: command-line tools only (no Android Studio) at `C:\Android` (`ANDROID_HOME`), platform-tools, SDK 34 + 36, build-tools 28.0.3 + 34.0.0.
- Java: Microsoft OpenJDK 17, copied to `C:\jdk-17.0.20.101-hotspot`; `JAVA_HOME` points there. (The original install under AppData made Gradle say "JAVA_HOME invalid".)
- Phone: Infinix X6835, Android 13, USB debugging ON, appears in `flutter devices`.
- Node.js + npm installed; backend runs on port 3000.
- Lessons: restart VS Code fully after changing environment variables (its terminal caches PATH); never put Flutter under Program Files; `flutter create .` was needed once to generate android/ etc. (done); `mobile\test\widget_test.dart` does not exist (good: the generated one referenced a missing MyApp).
- Commands: backend `cd F:\asks\backend` then `npm run start:dev`; app `cd F:\asks\mobile`, `flutter pub get`, `flutter run` (pick the Infinix). If the app ever ran with an older schema, UNINSTALL it from the phone first (SQLite onCreate only runs once).
- Git: user was told to `git init` + commit; not confirmed. 001_initial_schema.sql was edited in place because nothing was committed; after the first commit migrations must be append-only (002, 003 ...).

---------------------------------------------------------------------
## 4. What exists now (project tree)
```
asks/
  .gitignore                       README.md   (status list; paper is source of truth)
  database/
    schema/asks_schema.sql         master design, 14 tables, 14 indexes
    migrations/sqlite/001_initial_schema.sql   identical copy of the schema
  docs/
    research-paper.pdf  decisions.md  folder-structure-guide.md (patched)
    roadmap.docx  prompt-guide.md        <- reference only
  backend/
    package.json tsconfig.json nest-cli.json .env.example
    src/main.ts                    starts server (PORT or 3000); no CORS, no /health
    src/app.module.ts              ConfigModule.forRoot(global, loads .env) + 6 modules
    src/config/database.config.ts  PostgreSQL settings from env vars (DB_HOST/PORT/USERNAME/PASSWORD/NAME); not connected yet
    src/modules/{shop,user,customer,product,transaction,payment}/
        <name>.controller.ts  GET /<name>
        <name>.service.ts     hello() -> "hello from <name> module"
        <name>.module.ts
  mobile/
    pubspec.yaml                   sqflite ^2.3.0, path ^1.9.0, uuid ^4.3.3, crypto ^3.0.3
    lib/main.dart                  MaterialApp; startup: shop exists -> Login, else -> Register
    lib/core/database/db_helper.dart   singleton DbHelper.instance.database; PRAGMA foreign_keys=ON in onConfigure; onCreate builds 14 tables + 14 indexes (same SQL as asks_schema.sql)
    lib/core/widgets/big_button.dart   BigButton(label, onPressed (null = disabled), loading): 64 px high, 22 pt text
    lib/core/utils/money.dart          parseRupeesToPaisa("1,000"->100000, bad->null), formatRupees(100000->"Rs. 1,000")
    lib/features/auth/
        models/shop_model.dart, user_model.dart
        services/auth_service.dart     registerShop (one shop per device, PIN SHA-256, shop+user in one db transaction), login(shopName, pin) (shop name matched ignoring case), hasRegisteredShop
        screens/register_screen.dart   Paper Screen 1 setup: shop name, owner, phone, language (3 big buttons en/ur/roman_ur), PIN + confirm (digits only)
        screens/login_screen.dart      Shop Name + PIN; success -> DashboardScreen; 'Forgot PIN?' shown DISABLED (needs OTP/SMS)
    lib/features/dashboard/
        models/today_summary.dart      sales, cash, easypaisa, jazzcash, bank, udhaar (paisa)
        services/dashboard_service.dart  today's totals from "transaction"+payment using LOCAL day (date(...,'localtime'))
        screens/dashboard_screen.dart  Paper Screen 2: TODAY block + buttons: Add Sale (enabled); Khata, Payment, Inventory, Speak, DUKAAN BAND (disabled until built)
    lib/features/transactions/
        models/sale_item_input.dart    name, quantity(double), unit, unitPricePaisa; lineTotal = round(qty*price)
        services/sale_service.dart     saveSale(): ONE db transaction: find-or-create customer (name, case-insensitive), insert transaction (type 'sale'), find-or-create product per item, insert items, insert one payment row per method > 0, add udhaar to customer.current_balance. Rejects: no items, total<=0, payments != total, udhaar without customer name
        screens/new_sale_screen.dart   Paper Screen 3: customer, item rows (name, qty, unit kg/bottle/pack/piece, price each, line total), Add item, TOTAL, Payment Split fields (Cash/Easypaisa/JazzCash/Bank Transfer/Udhaar), live "Remaining", "Save Sale" enabled only when Remaining = 0
    lib/l10n/app_en.arb, app_ur.arb, app_roman_ur.arb   ~15 strings each, written by me; NOT wired into the UI yet; Urdu text needs the user's review
```

---------------------------------------------------------------------
## 5. Database (14 tables, SQLite; identical SQL in asks_schema.sql and db_helper.dart)
Rules: all money = INTEGER paisa (Rs. 500 = 50000); quantities REAL (2.5 kg); every table has shop_id (multi-shop ready); IDs are TEXT UUID v4; timestamps stored UTC by `datetime('now')`; amount is always positive and `transaction.type` (sale|credit|payment|return|expense) gives the direction; payment methods only in `payment` (cash|easypaisa|jazzcash|bank|udhaar); roles owner|shopkeeper|staff; language en|ur|roman_ur; `"transaction"` must be quoted (SQL keyword). In PostgreSQL `user` is also reserved: quote it.

- **shop**: shop_id TEXT PK; name TEXT NN; owner_name TEXT NN; phone TEXT; address TEXT; language TEXT NN DEFAULT 'en'; created_at TEXT NN DEFAULT datetime('now'); updated_at TEXT NN DEFAULT datetime('now')
- **user**: user_id TEXT PK; shop_id TEXT NN; name TEXT NN; phone TEXT; pin_hash TEXT NN; role TEXT NN DEFAULT 'shopkeeper'; created_at TEXT NN DEFAULT datetime('now')
  - FK: shop_id->shop.shop_id
- **customer**: customer_id TEXT PK; shop_id TEXT NN; name TEXT NN; phone TEXT; credit_limit INTEGER NN DEFAULT 0; current_balance INTEGER NN DEFAULT 0; created_at TEXT NN DEFAULT datetime('now'); updated_at TEXT NN DEFAULT datetime('now')
  - FK: shop_id->shop.shop_id
- **product**: product_id TEXT PK; shop_id TEXT NN; name TEXT NN; unit TEXT NN; price INTEGER NN; stock_quantity REAL NN DEFAULT 0; low_stock_limit REAL NN DEFAULT 0; created_at TEXT NN DEFAULT datetime('now'); updated_at TEXT NN DEFAULT datetime('now')
  - FK: shop_id->shop.shop_id
- **transaction**: transaction_id TEXT PK; shop_id TEXT NN; customer_id TEXT; type TEXT NN; amount INTEGER NN; status TEXT NN DEFAULT 'active'; created_by TEXT; timestamp TEXT NN DEFAULT datetime('now')
  - FK: created_by->user.user_id, customer_id->customer.customer_id, shop_id->shop.shop_id
- **transaction_item**: transaction_item_id TEXT PK; transaction_id TEXT NN; product_id TEXT NN; quantity REAL NN; unit_price INTEGER NN; line_total INTEGER NN
  - FK: product_id->product.product_id, transaction_id->transaction.transaction_id
- **payment**: payment_id TEXT PK; transaction_id TEXT NN; method TEXT NN; amount INTEGER NN; created_at TEXT NN DEFAULT datetime('now')
  - FK: transaction_id->transaction.transaction_id
- **cash_ledger**: cash_ledger_id TEXT PK; shop_id TEXT NN; transaction_id TEXT; direction TEXT NN; amount INTEGER NN; note TEXT; timestamp TEXT NN DEFAULT datetime('now')
  - FK: transaction_id->transaction.transaction_id, shop_id->shop.shop_id
- **closing**: closing_id TEXT PK; shop_id TEXT NN; closing_date TEXT NN; total_sales INTEGER NN DEFAULT 0; opening_cash INTEGER NN DEFAULT 0; expected_cash INTEGER NN DEFAULT 0; actual_cash INTEGER NN DEFAULT 0; difference INTEGER NN DEFAULT 0; new_udhaar INTEGER NN DEFAULT 0; udhaar_recovered INTEGER NN DEFAULT 0; total_expenses INTEGER NN DEFAULT 0; confirmed INTEGER NN DEFAULT 0; confirmed_at TEXT
  - FK: shop_id->shop.shop_id
- **supplier**: supplier_id TEXT PK; shop_id TEXT NN; name TEXT NN; phone TEXT; balance INTEGER NN DEFAULT 0; created_at TEXT NN DEFAULT datetime('now'); updated_at TEXT NN DEFAULT datetime('now')
  - FK: shop_id->shop.shop_id
- **purchase**: purchase_id TEXT PK; shop_id TEXT NN; supplier_id TEXT NN; total_cost INTEGER NN; timestamp TEXT NN DEFAULT datetime('now')
  - FK: supplier_id->supplier.supplier_id, shop_id->shop.shop_id
- **purchase_item**: purchase_item_id TEXT PK; purchase_id TEXT NN; product_id TEXT NN; quantity REAL NN; unit_cost INTEGER NN; line_total INTEGER NN
  - FK: product_id->product.product_id, purchase_id->purchase.purchase_id
- **expense**: expense_id TEXT PK; shop_id TEXT NN; category TEXT NN; amount INTEGER NN; note TEXT; created_by TEXT; timestamp TEXT NN DEFAULT datetime('now')
  - FK: created_by->user.user_id, shop_id->shop.shop_id
- **audit_log**: audit_id TEXT PK; shop_id TEXT NN; user_id TEXT; action TEXT NN; entity_type TEXT; entity_id TEXT; reason TEXT; timestamp TEXT NN DEFAULT datetime('now')
  - FK: user_id->user.user_id, shop_id->shop.shop_id

Indexes (14): idx_customer_shop, idx_product_shop, idx_transaction_shop, idx_transaction_customer, idx_transaction_item_transaction, idx_payment_transaction, idx_cash_ledger_shop_date, idx_closing_shop_date, idx_supplier_shop, idx_purchase_shop, idx_purchase_supplier, idx_purchase_item_purchase, idx_expense_shop_date, idx_audit_log_shop_date

---------------------------------------------------------------------
## 6. Step-by-step history of the work
**Step 1 - Database.** Built SQLite schema. Audit fixes: REAL->INTEGER paisa; FK enforcement (SQLite ignores FKs unless PRAGMA foreign_keys=ON per connection: found by test, fixed in onConfigure); `transaction.payment_method` REMOVED because the paper keeps method+amount in PAYMENT (the old prompt guide wanted it; paper wins). Then 5 missing tables added to match the paper's design (supplier, purchase, purchase_item, expense, audit_log; the paper gives one line per table, so their columns are my minimal design). Dart schema generated from the same SQL and compared with the .sql file: tables, columns, FKs, indexes all identical.
**Step 2 - Backend.** NestJS skeleton with six placeholder modules answering "hello from X module"; env-based PostgreSQL settings; removed my own extras (/health, app.controller/app.service, enableCors). Tested in sandbox: all six routes respond, old routes 404, no errors in log. User confirmed on disk: 14 tables, six module files present, old files removed. The user has NOT yet reported opening the six routes in a browser.
**Step 3 - Screens + manual entry.** Auth screens first (earlier version had a separate first-launch language screen from the prompt guide; realigned to paper Screen 1: language on the setup screen). Then Dashboard + New Sale. Applied to the user's disk. First phone run CONFIRMED on 2026-10-14 (screenshot of the Dashboard with Sales Rs. 800 / Cash Rs. 800).
Earlier detours (already resolved): a first version of Step 3 included real backend shop/login APIs with scrypt hashing; removed because the paper's step 3 is app screens and backend auth belongs later. Real code was deleted, not parked; rewrite when needed (login with shopId + salted scrypt was the tested design).

---------------------------------------------------------------------
## 7. Decisions and interpretations (full log is in docs/decisions.md)
- Paper-only rule; roadmap + prompt guide retired. Paper's own 14-step order is the plan.
- Money as integer paisa; payment_method not on transaction; 14 tables.
- One shop per phone (second registration rejected); login = Shop Name + 4-digit PIN (paper Screen 1). Fingerprint, OTP recovery, voice registration NOT built.
- Customers/products are created automatically from typed names in New Sale (their screens come in later steps). Names match ignoring case.
- Udhaar adds to customer balance in the same DB transaction as the sale. Stock is NOT reduced by sales yet. No credit-limit check yet.
- Button says "Save Sale" (wireframe says NEXT; there is no next screen for manual sales).
- Dashboard buttons without screens are shown disabled.
- "Today" = shop's LOCAL day.
- Units offered: kg, bottle, pack, piece.
- New folder core/utils (money.dart). Folder guide additions made: features/dashboard, features/reports (+ backend reports module), core/voice (speech_to_text, text_to_speech, voice_command: the paper needs the system to SPEAK and hear Haan/Nahi/"Dukaan Band"), cash_ledger owned by payment module and read by closing, schema single-source rule, shop/user label fixed.

---------------------------------------------------------------------
## 8. What was tested and how
- Backend (sandbox): `npx nest start` then curl on the six routes (+ 404 for removed routes).
- Schema: loaded in Python sqlite with foreign_keys=ON; FK rejections confirmed; Dart-embedded SQL compared to the .sql file.
- Step 3 SQL: the exact SQL constants in sale_service.dart/dashboard_service.dart were extracted and run on the real schema with the paper's own example (Aslam: Sugar 3 kg Rs.390 + Oil Rs.610 = Rs.1,000 paid 400 cash + 300 Easypaisa + 300 Udhaar): sales 1000, balance 300, same-customer reuse (case-insensitive), yesterday's sale excluded from today, rejection rules, rollback on failure.
- money.dart: logic ported to Python, 19 cases.
- Dart: real tree-sitter Dart parser: no syntax errors in all 15 files; bracket balance; all imports resolve.
- Confirmed on the phone (screenshot, 2026-10-14): the app compiles and runs; Shop setup/Login led to the Dashboard; one all-cash sale of Rs. 800 was saved and shown correctly (Sales and Cash both Rs. 800). Observed cosmetic point: the 'DUKAAN BAND' button label wraps onto two lines (harmless; revisit with the clay restyle).
- NOT yet confirmed: split payment + Udhaar sale (customer balance), restart goes straight to Login, wrong-PIN message, the six backend routes in a browser.

---------------------------------------------------------------------
## 9. Open items and pending decisions
1. **Remaining phone checks for Steps 1-3** (the first run is already confirmed, see section 8). Expected: Register screen -> Login -> Dashboard (all Rs. 0) -> Add Sale (Sugar 3 kg @130, Oil 1 bottle @610, TOTAL Rs. 1,000, Cash 400 + Easypaisa 300 + Udhaar 300, customer Aslam, Remaining 0, Save) -> Dashboard: Sales 1,000, Cash 400, Easypaisa 300, Udhaar 300. Also: app restart goes straight to Login.
2. User to open `localhost:3000/shop|user|customer|product|transaction|payment` after `npm run start:dev`.
3. **Package approval:** uuid (IDs) and crypto (SHA-256 PIN hash) were added without asking. Recommended keep.
4. **Security gap:** mobile PIN hash is unsalted SHA-256; a 4-digit PIN is weak by nature. Fix later with a tested PBKDF2/Argon2 package + attempt limiting (roles/security step).
5. Language is saved on the shop but UI text is English; .arb files unused; Urdu translations need the user's review; full l10n wiring later.
6. Paper FR1 not built: fingerprint, OTP recovery (the 'Forgot PIN?' link is shown disabled), voice-assisted registration. Login now has Shop Name + PIN.
7. PostgreSQL: no tables, no connection yet; database/migrations/postgres not created. Paper puts cloud sync at step 11, so decide when the backend first needs real data.
8. The paper's order omits AI data-quality check, reminders, returns/refunds, search/filter; and has no wireframes for expense entry, returns, staff/permissions, audit-trail view, reports, flagged items. Ask the user how each screen should look when reached.
9. Folder guide: still lacks a `core/utils/` line; "Step N" labels are roadmap numbers; `app.dart` not created (MaterialApp is in main.dart); `test/` folders do not exist (guide rule 4 "tests mirror source" currently unmet).
10. Schema is written in two places (asks_schema.sql and db_helper.dart): keep identical; verify by running both and comparing tables/columns/FKs/indexes.
11. **UI style: claymorphism (user's choice, to be discussed later).** Risks to handle: low-cost phones (paper requires them; limit big soft shadows to cards/buttons, not every list row); pastel readability (dark text, big sizes); risk colours green/yellow/red must stay clearly different; Flutter has no built-in inset shadow (build a small custom one, ask before using a package). Plan: theme in core/theme, widgets ClayCard/ClayButton/ClayField in core/widgets. Suggested order: phone-test first, then theme, then restyle Login/Setup, then build later screens in clay. Main colour not chosen (default suggestion: soft blue).
12. Paper vs roadmap conflicts (user may raise with supervisor; a Word note was offered, not created): roadmap calls offline-first a core novelty but the paper explicitly does not claim it; two of the paper's six contributions (AI data-error check, Formal Financial View) sit after the pilot in the roadmap, and credit "explanation" is missing from it; the paper's own order differs from the roadmap's; OTP, fingerprint, voice registration, search/filter, encrypted local data, 2-second target, low-cost phones, Roman Urdu are not in the roadmap; roadmap has credit override (Step 10) before roles/audit (Steps 16-17).

---------------------------------------------------------------------
13. **User asked (2026-10-14) for a login with name, owner/customer, password, forgot password.** Done: shop name field; PIN kept (paper says PIN); Forgot PIN shown disabled (real OTP needs an SMS service = third-party, ask first). NOT done: 'customer' login (the paper has none: customers are Khata parties; roles are Owner/Shopkeeper/Staff). Waiting for the user to say whether 'owner or customer' means the roles Owner/Shopkeeper/Staff (staff accounts are paper step 12).

---------------------------------------------------------------------
## 10. Conventions for new code
- Every feature folder: `screens/ models/ services/` (guide rule). Backend: one module per table group with controller/service/module (+ entities/ dto/ when real).
- DB access only via `DbHelper.instance.database`; multi-table writes inside `db.transaction`.
- Money always paisa via core/utils/money.dart; timestamps UTC, "today" via localtime.
- Put SQL in `const _xxxSql` strings in the service file so it can be extracted and tested in Python.
- Any schema change = new migration file (002_...) + update asks_schema.sql + db_helper.dart (onUpgrade, bump version) + decisions.md.
- Big buttons (BigButton), digits-only formatters for amounts/PIN, dispose controllers, catch DB errors and show them.

---------------------------------------------------------------------
## 11. Next steps (paper order)
1. User: phone test + backend routes; report results (paste errors fully).
2. Paper Step 4: Customer Khata + credit limit: Screens 5 (list with balance + risk colour) and 6 (customer detail: balance, limit, risk, today's transactions, Record Payment, Send Reminder); show risk indicator and warning; the block/override belongs to Step 9.
3. Then 5 Inventory + Suppliers, 6 Payments/Cash/Expense, 7 AI, 8 Verification screen, 9 Credit engine, 10 Dukaan Band + Reports + Formal View, 11 Offline/sync/backup (PostgreSQL), 12 Roles/Audit, 13 AI Assistant, 14 Pilot.
