# Settle Up

Settle Up is a Splitwise-style expense-splitting app that runs entirely on your own machine.

| Layer | Stack |
|---|---|
| App | Flutter (Android, iOS and Web): Riverpod, go_router, Dio, fl_chart, Material 3 |
| API | Node.js 20+ with Express 5, TypeScript, Zod and Drizzle ORM |
| Database | PostgreSQL 16 in Docker (Colima on macOS), with optional pgAdmin |

```
Settle Up/
├─ docker-compose.yml        Postgres (+ pgAdmin with --profile tools)
├─ scripts/setup-mac.sh      one-time setup: Node, Colima/Docker, DB, deps, platforms
├─ backend/                  REST API  →  http://localhost:4747  (docs at /docs)
│  ├─ src/core/              pure money math: splits, balances, debt simplification, FX
│  ├─ src/modules/           auth · me · friends · groups · expenses · settlements · activity · insights · meta
│  ├─ src/db/                Drizzle schema, migrate, seed
│  ├─ drizzle/               SQL migrations
│  └─ tests/                 vitest – unit + API integration tests (real Postgres)
└─ app/                      Flutter client
   └─ lib/
      ├─ core/               theme, icons, router, API client, shared widgets, utils
      ├─ data/               models, repository, Riverpod providers
      └─ features/           auth · shell · groups · friends · expense · settle · activity · insights · account
```

---

## 1. One-time setup (macOS)

```bash
cd ~/Desktop/"Settle Up"
bash scripts/setup-mac.sh
```

The script is safe to re-run. It does the following:

- Updates Node through your existing `nvm` if it's older than v20.
- Installs Colima, the Docker CLI and Docker Compose through Homebrew, then starts Colima.
- Starts Postgres, installs backend dependencies, runs migrations and seeds demo data.
- Runs `flutter create` for the android, ios and web platforms, then patches:
  - Android: permission for plain-HTTP (cleartext) calls to your local server
  - iOS: camera and photo-library permission prompts, and local HTTP access

## 1b. One-time setup (Windows 10/11)

1. **Get the project**: `git clone` your repo, or unzip a copy made without `backend/node_modules`, `app/build` and `app/.dart_tool`.
2. **Install Flutter** (https://docs.flutter.dev/get-started/install/windows), add `flutter\bin` to PATH, and for the Android emulator install Android Studio. Check with `flutter doctor`.
3. **Run the setup script** in PowerShell from the project folder:

   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\setup-windows.ps1
   ```

   It installs Node LTS and Docker Desktop with `winget` if missing, starts Postgres (Docker creates the database and user), creates all tables (`npm run db:migrate`), loads demo data (`npm run db:seed`) and generates the Flutter platform folders. If Docker Desktop was just installed, open it once (it may enable WSL 2 and ask for a restart) and run the script again. Port 5433 taken? Add `-PgPort 5434`.
4. **Run it** (two PowerShell windows):

   ```powershell
   cd backend; npm run dev          # API on http://localhost:4747
   cd app; flutter run -d chrome    # or your Android emulator
   ```

Notes for Windows:

- iOS builds need a Mac; Android and web work on Windows.
- Allow Node through the firewall (private networks) if you test on a real phone over Wi-Fi.
- **Without Docker**: install PostgreSQL 16 (`winget install PostgreSQL.PostgreSQL.16`), run `CREATE USER settleup WITH PASSWORD 'settleup' CREATEDB; CREATE DATABASE settleup OWNER settleup;` once, set `DATABASE_URL` in `backend/.env` to port 5432, then `npm install`, `npm run db:migrate`, `npm run db:seed` in `backend` and `app\tool\setup_platforms.ps1` for Flutter. Docker Desktop needs a paid licence at larger companies – check before installing it on a work machine.
- **Bring your data across**: on the old machine `docker exec settleup-postgres pg_dump -U settleup settleup > settleup.sql`; on the new one start Postgres, skip migrate/seed, then `Get-Content settleup.sql | docker exec -i settleup-postgres psql -U settleup settleup`.

## 2. Run it

```bash
# Terminal 1 – database (if not already running) + API with hot reload
docker compose up -d postgres
cd backend && npm run dev

# Terminal 2 – app
cd app
flutter run -d chrome          # web
flutter run -d emulator-5554   # Android emulator (uses http://10.0.2.2:4747)
flutter run -d "iPhone 16"     # iOS simulator   (uses http://localhost:4747)
```

**A real phone on the same Wi-Fi** needs your Mac's LAN IP. The API prints it when it starts.

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:4747
```

### Demo accounts (seeded)

| Login | Password |
|---|---|
| aarav@demo.dev / priya@demo.dev / rohan@demo.dev / sneha@demo.dev | `password123` |
| Phone `+919999900001` | The OTP is printed in the API console and auto-filled in dev |

The demo data includes:

- A **Goa Trip** group with all four split types, a multi-payer expense, a guest member and a payment
- A **Flat 302** group with five months of rent and bills plus a monthly recurring WiFi bill
- Non-group expenses in INR and AED

## 3. Useful commands

| | |
|---|---|
| `npm run dev` | API with hot reload |
| `npm test` | Unit + integration tests (creates a `settleup_test` DB automatically) |
| `npm run typecheck` | TypeScript check |
| `npm run db:reset` | Drop everything, migrate and re-seed |
| `npm run db:generate` | Create a new SQL migration after editing `src/db/schema.ts` |
| `npm run db:studio` | Drizzle Studio (DB browser) |
| `docker compose --profile tools up -d` | pgAdmin at http://localhost:5050 (admin@settleup.dev / admin) |
| `flutter analyze && flutter test` | App static checks and tests |

API reference: **http://localhost:4747/docs** (Swagger).

## 4. Features

- **Auth:** email + password, or phone + OTP (mocked: the code goes to the console). Uses JWT access tokens with rotating refresh tokens.
- **Friends and groups:** group types are trip, home, couple and other.
  - You can add people by email or phone.
  - Unknown people become guests. A guest who later signs up with the same email or phone keeps their history.
  - People in the same group automatically become friends.
- **Expenses:**
  - Split equally, by exact amounts, by percentage or by shares.
  - More than one person can pay for one expense.
  - Each expense has a category with an icon, a date, notes, an optional receipt photo, and can repeat weekly, monthly or yearly.
- **Money is stored as integers** in paise or cents, so no floating-point errors. Splits always add up exactly to the total; any leftover paise go to particular people in a fixed, predictable order.
- **Balances:** shown per group, per friend (across all groups) and overall.
  - **Debt simplification** is a per-group toggle. It uses a greedy method that needs at most n−1 payments and leaves everyone's net balance unchanged.
- **Settle up:** suggested payments, or record any payment with a method (cash, UPI, bank, card or other).
- **Activity feed:** every change, plus comments on expenses.
- **Insights:** your share of spending by month and by category, with the option to filter by group.
- **Multiple currencies:** balances are kept in each expense's own currency. Totals are converted using an exchange-rate table you can edit.
- **CSV export** for each group.
- **Responsive UI:** a bottom navigation bar on phones and a side rail on tablet and web. Light, dark or system theme, using Material 3 with one teal seed colour and rounded Material icons throughout.

## 5. Troubleshooting

| Symptom | Fix |
|---|---|
| App says "Can't reach the server" | Is `npm run dev` running? On a phone, pass `API_BASE_URL` with your LAN IP. |
| `ECONNREFUSED 5433` | Run `colima start`, then `docker compose up -d postgres`. |
| Android: cleartext HTTP not permitted | Re-run `bash app/tool/setup_platforms.sh`. |
| Port 5433 already in use | Run `PG_PORT=5434 bash scripts/setup-mac.sh` – the script updates `backend/.env` to match. |
