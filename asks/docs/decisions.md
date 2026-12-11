# Decisions Log

One line per deviation from the roadmap — what changed, and why.
Keep entries in date order, newest at the bottom.

---

- 2026-09-26 — Project scaffolded. Root structure created (mobile/,
  backend/, database/, docs/) per folder-structure-guide.md. Starting
  Step 1 (database schema + local storage).

- 2026-09-27 — Step 1 complete: 9 core tables (shop, user, customer,
  product, transaction, transaction_item, payment, cash_ledger,
  closing) created in database/schema/asks_schema.sql and mirrored in
  mobile/lib/core/database/db_helper.dart. Amounts stored as REAL
  (money precision to revisit later if needed). supplier, purchase,
  expense, audit_log tables intentionally deferred to Steps 13/15/17.

- 2026-09-27 — Step 2 complete: NestJS backend basic structure
  scaffolded (main.ts, app.module.ts, app.controller.ts,
  app.service.ts) with a GET /health endpoint to verify the server
  runs. Database (PostgreSQL) not connected yet — config/database.config.ts
  is a placeholder, real connection deferred to Step 12 (cloud sync).

- 2026-09-27 — Bug found during testing: SQLite does not enforce
  FOREIGN KEY constraints by default per-connection. Fixed by adding
  onConfigure -> 'PRAGMA foreign_keys = ON' in db_helper.dart, so
  invalid shop_id/customer_id references are now rejected at the
  database level. Verified with a manual test insert.

- 2026-09-28 — Step 1 and Step 2 both verified end-to-end on real
  hardware: backend health check tested via npm run start:dev +
  curl, and the Flutter app built and ran successfully on a physical
  Android device (Infinix X6835, Android 13), confirming all 9
  SQLite tables create correctly. Full toolchain now working on dev
  machine: Flutter 3.47.5, Android cmdline-tools + platform-tools,
  Microsoft OpenJDK 17 (moved from AppData to C:\jdk-17.0.20.101-hotspot
  after Gradle failed to resolve JAVA_HOME from the AppData path).

- 2026-10-01 — Step 3 complete: Shop registration, PIN login, and
  language selection (en/ur/roman_ur).
  * Mobile: features/auth/ (register_screen, login_screen,
    auth_service) works fully offline against local SQLite — PINs
    are SHA-256 hashed before saving, never stored in plain text.
    main.dart now routes to Login (if a shop exists) or Register
    (if not) instead of the old DB-check screen.
  * Backend: ShopModule (POST/GET /shops) and UserModule
    (POST /auth/login) added and tested via curl — all working.
  * DEVIATION: backend does not yet have a real database connection
    (Postgres is still Step 12), so ShopService stores shops in an
    in-memory array for now. This means backend data resets every
    time the server restarts — fine for now since the mobile app is
    the real source of truth (offline-first) and Step 4 is what
    actually connects mobile to this backend over the network.
  * DEVIATION: backend does not have a separate 'user' table/service
    yet — UserService reuses ShopService's store since only the
    shop OWNER logs in during Step 3. A real, separate User
    entity/table arrives with staff accounts in Step 16.

- 2026-10-08 — Audit of Steps 1-3, fixes applied:
  * MONEY: all money columns changed REAL -> INTEGER in paisa
    (Rs. 500 = 50000). Quantities (stock_quantity, quantity,
    low_stock_limit) stay REAL since kg/litre can be fractional.
    001_initial_schema.sql was edited in place because nothing had
    been committed or shipped yet; from the first commit onward,
    migrations are append-only. If the app was ever installed on a
    phone, uninstall it once so the new schema is created.
  * transaction.payment_method REMOVED: payment methods now live only
    in the payment table (a sale can be split across methods).
  * Amount sign rule: amount is always positive; 'type' decides
    direction (sale/credit/payment/return/expense).
  * AUTH (mobile): one shop per device. A second registration is
    rejected, and the Register<->Login links were removed (they led to
    dead ends / allowed two shops with the same PIN to collide).
  * AUTH (backend): GET /shops removed (unauthenticated list of all
    shops). Login now needs shopId + pin. PIN hashing switched from
    plain SHA-256 to salted scrypt. Registration validates input.
  * KNOWN GAP (mobile): mobile still hashes PIN with unsalted SHA-256.
    A 4-digit PIN is weak by nature; fix with a tested PBKDF2/Argon2
    package plus attempt limiting in the Step 16 security pass.
  * KNOWN GAP: language is saved on the shop but the UI text is still
    hard-coded English; the .arb files are not wired in yet. Wiring
    is Step 22 per the folder guide.
  * FOR LATER (Step 12): 'user' is a reserved word in PostgreSQL, so
    the Postgres migration must quote it, like "transaction".
  * FOR LATER: table definitions exist in both the .sql files and
    db_helper.dart; keep them identical until they are unified.

- 2026-10-08 — CORRECTION: realigned Steps 1-3 to docs/prompt-guide.md.
  This entry supersedes the earlier Step 2, Step 3 and audit entries
  where they disagree.
  * Step 1: transaction.payment_method RESTORED (the guide requires it;
    splitting across methods is Step 7). Money stays INTEGER paisa and
    quantities stay REAL — this is the only deliberate difference from
    the guide, and it changes representation only, not structure.
  * Step 2: now exactly per guide — six placeholder modules (shop, user,
    customer, product, transaction, payment), each answering
    "hello from X module"; PostgreSQL settings come from environment
    variables (database.config.ts, .env.example). Removed things the
    guide never asked for: /health route, app.controller/app.service,
    enableCors (CORS only matters for browsers, not a native app).
  * Step 3: now exactly per guide — frontend only, local SQLite only,
    no backend connection. Language selection is its own screen shown
    at first launch (Language -> Register -> Login). Large buttons via
    core/widgets/big_button.dart. The real backend shop/login code,
    scrypt hashing and shopId-based login were REMOVED (they belong to
    later steps; will be rewritten when needed).
  * Real PostgreSQL connection arrives in Step 4 (POST /transactions
    saves to PostgreSQL), not Step 12 as earlier notes said.
  * Fixed small bugs: text controllers are now disposed; login and
    startup catch database errors instead of spinning forever; PIN
    fields accept digits only; confirm-PIN is validated inline.
  * OPEN (needs approval, rule 6 of the guide): third-party packages
    'uuid' (ids) and 'crypto' (SHA-256 PIN hash) were added without
    asking. Kept for now; decide keep/replace.
  * KNOWN GAP: mobile PIN hash is unsalted SHA-256; fix in Step 16.
    Language is saved but UI text is English until Step 22.

- 2026-10-09 — RULE: the research paper is the ONLY source of truth.
  roadmap.docx and prompt-guide.md stay in docs/ for reference but are
  not followed. Consequences applied today:
  * Schema now matches the paper's database design: 14 tables. Added
    supplier, purchase, purchase_item, expense, audit_log. REMOVED
    transaction.payment_method: the paper keeps method and amount in
    PAYMENT (a transaction can have several payments). The paper gives
    only a one-line description per new table, so the columns are a
    minimal design of mine. Money stays INTEGER paisa (paper is silent;
    chosen to avoid float rounding). 001 was edited in place because
    nothing is committed yet. If the app ever ran on a phone, uninstall
    it once.
  * Dart schema is generated from the same SQL and was verified
    identical to asks_schema.sql (14 tables, 14 indexes, columns and
    foreign keys).
  * Folder guide gained what the paper requires but it lacked:
    features/dashboard (Screen 2), reports (mobile + backend),
    core/voice (speech-to-text, TEXT-TO-SPEECH, voice commands), and a
    home for cash_ledger (payment writes, closing reads). shop/user
    labels fixed; the schema single-source rule is now stated. The
    "Step N" labels in that guide are still roadmap numbers.
  * The paper's own build order is its section 9 (14 steps). It does not
    schedule the AI data-quality check, customer reminders or
    returns/refunds; each gets placed when we reach it.
  * OPEN: Step 3 as built (separate first-launch language screen,
    PIN-only login, one shop per device) came from the prompt guide.
    Paper Screen 1 shows Shop Name + PIN/fingerprint + Language on one
    screen. Decision pending.

- 2026-10-09 — Step 3 realigned to the paper (it had been built to the
  prompt guide, which the paper-only rule retires). Language selection is
  now on the shop-setup screen as three large choices, like paper Screen 1;
  the separate first-launch language screen is removed. Large buttons stay
  (paper FR18, Shopkeeper View). Login stays PIN-only. NOT built yet from
  paper FR1: fingerprint login, OTP account recovery, voice-assisted
  registration. Mobile code is checked statically only (brackets, imports);
  it has not been compiled or run on a phone yet.

- 2026-10-10 — Step 3 completed per the paper: Screen 2 (Dashboard) and
  Screen 3 (New Sale, manual entry). Everything is local SQLite; nothing
  talks to the backend. The paper gives wireframes only, so these are
  my interpretations (change any of them if you disagree):
  * Customer and items are typed by hand. A new name creates a row in
    customer / product automatically; their own screens come later
    (Khata = paper Step 4, Inventory = Step 5). Names match ignoring case.
  * Payment split fields: Cash, Easypaisa, JazzCash, Bank Transfer, Udhaar.
    Save is enabled only when Remaining = 0. Udhaar needs a customer name.
  * Udhaar adds to customer.current_balance in the SAME database
    transaction as the sale, so a failed save leaves nothing behind.
  * NOT done yet (belong to later steps): stock is not reduced by a sale
    (Step 5), no credit-limit check or block (Steps 4 and 9).
  * The wireframe button says NEXT; it is labelled "Save Sale" because
    there is no next screen for a manual sale.
  * Dashboard buttons whose screens do not exist yet (Khata, Payment,
    Inventory, Speak, Dukaan Band) are shown disabled; each turns on in
    its own step.
  * "Today" uses the shop's LOCAL day, not UTC (date(..., 'localtime')).
  * Item units offered: kg, bottle, pack, piece.
  * New folder: mobile/lib/core/utils (money.dart: paise <-> rupees).
  * Login now opens the Dashboard.
  CHECKED: all SQL from the Dart files was run against the real schema
  with the paper's own example (Rs. 1,000 = 400 cash + 300 Easypaisa +
  300 Udhaar), plus rollback, local-day and rejection cases; the money
  helper (19 cases); a real Dart syntax parser on all 15 files.
  NOT CHECKED: Flutter compile / type check and a run on the phone.

- 2026-10-14 — Login changed per paper Screen 1: Shop Name + PIN + LOGIN
  (shop name matched ignoring case and spaces; the PIN stays 4 digits, the
  paper says PIN, not password). "Forgot PIN?" is shown but DISABLED: the
  paper's recovery is by OTP, which needs an SMS service and the backend;
  a recovery without that check would be a security hole. A "customer"
  login does not exist in the paper (customers are Khata parties who get
  reminders; app roles are Owner, Shopkeeper, Staff). A role picker waits
  for staff accounts (paper step 12). Phone run confirmed earlier today
  (screenshot: Dashboard, an all-cash sale of Rs. 800 saved and shown).

- 2026-10-29 — Paper Step 6 (Payments, Cash and Expense tracking) built:
  Requirements 6, 14, 15 and Screen 9. No table was changed (DB stays
  version 3). Paper is silent on these, so these are my interpretations:
  * Customer paying Udhaar = TRANSACTION type 'payment' + one PAYMENT row
    + customer.current_balance lowered, in one database transaction.
    Paying more than the balance is blocked ("Balance is only Rs. X").
    Methods: Cash, Easypaisa, JazzCash, Bank.
  * CASH_LEDGER is written for CASH only: sale cash part (in), Udhaar
    payment in cash (in), every expense (out), supplier purchase/paid in
    cash (out), supplier received in cash (in). Opening cash = one
    'opening' row per local day, entered on the Cash Book screen; entering
    it again corrects that day's value. Not entered = Rs. 0.
    Expected cash = opening + in - out.
  * EXPENSE has no method column, so every expense is treated as paid in
    cash from the drawer. If expenses by Easypaisa/Bank are needed, a
    'method' column must be added (table change, needs approval).
  * Ledger starts from this build: older sales are not back-filled.
  * Actual closing cash and shortage/surplus (Req. 15) are left for Dukaan
    Band (paper Screen 11, Step 10).
  * Cash Book and Expenses open from the Payments screen; the Dashboard
    stays as in paper Screen 2 (its Payment button is now enabled).
    Customer Detail "Record Payment" is enabled when balance > 0.
  * New folders: features/payments (payment, cash book, cash_ledger helper),
    features/expenses.
  CHECKED: flutter analyze (no issues); all new SQL run against
  asks_schema.sql with the paper's example (Rs. 1,000 = 400 cash + 300
  Easypaisa + 300 Udhaar, then Rs. 200 cash payment, Rs. 150 rent,
  opening Rs. 600 -> expected Rs. 1,050).
  NOT CHECKED: a run on the phone.

- 2026-10-29 — Restored two Step 4/5A pieces that the backup had lost
  (found by the new PC tests; the handoff says both existed):
  * saveSale() reduces each item's stock in the same database transaction
    as the sale. Never below 0, and the sale is never blocked. Sales are
    not written to stock_adjustment (they are in transaction history).
  * Customer Detail "New Sale" button (user's request, not in paper
    Screen 6): opens New Sale with the customer's name filled and
    read-only, returns to the customer after saving. The user is the
    shop's first user (customer_service.saleContext) until roles (Step 12).
  * Testing on PC without a phone: sqflite_common_ffi added as a
    dev_dependency only (not in the app). Tests:
    mobile/test/steps_1_to_6_flow_test.dart (services + real schema) and
    mobile/test/app_ui_flow_test.dart (real screens, 360x780, Roboto).
    Both pass. Still open: test/widget_test.dart is the old Flutter
    template (MyApp) and does not compile; flutter_lints is missing.

- 2026-10-29 — Cleanup: removed mobile/test/widget_test.dart (old Flutter
  counter template, referenced MyApp, never compiled; the real flow is in
  app_ui_flow_test.dart). Added flutter_lints as a dev_dependency, which
  analysis_options.yaml already included. flutter analyze: no issues;
  flutter test: all pass.

- 2026-10-29 — Cleanup: removed mobile/test/widget_test.dart (old Flutter
  counter template, referenced MyApp, never compiled; the real flow is in
  app_ui_flow_test.dart). Added flutter_lints as a dev_dependency, which
  analysis_options.yaml already included. flutter analyze: no issues;
  flutter test: 14 passed. Note: on this OneDrive folder Windows sometimes
  locks build/unit_test_assets; delete that folder and run again.

- 2026-10-29 — Paper Step 7 (AI: Speech-to-Text, OCR, NLU) built:
  Requirements 2, 3, 5 and the Speak button of Screen 2. Decisions:
  * All on the phone, no paid service, no data leaves the phone (user
    chose "speak and photo and NLU" without a cloud service; a cloud
    LLM needs an API key and sends customer data to a third party).
    STT = phone's recognizer (speech_to_text); OCR = Google ML Kit
    (Latin letters only: it cannot read Urdu script, handwriting only
    when neat); NLU = my own rule-based parser (features/ai/nlu) for
    Roman Urdu, Urdu script and English. It is NOT an LLM: it only knows
    the words in lexicon.dart. An LLM can be added later behind the same
    ParsedEntry result.
  * USER DECISION: a Photo button on the Dashboard (not in paper Screen
    2). Row is now Speak | Photo; DUKAAN BAND has its own row (Step 10).
  * USER DECISION: the app speaks back what it understood (TTS,
    flutter_tts, phone's own voice). Urdu / Roman Urdu shops hear Urdu
    script with the Urdu voice; if the phone has no Urdu voice, Roman
    Urdu with an English voice. Paper Req. 4 says "shows/speaks".
  * Spoken language: Urdu -> ur_PK (Urdu script); Roman Urdu -> en_IN
    (Latin letters, so names match the Khata typed in English); English
    -> en_US. Chips on the Speak screen; default = shop language.
  * Understood: sale (items, qty, unit, price, customer, method or a
    split like "cash 400 easypaisa 300 udhaar 300"), Udhaar payment
    ("Aslam ne 500 diye"), expense ("bijli ka bill 2000"). Prices come
    from the shop's product; a spoken price wins (with a warning).
    Payment without a method -> Cash, with a warning.
  * NOTHING is saved by Step 7. NEXT opens New Sale / Record Payment /
    Add Expense filled in; the shopkeeper saves there. Paper's Confirm /
    Edit / Reject screen and "Haan / Nahi" are Step 8.
  * Recognized text is shown and can be corrected by typing.
  * Urdu-script names ("اسلم") do not match Khata names typed in English
    ("Aslam"); no transliteration yet.
  * New folder: features/ai (models, nlu, services, screens). New model
    transactions/models/sale_draft.dart. New Sale, Record Payment and
    Add Expense take optional filled-in values. No table changed.
  * Android: RECORD_AUDIO permission; queries for speech, TTS, camera;
    proguard-rules.pro (ML Kit's unused script models).
  * Tests: test/step_7_nlu_test.dart (17 parser cases, paper examples)
    and test/step_7_ui_test.dart (Speak -> New Sale -> saved; Photo ->
    expense; Speak -> payment; not understood -> NEXT off). The old
    test/widget_test.dart template had come back and was removed again.
    Each DB test now uses its own temp folder: the two Step 1-6 tests
    shared asks.db and failed when run together.
  CHECKED: flutter analyze (no issues); flutter test 32 passed (3 runs);
  flutter build apk --debug succeeds (191 MB debug APK: ML Kit OCR model
  is inside the app; a release build will be smaller).
  NOT CHECKED: real mic, camera, ML Kit and voice on a phone; 2-second
  target; low-cost phone.

- 2026-11-04 — Paper Step 8 (AI Verification screen) built: Requirement 4,
  Problem 4 ("Haan" / "Nahi"), Requirement 3 ("asks for confirmation"),
  Screen 4 and section 7.1 ("only after Confirm, the transaction is
  saved"). No table changed (DB stays version 3). Decisions:
  * New screen features/ai/screens/ai_verification_screen.dart. NEXT on
    Speak / Photo opens it (before: NEXT opened the form directly).
    A spoken entry that was understood opens it by itself, so the
    shopkeeper can stay hands-free.
  * It shows Screen 4 ("I understood:" rows, "Is this correct?",
    CONFIRM / EDIT / REJECT) and speaks the sentence plus the question in
    the shop language ("Kya yeh theek hai? Haan ya Nahi bolein.").
  * CONFIRM saves directly through the SAME services as the manual forms
    (SaleService, PaymentService, ExpenseService), so stock, Udhaar
    balance and cash book update exactly as for a typed entry. Service
    rules still apply (e.g. "Balance is only Rs. 390.") and are shown.
  * EDIT opens the filled-in form (New Sale / Record Payment / Add
    Expense); saving there ends the flow. Back from the form returns to
    Verification. REJECT saves nothing, clears the text and returns to
    Speak / Photo.
  * Voice answer (features/ai/nlu/verify_answer.dart): Haan / ji / theek /
    yes / ہاں = Confirm; Nahi / ghalat / no / mat / نہیں = Reject; badlo /
    edit / تبدیل = Edit. Edit wins over Reject, Reject over Confirm ("theek
    nahi" = Reject). Anything else = "Not clear", never saves. After a
    spoken entry the app listens by itself once the question has been
    spoken; otherwise the mic button on the screen.
  * CONFIRM is OFF when the entry is not complete, with the reason and
    "Tap EDIT": no items, price unknown, method not said, split does not
    add up, Udhaar without a customer, payment from a name not in the
    Khata. INTERPRETATION: the paper's own example "Rs. 500 Udhaar to
    Kamran" (no items) therefore needs EDIT, because a sale must have
    items (Step 3 rule). Saving amount-only Udhaar would need a new
    transaction type 'credit' that Dashboard / Khata / closing do not
    count yet: decide in Step 9 (credit engine) if wanted.
  * Credit-limit warning / block is NOT checked here: paper Step 9.
    Verified entries are not marked in the database (no column for it;
    audit trail is paper Step 12).
  * Fix: speech_to_text is one shared object and a second initialize()
    keeps the first screen's callbacks; SpeechService now puts its own
    callbacks back before listening.
  * "I understood" card moved to features/ai/screens/understood_card.dart
    (used by Speak / Photo and Verification). New service
    features/ai/services/ai_save_service.dart. TTS can now wait until it
    has finished speaking (30 s limit).
  * Tests: test/step_8_verify_test.dart (14 cases: spoken answers, when
    CONFIRM is allowed, question text) and test/step_8_ui_test.dart
    (Screen 4 shown, REJECT saves nothing, CONFIRM saves sale with stock /
    Udhaar / payment rows, CONFIRM off for missing items, EDIT and back,
    payment above balance refused, payment and photo expense confirmed).
    test/step_7_ui_test.dart now goes NEXT -> EDIT -> form.
  CHECKED: flutter analyze (no issues); flutter test 47 passed.
  NOT CHECKED: real mic / TTS / "Haan" recognition on a phone.

- 2026-11-04 — Paper Step 9 (Credit engine: limit, warning, block,
  override) built: Problem 2, Requirements 8 and 9, section 7.2, section 8
  ("credit override ... always recorded in the Audit Log"), contribution 3
  ("credit decision support with explanation"). No table changed (DB stays
  version 3; audit_log already existed). Decisions:
  * One rule, pure (features/customers/models/credit_check.dart):
    new balance = balance + new Udhaar, compared with credit_limit.
    INTERPRETATION (paper gives no numbers; same as the Step 4 risk badge):
    below 50% of limit = allowed; 50% up to the limit (inclusive) =
    WARNING, still allowed; above the limit = BLOCKED; limit 0 = no limit
    set, allowed with a note (so a customer created on the fly by a sale
    has no limit until one is set).
  * Every Udhaar sale shows the explanation, e.g. "Blocked: Aslam owes
    Rs. 1,200 + Rs. 900 = Rs. 2,100. That is Rs. 100 over the Rs. 2,000
    limit."
  * The block is enforced inside SaleService.saveSale, in the sale's own
    database transaction (CreditBlockedException, nothing saved), so every
    path is covered: New Sale, Customer -> New Sale, AI CONFIRM / EDIT.
    The screens check too, for display; the service is the real gate.
  * Override = PIN of an Owner or Shopkeeper (AuthService
    .authorizeCreditOverride; Staff cannot) + optional reason, 3 wrong PINs
    close the dialog. Saved as one AUDIT_LOG row (action 'credit_override',
    entity 'transaction' + its id, user, reason = "<reason> | <explanation>")
    in the SAME database transaction as the sale. Per-user "permission"
    (paper: "Shopkeeper with permission") arrives with roles, paper Step 12;
    until then every Shopkeeper may override.
  * New Sale: credit box under Remaining; when blocked "Save Sale" is off
    and "Override & Save" opens the PIN dialog. AI Verification: credit box,
    the warning / block is also SPOKEN in the shop language before the
    question; when blocked CONFIRM is off (also "Haan") and
    "OVERRIDE (Owner PIN)" appears. Customer Detail: "Limit reached: new
    Udhaar is blocked" / "Near the limit: Rs. X of Udhaar left".
  * Udhaar payments (money coming back) are never checked.
  * Still open from Step 8: amount-only Udhaar ("Rs. 500 Udhaar to Kamran")
    still needs items via EDIT; no 'credit' transaction type was added.
  * Backend: not touched (it has no database yet; the paper puts rules in
    the backend, but the app is offline-first until sync, paper Step 11).
  * Tests: test/step_9_credit_test.dart (rule, explanation, spoken text;
    block saves nothing; override writes sale + audit row; Owner PIN yes,
    wrong / Staff PIN no) and test/step_9_ui_test.dart (AI warning ->
    CONFIRM on; AI block -> CONFIRM off, OVERRIDE, cancel saves nothing;
    New Sale block -> wrong PIN "2 tries left" -> right PIN saves + audit
    row; Customer Detail line).
  * Test fix: with more DB test files in parallel, the UI tests failed at
    random lines (fixed real-time waits ran out on a busy PC). settle() in
    the four UI tests now also waits until the database has answered a
    "SELECT 1" (one connection, answered in order), pumping meanwhile so
    open transactions are not deadlocked.
  CHECKED: flutter analyze (no issues); flutter test 58 passed, full
  parallel suite 2 runs in a row with the new settle() (before the fix it
  failed at random lines in 3 of 3 runs).
  NOT CHECKED: on a phone (PIN dialog, spoken warning).

- 2026-11-04 — Paper Step 10 (Dukaan Band closing + Reports + Formal
  Financial View) built: Requirements 15, 17, 19, 20, Problem 6, section
  7.3, Screens 10 and 11, section 8 (Owner has the Formal Financial View).
  No table changed (DB stays version 3; CLOSING and AUDIT_LOG existed).
  * USER DECISIONS: packages 'pdf' + 'share_plus' added (Export PDF / CSV
    open the phone's share sheet; nothing leaves the phone unless an app is
    picked there). A closed day BLOCKS new entries; only the Owner's PIN
    reopens it, written to the Audit Log, then it is closed again.
  * Dukaan Band (features/closing): Dashboard button, or say "Dukaan Band"
    (also dukan/dokan band(h), دکان بند, "close the shop") on Speak.
    Screen 11: Sales | Payments (Udhaar recovered) | New Udhaar | Expenses,
    cash received / paid out, Easypaisa, JazzCash, Bank, opening cash,
    expected cash (= opening + cash in - cash out, as the Cash Book), actual
    cash typed, difference (Shortage / Surplus / Matches), stock value.
    Shown and SPOKEN in the shop language (by itself when opened by voice).
    VIEW FULL DAY lists today's sale / payment lines and expenses. CONFIRM &
    CLOSE asks once more, then saves one CLOSING row (figures taken again
    inside the database transaction) + an audit line 'day_close'.
  * Day lock (closing/services/day_lock.dart): DayLock.ensureOpen() runs
    first inside the transaction of every money / stock writer: sale,
    Udhaar payment, expense, opening cash, supplier purchase / payment /
    return, stock in / out, a new product WITH opening stock. Customers,
    credit limits and product names / prices stay editable (not money).
    Dashboard: "today is closed" banner; Add Sale / Speak / Photo say so
    instead of opening. Reopen: Owner PIN only (Shopkeeper / Staff no), 3
    tries; the old figures go into audit 'day_reopen' with the reason; the
    same CLOSING row (UNIQUE shop + date) gets the new figures on re-close.
  * Reports (features/reports, Req. 17): Today / Last 7 days / This month:
    sales by method, expenses by category, customer credit (new, recovered,
    owed now + top 5), supplier payable (+ top 5), cash in / out + last 7
    closings with shortage / surplus, stock value + low-stock count, profit
    summary. Dashboard "Reports" button next to Suppliers.
  * Formal Financial View (Screen 10, Owner only, from Reports): Sales
    revenue - Cost of sales = Gross profit - Expenses = Net profit;
    Receivables | Payables | Stock value; notes incl. Req. 19 "not
    automatically accepted by any bank or lender". CSV (UTF-8 + BOM for
    Excel, rupees with 2 decimals) and PDF (A4, built-in Latin font: an
    Urdu-script shop name would not show) use the same lines as the screen.
  * INTERPRETATIONS (paper gives no accounting method): cost of a product =
    its LATEST purchase unit cost; sales of products never bought from a
    supplier have no cost and are listed as "sales without a known cost"
    (profit is then an upper bound, the report says so). Stock value = stock
    x that cost, else x sale price (counted and noted). Receivables =
    customers' Udhaar; Payables = supplier balances above 0. "Today" /
    periods = the shop's local days.
  * Bugs found by the new UI test and fixed: Screen 11 tiles overflowed on a
    360 px phone (fixed-height grid -> rows sized by content); after saying
    "Dukaan Band" the Dashboard said "Saved" instead of "Day closed".
  * Tests: test/step_10_reports_test.dart (13: cost of sales, stock value,
    periods, statement, notes, CSV, spoken summary, command words; on the
    real schema: full report figures, expected cash, CONFIRM & CLOSE row +
    audit, every writer refused on a closed day, reopen Owner-only + audit,
    re-close updates the same row) and test/step_10_ui_test.dart (voice
    command -> Screen 11 -> shortage -> full day -> close -> Add Sale
    refused -> Reports -> Formal View -> wrong / right Owner PIN reopen).
    step_7_ui_test / app_ui_flow_test now expect DUKAAN BAND on.
  CHECKED: flutter analyze (no issues); flutter test 72 passed, 2 full runs;
  flutter build apk --debug succeeds with the two new packages.
  NOT CHECKED: on a phone (share sheet, PDF opened in a viewer, TTS).
- 2026-11-04 — Paper Step 11 (Offline + Cloud sync + Backup) postponed on
  the user's request ("implement step 12 for now we implement step 11
  later"). Step 12 done first; Step 11 still open.
- 2026-11-04 — Paper Step 12 (Roles, permissions and Audit Trail) built:
  Req. 24 (Audit Log), Req. 25 (Staff Roles), section 8 (Owner /
  Shopkeeper / Staff), non-functional "secure authentication".
  * TABLE CHANGE (user approved): user.permissions TEXT (comma list, NULL =
    the role's defaults) and user.active INTEGER NOT NULL DEFAULT 1. DB
    version 3 -> 4 (DbUpgrades.addUserAccess; also run on a fresh install);
    database/migrations/sqlite/004_user_access.sql documents it. No new
    package (PBKDF2 is built on the existing `crypto` package).
  * Permissions (auth/models/permissions.dart): sales (Add Sale, Speak,
    Photo), khata, payments (Udhaar payments, Cash Book, expenses),
    inventory, suppliers, dukaan_band, reports, credit_override (also
    changes credit limits). Owner = all. Shopkeeper default = sales, khata,
    payments, inventory, suppliers, dukaan_band (paper section 8). INTERP.:
    Staff ("only what the Owner allows") starts with sales only; credit
    override is a tick the Owner gives (paper 7.2 "Owner/Shopkeeper WITH
    PERMISSION"), not a Shopkeeper default. Never grantable (Owner only):
    staff accounts, Formal Financial View, Audit Trail, reopening a closed
    day, transaction reversal.
  * Login = shop name + PIN, and the PIN identifies WHO logs in, so PINs are
    unique among the shop's active people (checked when adding, resetting,
    switching on). Session.current = the logged-in person (set at login and
    by the Dashboard); Dashboard shows "Name (Role)" + Logout, and only the
    permitted buttons; the Owner menu (top bar) holds Staff and Audit Trail
    so today's figures + buttons still fit on a 360 x 780 screen. Inside
    screens: Customer Detail New Sale (sales), Record Payment (payments),
    Change limit (credit_override), Reverse (Owner); AI Verification
    CONFIRM / EDIT need sales (sale) or payments (payment / expense).
    INTERP.: services keep working without a Session (service tests); the
    gate is the UI, the Owner-only actions are also checked in services.
  * Secure PINs (auth/services/pin_hasher.dart): PBKDF2-HMAC-SHA256, 5000
    rounds, random 16-byte salt per person, stored
    'pbkdf2$5000$<salt>$<hash>', constant-time compare. Old SHA-256 rows
    still log in and are rewritten as PBKDF2 at that login. 5 wrong PINs in
    a row lock the login for 30 s (in memory, per app run). A 4-digit PIN
    stays weak by nature; this slows guessing, it does not make it strong.
  * Staff screen (Owner menu -> Staff): add Shopkeeper / Staff (name, role,
    own PIN, ticks prefilled with the role's defaults), change ticks, New
    PIN, Switch Off / Switch On. Nobody is deleted (history keeps the
    name). INTERP.: Switch On asks for a NEW PIN, because salted hashes
    cannot be compared, so the app cannot tell whether someone else got
    the old PIN meanwhile. The Owner's own access cannot be changed.
  * Transaction reversal (transactions/services/reversal_service.dart):
    Owner PIN + reason, from Customer Detail (undo icon) and VIEW FULL DAY
    (long-press). Never deleted: status 'active' -> 'reversed' (reports,
    Dashboard, Full Day already count active only). Sale: stock back, Udhaar
    part off the customer's balance, cash part out of the drawer (cash
    ledger 'out' "Reversal: ..."). Udhaar payment: amount back on the
    balance, cash part out of the drawer. Easypaisa / JazzCash / Bank are
    given back outside the app; the audit reason lists them. Refused on a
    closed day (Dukaan Band). INTERP.: any day's active sale / payment can
    be reversed; the cash goes out of TODAY's drawer.
  * Audit Trail (audit/, Owner menu -> Audit Trail): every audit_log row
    newest first with person, local time, reason; filter chips per action.
    AuditService.record is the shared writer. New rows: permission_change
    (add person / ticks / switch off-on), pin_reset, transaction_reversal,
    credit_limit_change ("Aslam: Rs. 5,000 -> Rs. 3,000", only when it
    changes), stock_adjustment (damaged / expired / correction; stock in is
    not an adjustment), opening_cash_change (only a correction of an
    existing opening). Existing: credit_override, day_close, day_reopen.
  * Tests: test/step_12_roles_test.dart (14: role defaults, stored
    permissions, PBKDF2 known answers for P="password" S="salt" c=1,2,
    salted hash + legacy verify; on the real schema: legacy PIN upgraded
    at login, add Staff + unique PIN + Owner-only, ticks / switch off-on /
    new PIN + audit text, override needs the tick, reopen needs the Owner,
    lockout, audit hooks, sale + payment reversal effects, Audit Trail
    list, no reversal on a closed day) and test/step_12_ui_test.dart
    (Owner adds Bilal -> Logout -> Bilal sees only Sales buttons -> Owner
    gives Khata -> Audit Trail -> Owner reverses Aslam's sale -> Bilal has
    Khata but no Reverse / Change limit / Record Payment).
  * Bug found by the full run and fixed: a third button row pushed
    "TODAY" off a 360 x 780 screen -> Staff / Audit Trail moved to the
    Owner menu.
  CHECKED: flutter analyze (no issues); flutter test 87 passed.
  NOT CHECKED: on a phone; an upgrade of a real v3 database on a phone
  (the v3 -> v4 path is the same ALTER TABLEs the fresh install runs).
- 2026-11-04 — Paper Step 13 (AI Business Assistant, Q&A) built:
  Requirement 22 "AI Business Questions", Screen 12 "ASK ASKS", 4.1 / 4.3
  "AI Business Q&A -- answers questions about sales, credit and expenses
  using the shop's own recorded data". No table change, no new package.
  * On the phone, offline, like the Step 7 NLU (no cloud AI / LLM, no API
    key): ai/nlu/business_question.dart matches the question to ONE topic +
    period (Roman Urdu, English, Urdu script; Khata / supplier / product
    names from the shop's own lists, "cheeni" finds the shop's Sugar);
    ai/services/assistant_service.dart takes the figures from the existing
    services (ReportService, CustomerService, CashService, InventoryService,
    SupplierService), so answers match the Reports and Dashboard exactly;
    ai/nlu/business_answer.dart words the answer in the shop's language.
  * Topics: the paper's three (sales, one customer's Udhaar, expenses) and,
    INTERPRETATION, the other figures the app keeps: total Udhaar, Udhaar
    given / paid back, cash that should be in the drawer (always "now"),
    net profit (says when some items have no purchase cost, Step 10 rule),
    stock of a product, low stock, owed to one supplier / all suppliers.
    Periods: aaj / kal (yesterday) / pichle hafte or 7 din / is mahine;
    default today. Anything else -> "Main ye sawal nahi samjha" + the
    paper's example questions.
  * Screen 12 (ai/screens/assistant_screen.dart): the three example
    questions as tap chips (with the first Khata name instead of "Aslam"),
    mic (phone STT, shop language) or "Type your question", answers as a
    chat list, each answer also spoken (phone TTS, same fallback as Step
    8). Dashboard "Ask" sits beside DUKAAN BAND (the paper's Screen 2 puts
    Speak in that line), so the Dashboard still fits a 360 x 780 screen.
  * Step 12 roles on answers: everyone may open Ask; each answer needs the
    permission of the screen that shows that figure: today's sales none
    (on the Dashboard already), other periods' sales and profit Reports,
    Udhaar Khata, expenses / cash Payments, stock Inventory, suppliers
    Suppliers. Otherwise "Ye maloomat aap ke liye band hai. Owner se
    poochein."
  * INTERP.: "kal" is read as yesterday (questions are about the past). A
    question with a sale word and a product ("aaj kitni cheeni bechi") gets
    the day's total sales, not per product.
  * Tests: test/step_13_assistant_test.dart (10: the paper's three, Urdu
    script, English, periods, other topics; sentences in three languages;
    permission per topic; on the real schema: figures from the records,
    Staff refused Udhaar / expenses / month sales / stock / profit) and
    test/step_13_ui_test.dart (Ask beside DUKAAN BAND with TODAY still on
    screen -> example chip -> typed question -> not understood -> Staff
    told to ask the Owner).
  CHECKED: flutter analyze (no issues); flutter test 98 passed.
  NOT CHECKED: on a phone (spoken questions through the phone's STT, the
  spoken answer).
- 2026-11-05 — UI pass (user: "before doing step 11 lets do some magical
  with ui to make it beautiful"). Kept inside the paper's Req. 18
  "Shopkeeper View" (large buttons, simple words, icons, voice, simple
  colors) and Usability (low text). No new package, no table change, no
  screen text or flow changed (all tests still find the same words).
  * core/theme/app_theme.dart: one theme for the whole app, seed colour
    deep Khata green (AppColors.seed; change it to re-colour the app).
    Same meaning everywhere: money = green, Udhaar = amber, Easypaisa /
    JazzCash / Bank have their own colour + icon (methodIcons). Rounded
    white cards, filled rounded inputs, flat rounded buttons, floating
    snackbars, green app bars.
  * Dashboard: TODAY is a green gradient card (big sales figure, date,
    Cash / Easypaisa / JazzCash / Bank pills with icons, amber Udhaar
    line); the buttons are coloured icon tiles, 3 per row (Add Sale,
    Khata, Payment, Inventory, Suppliers, Reports, Speak, Photo, Ask);
    DUKAAN BAND full width below with a shop icon. Owner menu items have
    icons. Ask moved from beside DUKAAN BAND to the tile grid (9 tiles =
    3 full rows); everything still fits a 360 x 780 screen.
  * Login / Shop setup: brand header (logo, "ASKS", "Smart Khata for your
    dukaan") with the form on a white panel; fields have icons; Login /
    Register buttons have icons; "0/4" PIN counter hidden on Login.
  * Khata list: rows are cards with the customer's initial (amber when
    they owe Udhaar). Payments list: coloured method icon per line. Ask
    (Screen 12): green welcome card, example questions with icons.
  * Buttons on 16 screens had their own bare font size; removed so all use
    the theme's 20 pt style (same look everywhere). Unit dropdowns use the
    theme's text style.
  CHECKED: flutter analyze (no issues); flutter test 98 passed; screens
  rendered to images on the PC and looked at (Login, Dashboard, New Sale,
  Khata, Payments, Dukaan Band, Ask).
  NOT CHECKED: on a phone (real fonts, Urdu script in the new cards).
- 2026-11-06 — Smarter ASK ASKS (user: "make ask feature more intelligent,
  speak function also, ocr also, keyword based structure"). Still on the
  phone, offline, no LLM / API key, no new package, no table change.
  * ai/nlu/ask_keywords.dart: keyword structure. CONCEPTS (sales, udhaar,
    expense, top, summary, method, ...) -> word sets in 3 languages; INTENT
    RULES (required concepts, bonus words, blocking words, needed name)
    scored 2 per concept + 3 per name + bonus, best wins, ties by order.
    Spelling slips forgiven: doubled letters ignored, one wrong letter in
    6+ letter words (never short words: bachi / bechi). Names: one slip in
    5+ letter words, never on a word Ask already knows.
  * New topics: product sold ("aaj kitni cheeni biki"), best sellers, who
    owes most Udhaar, purchases, Easypaisa / JazzCash / Bank received,
    expenses per category ("bijli ka kharcha"), day summary ("aaj ka
    hisaab"), help ("madad"). INTERP.: "aaj kitni cheeni bechi" now gives
    Sugar sold (was the day's total sales, 2026-11-04 entry).
  * Periods: parson, pichle mahine, is saal, pichle saal, "N din".
  * Follow-ups ("aur kal?", "aur Bilal ka?") keep the previous topic;
    "aaj ki sale aur kharcha" is two questions, each with its own
    permission. Suggestion chips after every answer (all are tested to be
    understood by the parser).
  * Speak: answers spoken on / muted (kept while the app runs), "Say
    again" on each answer, Hands-free mode (listens again after speaking;
    "bas" / "stop" / "shukriya" or silence ends it).
  * Photo (ML Kit OCR, Latin letters only): a written question is
    answered; otherwise ai/nlu/receipt_reader.dart reads it as a parchi:
    items, stated total (Grand / Net wins over Total, Sub Total ignored),
    does it add up, plus the balance of a Khata customer / supplier named
    on it. Dates, times, phone numbers, cash / change / tax lines are not
    items.
  * Permissions: product sold, best sellers, summary -> Reports; who owes
    most -> Khata; methods -> Payments; purchases -> Suppliers.
  * Tests: test/ask_smart_test.dart (14) and Screen 12 checks added to
    test/step_13_ui_test.dart.
  CHECKED: flutter analyze (no issues); flutter test 148 passed.
  NOT CHECKED: on a phone (Hands-free with real STT / TTS, OCR of real
  receipts).
- 2026-11-07 — Payments: Payment History, Cash Book / Expenses buttons and
  screens redesigned (user: "add payment history, adjust cashbook and
  expenses button width and height, text breaks onto two lines, make cash
  book and expenses beautiful"). No table change, no new package.
  * Payments (Screen 9): Cash Book / Expenses were two outlined buttons
    whose 20 pt theme text wrapped on a 360 px phone. Now three fixed
    96 px tiles in one row (Cash Book, Expenses, History): icon on top,
    one-line label that shrinks rather than wraps.
  * Payment History (payments/screens/payment_history_screen.dart,
    PaymentService.history): every PAYMENT row of sales and Udhaar
    payments; Today / Yesterday / 7 days / This month / All; method chips;
    All types / Sales / Udhaar paid; customer search; totals card
    (received, Udhaar given, Udhaar back) and per-method pills; grouped by
    day. INTERP.: reversed entries are listed crossed out with a
    "Reversed" pill and not counted. Supplier payments stay on the
    Suppliers screen. Max 1000 rows per query.
  * Cash Book: expected cash as the green hero card; "Today's drawer"
    card (opening with edit, cash received, cash spent, in/out bar);
    entries as coloured cards with an All / Cash in / Cash out filter.
  * Expenses: red hero card (this month, today, entries, most spent on),
    "Where the money went" per category with % bars, category filter,
    list by day with a colour + icon per category; "+ Add Expense" kept.
  * Tests: app_ui_flow_test checks the new Expenses card text, Payment
    History (method filter) and scrolls back to the Cash Book hero.
  CHECKED: flutter analyze (no issues); flutter test 148 passed; Payments,
  Cash Book, Expenses, Payment History rendered at 360 px and looked at.
  NOT CHECKED: on a phone.

- 2026-11-06 — Customer screen redesign, credit-limit editor, and edit /
  remove / restore for Customers, Inventory, Suppliers (user: "redesign the
  customer screen and specifically where limit is set ... apply CRUD on
  customer, inventory, supplier, make them updatable and deletable, more
  flexible").
  * SCHEMA CHANGE — DB version 6: `archived INTEGER NOT NULL DEFAULT 0` on
    customer, product, supplier (DbUpgrades.addArchived, also run in
    onCreate). Existing rows get 0; nothing else changes.
  * Remove rule (core/database/removal.dart): no history -> deleted for
    good; has history -> archived (hidden from lists, history and reports
    kept, restorable from an "Archived" screen). Refused while a customer
    owes / has advance, or while a supplier balance is open. A product with
    stock left asks "Set 0 & remove": the stock goes to 0 as a normal stock
    correction (so it is in the history), then it is archived.
    INTERP.: chosen over hard delete because sales, payments, purchases and
    audit rows point at these records; deleting would break history.
  * Archived customers get no auto-reminders; archived products are out of
    stock value, report stock list and low stock. A sale typed with an
    archived customer / product name brings it back (no duplicate created).
    Adding a new record with an archived name is refused with "Restore
    them from Archived".
  * Audit Trail: record_edit / record_delete / record_archive /
    record_restore. Supplier edit (name, phone) is new; duplicate names
    refused.
  * UI: Khata list — Total Udhaar hero, filters (owes / near limit /
    reached / no limit), sort, cards with limit-usage bar and a "⋮" menu
    (Edit, Change limit, Remove). Customer detail — gradient profile card,
    tap-to-call, Credit limit card with a ring gauge, limit / left / over
    stats and warnings. New credit-limit editor (sheet + Add/Edit form):
    − / + by Rs. 500, quick amounts (No limit ... 50,000), live preview of
    what the limit means for the current Udhaar. Inventory and Suppliers
    cards got the same "⋮" menu; Edit screens have Remove; app bars open
    Archived lists.
  * Fix: stock history ties in the same second now sort by insertion
    order (rowid), not by the random adjustment id.
  * Tests: test/crud_test.dart (8) — delete vs archive vs refused for all
    three, restore, sale un-archives, product out of reports, audit rows.
  CHECKED: flutter analyze (no issues); flutter test 156 passed; Khata
  list, customer detail, limit sheet, Add Customer, ⋮ menu, Inventory,
  Suppliers rendered at 360 px and looked at.
  NOT CHECKED: on a phone; upgrade of a real v5 database on a device (the
  v5 -> v6 path is covered only by the onUpgrade code, not a device test).

- 2026-11-06 — History tabs, Day Summary + download, supplier details, app
  language, header, inventory cards, Ask voice (user: "add tabs in history
  of yesterday, last week, last month, this year, last year ... any specific
  year and month; phone view is also dark, remove it; whole app language
  urdu and english; chatbot speak not workable, every answer should speak;
  dukaan band -> day summary with export; more supplier info; attractive
  header; damage / expire card not visible; urdu / roman urdu in chatbot").
  * SCHEMA CHANGE — DB version 7: supplier.company, contact_person, email,
    address, supplies, notes (TEXT, NULL). DbUpgrades.addSupplierDetails,
    also run in onCreate; database/migrations/sqlite/007_supplier_details.sql.
  * Business History: Yesterday / 7 days / 30 days / This month / Last month
    / This year / Last year / 12 months, plus "Pick month / year" (any year
    back to the first sale, any month or the whole year). Each compares with
    the period before (day before, same days last month, previous month,
    previous year). Running month / year stop at today.
  * Settings: "Phone" theme removed (on a phone in dark mode it looked
    exactly like Dark); a saved 'system' choice now loads as Light. New
    Language card: App language English / اردو (shared_preferences
    'app_language'; Urdu turns the app right-to-left) and Ask chatbot
    language English / Roman Urdu / اردو ('assistant_language'; changing the
    app language sets it too). INTERP.: translation is core/i18n/tr.dart
    (`'text'.tr`, English fallback) on Dashboard, Settings, History, Day
    Summary, Inventory, Suppliers and Ask; other screens still English.
    flutter_localizations not added (needs a network pub get), so Material's
    own texts (date picker etc.) stay English.
  * Dukaan Band renamed Day Summary on every label, spoken sentence and
    message. Saying "Dukaan Band" still works; "day summary" / "din ka
    khulasa" / "دن کا خلاصہ" added. Download (app bar + button): PDF or CSV,
    Save on phone or Share; rows = summary + cash count (opening, expected,
    counted, difference, closed or not) + every Full Day section.
  * Suppliers: Add / Edit form in Basic / Contact / More groups (email is
    checked); detail screen "Supplier info" card with Call, WhatsApp, Send
    email and Open map; list cards show company and email; search also
    matches company and phone.
  * Dashboard header: logo tile, "ASKS · SMART KHATA", shop name (shrinks to
    fit), owner initials + name + role pill. Tooltips unchanged.
  * Inventory: the three cramped hero stats replaced by four tiles (Low,
    Out, Damaged, Expired) with own colours; tap opens the tab. Damaged /
    Expired boxes use ink text (the dark-yellow text was unreadable).
  * Ask: every answer is spoken with force (own speaker button; Settings >
    Speak replies no longer silences Ask or its "Say again" — that was why
    the speak button seemed dead). Text is written word by word while it is
    spoken (TTS progress, else a time estimate). Language button in the app
    bar. Urdu voice detection uses isLanguageInstalled on Android (Google TTS
    lists Urdu before the voice is downloaded, which spoke nothing); a
    missing Urdu voice / recognizer shows how to install it. Retry once if
    the engine refuses a speak.
  * Tests: test/history_supplier_daysummary_test.dart (12); label updates in
    step_7/10/12/13 and app_ui_flow tests.
  CHECKED: flutter analyze (no issues); flutter test 174 passed; Dashboard,
  Inventory, Settings, History + picker, Day Summary, Supplier form and
  detail rendered at 360 px and looked at.
  NOT CHECKED: on a phone (TTS / STT in Urdu, word-by-word progress, file
  save dialog, RTL layout with real Urdu font); v6 -> v7 upgrade on a device.
