# ASKS — Project Folder & File Structure Guide

This structure is designed to match your 22-step roadmap exactly, so that
when you paste a step's prompt, the AI knows exactly where new files
should go — no confusion, no scattered files, no mess later.

---

## 1. Root Structure (Monorepo)

Keep everything in **one repository**, with clear top-level separation.
This makes it easy for your AI coding tool to see the whole project at
once.

```
asks/
├── mobile/                  # Flutter app (Frontend)
├── backend/                 # NestJS API (Backend)
├── database/                # Schema, migrations, seed data
├── docs/                    # Roadmap, prompt guide, notes
├── .gitignore
└── README.md
```

**Rule:** never mix Flutter and NestJS code in the same folder. Each has
its own dependency files (`pubspec.yaml` vs `package.json`) and should
stay fully separate.

---

## 2. `mobile/` — Flutter App Structure

Organized by **feature**, not by file type. This matches how your
roadmap steps are built (each step = one feature folder), so each
AI-coding session touches one clear folder.

```
mobile/
├── lib/
│   ├── main.dart
│   ├── app.dart                     # App-wide setup, theme, routing
│   │
│   ├── core/                        # Shared across all features
│   │   ├── database/
│   │   │   ├── db_helper.dart       # SQLite connection (Step 1)
│   │   │   └── migrations/
│   │   ├── network/
│   │   │   └── api_client.dart      # Backend API connection (Step 4)
│   │   ├── sync/
│   │   │   └── sync_service.dart    # Offline/online sync (Step 12)
│   │   ├── constants/
│   │   ├── theme/
│   │   └── widgets/                 # Shared buttons, dialogs, etc.
│   │
│   ├── features/
│   │   ├── auth/                    # Step 3: registration, login, language
│   │   │   ├── screens/
│   │   │   ├── models/
│   │   │   └── services/
│   │   │
│   │   ├── transactions/            # Step 4: manual entry
│   │   │   ├── screens/
│   │   │   ├── models/
│   │   │   └── services/
│   │   │
│   │   ├── khata/                   # Step 5: customer khata + credit
│   │   │   ├── screens/
│   │   │   ├── models/
│   │   │   └── services/
│   │   │
│   │   ├── inventory/               # Step 6
│   │   ├── payments/                # Step 7
│   │   │
│   │   ├── ai_capture/              # Step 8-9: voice/OCR + AI verification
│   │   │   ├── screens/
│   │   │   │   └── ai_verification_screen.dart
│   │   │   ├── services/
│   │   │   │   ├── speech_to_text_service.dart
│   │   │   │   ├── ocr_service.dart
│   │   │   │   └── nlu_extraction_service.dart
│   │   │   └── models/
│   │   │
│   │   ├── closing/                 # Step 11: dukaan band + reports
│   │   ├── suppliers/                # Step 13
│   │   ├── expenses/                 # Step 15
│   │   ├── roles/                    # Step 16
│   │   ├── audit_trail/              # Step 17
│   │   ├── ai_quality_check/         # Step 18
│   │   ├── ai_assistant/             # Step 19
│   │   ├── financial_view/           # Step 20
│   │   └── notifications/            # Step 21
│   │
│   └── l10n/                        # Step 3 + Step 22: language files
│       ├── app_en.arb
│       ├── app_ur.arb
│       └── app_roman_ur.arb
│
├── test/                            # Mirrors lib/features/ structure
├── assets/
│   ├── icons/
│   └── images/
├── pubspec.yaml
└── README.md
```

**Each feature folder always has the same 3 sub-folders** (`screens/`,
`models/`, `services/`). This consistency means you never have to think
about "where does this go" — and neither does your AI tool.

---

## 3. `backend/` — NestJS API Structure

Organized by **module**, matching your database tables and roadmap
steps. NestJS is built for this pattern natively.

```
backend/
├── src/
│   ├── main.ts
│   ├── app.module.ts
│   │
│   ├── common/                      # Shared across modules
│   │   ├── guards/                  # Auth guards (Step 16: roles)
│   │   ├── interceptors/
│   │   ├── decorators/
│   │   └── filters/
│   │
│   ├── config/
│   │   ├── database.config.ts
│   │   └── env.validation.ts
│   │
│   ├── modules/
│   │   ├── shop/                    # Step 2-3
│   │   ├── user/                    # Step 2-3, roles added Step 16
│   │   ├── customer/                 # Step 5
│   │   ├── product/                  # Step 6
│   │   ├── transaction/              # Step 4
│   │   │   ├── transaction.controller.ts
│   │   │   ├── transaction.service.ts
│   │   │   ├── transaction.module.ts
│   │   │   ├── entities/
│   │   │   └── dto/
│   │   ├── payment/                  # Step 7
│   │   ├── credit/                   # Step 5 + Step 10 (limit, block, override)
│   │   ├── closing/                  # Step 11
│   │   ├── supplier/                 # Step 13
│   │   ├── returns/                  # Step 14
│   │   ├── expense/                  # Step 15
│   │   ├── audit-log/                # Step 17
│   │   ├── notifications/            # Step 21
│   │   │
│   │   └── ai/                       # Step 8, 9, 18, 19
│   │       ├── stt/
│   │       ├── ocr/
│   │       ├── nlu/
│   │       ├── data-quality/         # Step 18
│   │       └── assistant/            # Step 19
│   │
│   └── sync/                         # Step 12: offline/online reconciliation
│
├── test/                             # Mirrors src/modules/ structure
├── package.json
└── README.md
```

**Rule:** every module owns its own `entities/` and `dto/` — never define
the same entity in two modules. If two modules need the same data (e.g.
`transaction` and `credit` both need Customer), **import** the Customer
entity from the `customer` module instead of duplicating it.

---

## 4. `database/` — Schema & Migrations

Kept **separate from both apps** so you have one source of truth for the
data model, and both Flutter (SQLite) and NestJS (PostgreSQL) migrations
reference the same design.

```
database/
├── schema/
│   └── asks_schema.sql              # Master schema (Step 1)
├── migrations/
│   ├── sqlite/                      # Local DB migrations
│   └── postgres/                    # Cloud DB migrations
└── seed/
    └── sample_data.sql              # Test data for development
```

**Rule:** any schema change gets a new migration file — never edit an old
migration after it's been used. This is what prevents the "AI silently
changed the schema and broke everything" problem.

---

## 5. `docs/` — Project Documents

Keep your planning documents inside the repo itself, not just in chat, so
they travel with the code and stay version-controlled.

```
docs/
├── roadmap.md                       # Your 22-step development roadmap
├── prompt-guide.md                  # Vibe-coding prompt guide
├── research-paper.pdf               # Original research paper
├── pilot-feedback.md                # Notes from pilot testing
└── decisions.md                     # Log of any changes to plan, and why
```

`decisions.md` is worth keeping from day one — every time you deviate
from the roadmap (e.g. "AI suggested X instead of Y, I approved it because
Z"), write one line there. This alone prevents most future "why did I do
it this way" confusion.

---

## 6. Golden Rules to Avoid Future Problems

1. **One feature = one folder**, on both frontend and backend. Never let
   a step's code spread across unrelated folders.
2. **Never duplicate models.** If `Customer` exists in the backend
   `customer` module, every other module imports it — it doesn't get
   redefined.
3. **Migrations only move forward.** Fix mistakes with a new migration,
   never by editing a committed one.
4. **Tests mirror source structure.** `test/features/khata/` tests
   `lib/features/khata/`. This makes it obvious what's untested.
5. **Commit after every roadmap step**, not mid-step. Use the step number
   in the commit message (e.g. `"Step 9: AI verification screen"`) so
   your Git history reads like your roadmap.
6. **`docs/decisions.md` is not optional.** Solo + AI-assisted projects
   drift the most when there's no written trail of *why* something was
   built a certain way.

---

## 7. Suggested `.gitignore` Starting Points

```
# Flutter
mobile/.dart_tool/
mobile/build/
mobile/.flutter-plugins
mobile/.flutter-plugins-dependencies

# NestJS
backend/node_modules/
backend/dist/

# Environment secrets
*.env
*.env.local

# Database files (keep schema, not local data)
database/*.sqlite
database/*.db
```
