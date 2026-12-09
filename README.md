<p align="center"><img src="apps/mobile/assets/icon/src/icon-rounded.svg" width="96" alt="Sapling"></p>

# 🌱 Sapling

[![Live demo](https://img.shields.io/badge/▶_live_demo-open-0f766e)](https://williamdomm.github.io/sapling-finance/) [![Download APK](https://img.shields.io/github/v/release/williamdomm/sapling-finance?label=Android%20APK&color=064e3b)](https://github.com/williamdomm/sapling-finance/releases/latest/download/personal-finance.apk) ![Offline first](https://img.shields.io/badge/offline-first-0f766e) ![Flutter](https://img.shields.io/badge/app-Flutter-02569B) ![Firebase](https://img.shields.io/badge/backend-Firebase-FFCA28) [![License](https://img.shields.io/badge/license-Apache--2.0-blue)](LICENSE)

**Sapling** is a mobile personal-finance app that **works 100% offline, no account needed**. Your savings goals grow like plants, from seed to bloom. Sign in with Google when you want a cloud backup and sync across your devices.

The Android app (v2) is written in **Flutter** (iOS later) with a **Firebase** backend. The original web app (v1) lives on as the live demo.

### ▶ Try it

- **[Live demo](https://williamdomm.github.io/sapling-finance/)** – the app running in a phone frame with sample data; pick any screen or sheet from the list, switch light / dark and Vietnamese / English. On a phone it opens full screen. Nothing leaves your browser.
- **[Android APK](https://github.com/williamdomm/sapling-finance/releases/latest/download/personal-finance.apk)** – latest release.

<p align="center">
  <img src="meta/design/screens/overview.webp" width="200" alt="Home">
  <img src="meta/design/screens/quick-add.webp" width="200" alt="Quick add">
  <img src="meta/design/screens/calendar.webp" width="200" alt="Calendar">
</p>
<p align="center">
  <img src="meta/design/screens/reports.webp" width="200" alt="Reports">
  <img src="meta/design/screens/budgets.webp" width="200" alt="Budgets">
  <img src="meta/design/screens/transactions.webp" width="200" alt="Activity">
</p>
<p align="center">
  <img src="meta/design/screens/add-transaction.webp" width="200" alt="Manual entry">
  <img src="meta/design/screens/settings.webp" width="200" alt="Settings">
  <img src="meta/design/screens/dark.webp" width="200" alt="Dark theme">
</p>
<p align="center">
  <img src="meta/design/screens/groups.webp" width="200" alt="Groups">
  <img src="meta/design/screens/group.webp" width="200" alt="Group detail">
  <img src="meta/design/screens/split-expense.webp" width="200" alt="Split an expense">
</p>
<p align="center">
  <img src="meta/design/screens/goals.webp" width="200" alt="Savings goals">
  <img src="meta/design/screens/debts.webp" width="200" alt="Debts">
  <img src="meta/design/screens/recurring.webp" width="200" alt="Recurring transactions">
</p>

## Features

- **Expenses, income and transfers** across categories and multiple wallets (cash, bank, e-wallets…)
- **Monthly calendar** with daily income/expense totals; tap a day to see its transactions
- **Reports**: spending by category (doughnut chart) and a 6-month income vs. expenses chart
- **Budgets**: monthly limits per category, with warnings at 80% and when you go over
- **Fully offline, no account needed**: data is stored on the device (SQLite)
- **Optional Google sign-in**: back up to the cloud and sync across devices automatically; the data already on the phone joins your account. When signing out you choose to keep the data on the phone or remove it
- **Recurring transactions**: rent, internet, salary… repeat weekly / monthly / yearly; when due they wait in the inbox for one-tap confirmation, or are added automatically
- **Debts**: who owes you and whom you owe, with due dates and partial repayments
- **Savings goals that grow**: each goal is a potted plant (one of ten species) that sprouts, grows and blooms as you get closer to the target; add money in one tap and see how much to save per month
- **Groups & split bills** (signed-in users): create a group, invite friends with a code, add shared expenses split equally / by shares / exact amounts, see who owes whom with a suggested settle-up plan, record payments – live for every member
- **Bank inbox**: balance-change messages from your bank become draft transactions you confirm with one tap
  - **Android app** reads bank / e-wallet notifications automatically (even when closed)
  - Or paste a bank SMS into the inbox
  - Category is guessed from the description and learns from your past choices
- **Quick add in plain language**: type or say “hôm qua phở 45k tiền mặt, cafe 30k” → two transactions
  - Offline rule-based parser for everyday notes (amounts like 45k / 1tr2 / 2 triệu, dates, wallets, categories)
  - Longer sentences: **Gemini Nano** on-device (Android app, supported phones) or **Gemini** online (signed-in users)
- **Add sheet with Quick / Manual modes** (remembers your choice; text you typed carries over to the form)
  - Quick: plain-language input, one-tap repeat of your frequent transactions (with Undo), category shortcuts
  - Voice input with the phone's speech recognizer
- **One add button**: the square + in the bottom bar; tap to add, hold to speak. Undo after every save, edit or delete; swipe a transaction left to delete
- **Native-feeling gestures**: edge-swipe back closes the open sheet, then returns Home, then leaves the app; drag sheets down to close them
- **App lock** (optional): fingerprint, face or the phone's PIN when opening the app
- **English / Vietnamese** interface (default follows the phone's language)
- **Light / dark theme**: sun / moon switch, plus “switch automatically by time” (dark 6 pm–6 am, on by default)
- **Default wallet** setting (Bank by default)
- **Manual backup**: export and import a JSON file

## Architecture

The Android app (Flutter) and the backend (Firebase) are separate. The app works fully offline and **without an account**; signing in with Google adds cloud sync and the features that need a server.

```mermaid
flowchart LR
  user(["👤 User"])
  bank["🏦 Bank / e-wallet apps"]

  subgraph phone["📱 Android app – Flutter (apps/mobile)"]
    ui["UI · MVVM<br/>Home · Activity · Insights · Settings · Groups"]
    repo["Repositories<br/>ledger · sync · groups · inbox"]
    db[("SQLite (drift)<br/>source of truth, offline")]
    parser["vn_finance_parser<br/>bank messages · quick add"]
    nano["Gemini Nano<br/>on-device AI"]
    listener["bank_notifications<br/>NotificationListenerService"]
  end

  subgraph fb["☁️ Firebase – backend/firebase"]
    auth["Authentication<br/>Google sign-in"]
    fs[("Firestore · asia-southeast1<br/>users/{uid}/… · groups/{gid}/…")]
    rules{{"Security rules<br/>owner / members only"}}
    subgraph fn["Cloud Functions · Python · us-central1"]
      quick["parse_quick_add"]
      groups["groups<br/>create · join · add expense · settle up · leave"]
      stop["stop_billing<br/>cost kill switch"]
    end
  end
  gemini["Gemini API<br/>free AI Studio key"]
  budget["Cloud Billing budget<br/>→ Pub/Sub billing-alerts"]

  user --> ui
  bank -- notifications --> listener --> repo
  ui <--> repo
  repo <--> db
  repo --> parser
  repo -. "unclear sentence" .-> nano
  repo -. "sign in" .-> auth
  repo <-. "sync personal data" .-> rules
  rules --- fs
  repo -. "read groups live" .-> rules
  repo -. "group actions" .-> groups --> fs
  repo -. "if Gemini Nano gives nothing" .-> quick --> gemini
  budget -.-> stop
```

| Part | What it does |
|---|---|
| **App** (`apps/mobile`, `packages/`) | Everything is written to SQLite first, so the app never waits for the network. Parsers and Gemini Nano run on the phone. Bank notifications are captured by a native Android service. |
| **Personal sync** | After Google sign-in, changed records are pushed to `users/{uid}/…` and changes from other devices are pulled (last write wins, soft deletes). The rules let each user touch only their own data. |
| **Groups & split bills** | Members read their groups live from Firestore; every change goes through the `groups` function, which checks membership and computes the split, so it always adds up. |
| **Online AI** | Quick add tries the offline parser, then Gemini Nano; only if both fail does it call `parse_quick_add` (signed-in users, 50 calls a day; the prompt is built on the server). |
| **Cost guard** | Spend caps on paid services, a project budget and `stop_billing`, which unlinks billing if the budget is reached. Functions run in us-central1 to stay inside the free tier. |
| **Deploys** | GitHub Actions on `main`: Android APK release, Firebase rules + functions (keyless, Workload Identity Federation), and the web demo on GitHub Pages. |

### Inside the app

The app follows the official Flutter architecture guide (MVVM, one-way data flow):

```
UI (widgets) ──▶ ViewModels (ChangeNotifier) ──▶ Repositories ──▶ Services
lib/ui/<feature>/      lib/ui/<feature>/view_models   lib/data/repositories   lib/data/services
```

| Layer | Contents |
|---|---|
| `ui/` | Features: `home`, `activity`, `insights`, `settings`, `groups`, `inbox`, `add_transaction`; shared theme (design tokens), strings (`l10n/app_{en,vi}.arb`) and widgets in `ui/core`. |
| `domain/` | Models and pure logic: `parse_quick_add` (offline → Gemini Nano → online), `group_balances` (net balances and a minimal settle-up plan, same rules as the backend). |
| `data/repositories` | `LedgerRepository` (transactions, wallets, categories, budgets; dirty flags, merge), `SyncRepository` (Firestore push/pull, guest mode, sign-in / sign-out), `AuthRepository`, `GroupsRepository`, `InboxRepository`, `SettingsRepository`. |
| `data/services` | drift database, Firestore, Cloud Functions (`ai`, `groups`), notification inbox, speech. |
| `config/`, `routing/` | Provider wiring; go_router with four tabs (Home, Activity, Insights, Settings) plus `/groups`. |

Platform code lives only in the plugin packages: `bank_notifications` (Kotlin `NotificationListenerService`, queue survives the app being closed) and `on_device_ai` (ML Kit GenAI Prompt API). `vn_finance_parser` is pure Dart with its own tests.

### Data in Firestore

| Path | Who can read | Who can write |
|---|---|---|
| `users/{uid}/{transactions,wallets,categories,budgets,recurring,debts,goals}/{id}` | the owner | the owner (field whitelist per table, `syncedAt` = server time, no hard deletes) |
| `groups/{gid}` + `expenses/`, `settlements/` | group members | only the `groups` function |
| `invites/{code}`, `ai_usage/{uid}` | nobody (server only) | only the functions |

### How sync works

- Every record has an `id`, an `updatedAt` timestamp and a `deleted` flag. Deletes are "soft" (`deleted = 1`), so other devices learn about them too.
- Sync is fully automatic, there is no sync button: local changes are flagged as pending and pushed when online (on start, a few seconds after a change, on resume, when the connection comes back, and every 5 minutes while the app is open); a failed sync retries on its own with backoff. Each pushed record gets a server timestamp (`syncedAt`); the app pulls everything changed since its last cursor.
- Conflicts are resolved with **last write wins**, based on `updatedAt`.
- The first sign-in on a device uploads the guest data to the account. Signing out either keeps the data on the phone (guest mode) or removes it from the phone.
- Coming from v1? Export a backup in the v1 app (**Settings → Manual backup → Export**) and import the file in v2 (**Settings → Backup → Import**).

### AI quick add

Quick add first tries the offline parser. If the sentence is long or unclear, it asks AI, in this order:

1. **Gemini Nano** on the phone (ML Kit GenAI Prompt API, `packages/on_device_ai`). It works offline, but only on [supported devices](https://developers.google.com/ml-kit/genai#prompt-device). The model may need a one-time download (Settings → AI quick add).
2. Only if that gives nothing: the backend function `parse_quick_add` (Python, Gemini Flash-Lite through the Gemini API), for signed-in users, 50 times a day. The app only sends the sentence plus your category and wallet names. If it fails, the offline result is kept.

## Design

[`meta/design/`](meta/design/) holds the design spec ([product-design.html](meta/design/product-design.html)), the [design tokens](meta/design/design-tokens.md) and the screenshots. The [live demo](https://williamdomm.github.io/sapling-finance/) is built from [showcase.html](meta/design/showcase.html).

## Project structure

```
apps/mobile/             Flutter app (Android): lib/{ui,domain,data,config,routing}, test/
packages/
  vn_finance_parser/     Pure Dart: Vietnamese bank messages + quick-add notes (offline), with tests
  bank_notifications/    Flutter plugin (Kotlin): reads bank / e-wallet notifications
  on_device_ai/          Flutter plugin (Kotlin): Gemini Nano via ML Kit GenAI
backend/firebase/        Firebase backend
  firestore.rules        Security rules (+ test/ on the emulator)
  functions/             Cloud Functions in Python: main.py, finance_backend/, tests/
web/                     v1 web app, kept only as the live demo (plain HTML/CSS/JS, data stays in the browser)
android/                 v1 Capacitor wrapper (legacy, removed once v2 is verified)
tests/                   v1 web parser tests (npm test)
scripts/                 build-site.sh (Pages site), screenshots.mjs (README screenshots), bump-version.sh
meta/design/             Design spec, design tokens, screenshots
docs/SETUP.md            Installation guide for end users
.github/workflows/       ci.yml, android.yml, firebase.yml, pages.yml
```

## Android app

- Every merge into `main` that touches the app builds the APK with GitHub Actions (`.github/workflows/android.yml`) and publishes it as a release.
- **Download:** https://github.com/williamdomm/sapling-finance/releases/latest/download/personal-finance.apk – see [docs/SETUP.md](docs/SETUP.md) (incl. the Play Protect workaround).
- After installing: **Settings → Bank notifications → Enable access**, and turn on *Sapling*. Notifications that look like account movements show up in the **Bank inbox**.
- iPhone doesn't allow any app to read other apps' notifications; iOS support comes later.

The APK is signed with a key committed to the repo (`apps/mobile/android/app/sideload.keystore`) so updates install over the previous version. Use a private key stored in GitHub Secrets before publishing to Google Play.

## Backend (Firebase)

`backend/firebase/` ([README](backend/firebase/README.md)):

- **Firestore security rules**: see [Data in Firestore](#data-in-firestore). Tested on the Firestore emulator.
- **Cloud Functions in Python** (`functions/`): `parse_quick_add` (AI quick add), `groups` (one callable for every group action: create / join / add or delete expense / settle up / leave; validates and computes every split), `stop_billing` (cost kill switch on the `billing-alerts` Pub/Sub topic).

```bash
cd backend/firebase && npm ci && npm test   # rule tests on the emulator (needs Java 21); npm run test:all adds the functions' integration tests
cd functions && uv venv -p 3.12 venv && VIRTUAL_ENV=$PWD/venv uv pip install -r requirements-dev.txt
venv/bin/ruff check . && venv/bin/pytest -q # Python functions
```

A merge into `main` that changes `backend/firebase/**` runs the tests and deploys the rules and functions (`.github/workflows/firebase.yml`). The deploy is keyless: GitHub's OIDC token is exchanged through Workload Identity Federation for a short-lived token of a dedicated deployer service account.

## Development

```bash
flutter pub get                                              # whole workspace, from the repo root
(cd apps/mobile && dart run build_runner build && flutter gen-l10n)
flutter analyze apps/mobile packages
(cd packages/vn_finance_parser && dart test) && (cd apps/mobile && flutter test)
(cd apps/mobile && flutter build apk --release)              # needs Android SDK + JDK 21 (CI does this for you)
```

The Firebase client config (`apps/mobile/lib/config/firebase_options.dart`, `apps/mobile/android/app/google-services.json`) is not committed; generate it with `flutterfire configure` or get it from the project owner. CI writes it from repository secrets.

## Branches and releases

- **`develop`**: day-to-day work. Pushes only run the tests (`.github/workflows/ci.yml`: Flutter, rule tests, Python functions, web parser); nothing is deployed or released.
- **`main`**: releases. Merge `develop` into `main` when a change is ready:

  ```bash
  git checkout main && git merge --no-ff develop && git push && git checkout develop
  ```

  That push builds a new Android release, deploys the Firebase rules and functions, and deploys the demo to GitHub Pages. Each workflow only runs when its files change (docs-only merges don't produce a new APK), and each can also be started by hand from the Actions tab.

## Web demo (v1)

The original web app in `web/` (dependency-free PWA, IndexedDB, cache-first service worker) now only serves the [live demo](https://williamdomm.github.io/sapling-finance/). It shows the same screens as the app (black balance card, shortcut tiles, recurring transactions, debts, savings goals with growing plants, groups with sample friends) but is local-only: no account, no sync, no online AI. `.github/workflows/pages.yml` runs `scripts/build-site.sh` on merges to `main` and stamps the service worker's `VERSION` with the commit hash. Demo mode (`web/demo.js`) turns on under `/demo/` or with `?demo`, uses its own IndexedDB database and seeds about three months of sample data.

```bash
npm test                                   # web parser tests
(cd web && python3 -m http.server 8765) &  # run it at http://localhost:8765
node scripts/screenshots.mjs http://localhost:8765/ meta/design/screens   # README screenshots
scripts/build-site.sh                      # → _site/ (serve _site/ to try /demo/)
```

## License

Sapling is released under the [Apache License 2.0](LICENSE). You may use, modify and redistribute it, including commercially, as long as you keep the license and the [NOTICE](NOTICE) file and mark the files you changed. Third-party files in `web/vendor/` keep their own licenses.
