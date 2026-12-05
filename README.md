# 💰 Personal Finance

![Offline first](https://img.shields.io/badge/offline-first-0f766e) ![Flutter](https://img.shields.io/badge/app-Flutter-02569B) ![Firebase](https://img.shields.io/badge/backend-Firebase-FFCA28)

A mobile personal-finance app that **works 100% offline, no account needed**. Sign in with Google when you want a cloud backup and sync across your devices.

The Android app (v2) is written in **Flutter** (iOS later) with a **Firebase** backend. The original web app (v1) lives on as the live demo.

### ▶ Try it

- **[Live demo](https://williamdomm.github.io/personal-finance-pwa/)** – the app running in a phone frame with sample data; pick any screen or sheet from the list, switch light / dark and Vietnamese / English. On a phone it opens full screen. Nothing leaves your browser.
- **[Android APK](https://github.com/williamdomm/personal-finance-pwa/releases/latest/download/personal-finance.apk)** – latest release.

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

## Features

- **Expenses, income and transfers** across categories and multiple wallets (cash, bank, e-wallets…)
- **Monthly calendar** with daily income/expense totals; tap a day to see its transactions
- **Reports**: spending by category (doughnut chart) and a 6-month income vs. expenses chart
- **Budgets**: monthly limits per category, with warnings at 80% and when you go over
- **Fully offline, no account needed**: data is stored on the device (SQLite)
- **Optional Google sign-in**: back up to the cloud and sync across devices automatically; the data already on the phone joins your account. When signing out you choose to keep the data on the phone or remove it
- **Groups & split bills** (signed-in users): create a group, invite friends with a code, add shared expenses split equally / by shares / exact amounts, see who owes whom with a suggested settle-up plan, record payments – live for every member
- **Bank inbox**: balance-change messages from your bank become draft transactions you confirm with one tap
  - **Android app** reads bank / e-wallet notifications automatically (even when closed)
  - On any device: share or paste a bank SMS into the app
  - Category is guessed from the description and learns from your past choices
- **Quick add in plain language**: type or say “hôm qua phở 45k tiền mặt, cafe 30k” → two transactions
  - Offline rule-based parser for everyday notes (amounts like 45k / 1tr2 / 2 triệu, dates, wallets, categories)
  - Longer sentences: **Gemini Nano** on-device (Android app, supported phones) or **Gemini** online (signed-in users)
- **Add sheet with Quick / Manual modes** (remembers your choice; text you typed carries over to the form)
  - Quick: plain-language input, one-tap repeat of your frequent transactions (with Undo), category shortcuts
  - Voice input: the phone's speech recognizer in the Android app, Web Speech in the browser
- **Floating quick-add button**: drag it anywhere, it snaps to the nearest edge and remembers its place; stays dimmed until touched. Tap to add, hold to speak
- **Native-feeling gestures**: edge-swipe back closes the open sheet, then returns Home, then leaves the app; drag sheets down to close them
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

## Design

[`meta/design/`](meta/design/) holds the design spec ([product-design.html](meta/design/product-design.html)), the [design tokens](meta/design/design-tokens.md) and the screenshots. The [live demo](https://williamdomm.github.io/personal-finance-pwa/) is built from [showcase.html](meta/design/showcase.html).

## Project structure

```
apps/mobile/             v2 Flutter app (MVVM: ui / domain / data)
packages/                Shared Dart packages: vn_finance_parser, bank_notifications, on_device_ai
backend/firebase/        Firebase backend: Firestore rules + tests, Cloud Functions in Python (functions/)
web/                     The v1 web app, kept only as the live demo (plain HTML/CSS/JS, data stays in the browser)
  index.html, style.css, app.js
  sw.js                  Service worker: stores the app on the device for offline use
  manifest.webmanifest   Install metadata
  vendor/chart.umd.js    Chart.js 4.4.1 (MIT), bundled for offline use
  icons/
web/i18n.js              English / Vietnamese texts
web/bank-parser.js       Parses Vietnamese bank / e-wallet messages (offline)
web/quick-parser.js      Parses quick-add notes like "phở 45k tiền mặt" (offline)
android/                 Capacitor Android project + native notification listener
tests/                   Parser tests (npm test)
scripts/bump-version.sh  Bumps the app version for manual deploys
scripts/screenshots.mjs  Regenerates the README screenshots (headless Chrome, demo data)
scripts/build-site.sh    Builds the GitHub Pages site: design spec + live demo
meta/design/             Design spec, design tokens, screenshots
.github/workflows/       CI: tests, GitHub Pages deploy, Android APK release, Firebase deploy
netlify.toml             Config for deploying via Netlify
docs/SETUP.md            Step-by-step installation guide (end users)
```

## Deploy

The app is just the static files in `web/`. Pick one of these options:

### Option 1: GitHub Pages (automatic on every release to `main`)
1. Go to **Settings → Pages → Build and deployment → Source** and choose **GitHub Actions**.
2. Merge `develop` into `main` (see [Branches and releases](#branches-and-releases)). `.github/workflows/pages.yml` runs `scripts/build-site.sh` and deploys it.
3. The live demo (phone frame + screen list) is at `https://<username>.github.io/<repo>/`; the bare web app is at `.../demo/`.

> This repository's own Pages site serves the app **only as a demo** (separate sample database). For real use, install the Android app, or host `web/` yourself with option 2 or 3.

### Option 2: Netlify connected to GitHub
On Netlify, choose **Add new project → Import from Git** and pick this repo. `netlify.toml` already holds the settings, so every push redeploys.

### Option 3: Manual drag & drop
Run `./scripts/bump-version.sh`, then drag the `web/` folder onto https://app.netlify.com/drop.

## Android app

- Every merge into `main` that touches the app builds the APK with GitHub Actions (`.github/workflows/android.yml`) and publishes it as a release.
- **Download:** https://github.com/williamdomm/personal-finance-pwa/releases/latest/download/personal-finance.apk
- After installing: **Settings → Bank notifications → Enable access**, and turn on *Finance*. A native `NotificationListenerService` (`packages/bank_notifications`) queues notifications that look like account movements; they show up in the **Bank inbox**.
- iPhone doesn't allow any app to read other apps' notifications; use share/paste there.

The APK is signed with a key committed to the repo (`apps/mobile/android/app/sideload.keystore`) so updates install over the previous version. Use a private key stored in GitHub Secrets before publishing to Google Play.

## AI quick add

Quick add first tries the offline parser. If the sentence is long or unclear, it asks AI, in this order:

1. **Gemini Nano** on the phone (via the ML Kit GenAI Prompt API, `packages/on_device_ai`). It works offline, but only on [supported devices](https://developers.google.com/ml-kit/genai#prompt-device). The model may need a one-time download (Settings → AI quick add).
2. Only if that gives nothing: the backend function `parse_quick_add` (Python, Gemini Flash-Lite through the Gemini API), for signed-in users, 50 times a day. The app only sends the sentence plus your category and wallet names.

## Updating the app

The service worker is *cache-first*: every launch is served from the device and nothing is re-downloaded, so bandwidth use stays very low. A new version is only downloaded when the `VERSION` constant in `web/sw.js` changes.

- **GitHub Actions** or **Netlify + Git** deploys stamp `VERSION` with the commit hash automatically, so you don't need to do anything.
- **Manual** deploys: run `./scripts/bump-version.sh` before uploading.

After a new version is deployed, users who open the app while online see *"A new version is available"*. The next launch uses the new version.

## Backend (Firebase)

`backend/firebase/` is the backend:

- **Firestore security rules**: each user can only read and write `users/{their uid}/…`, records must match their table's fields, nothing is hard-deleted. Tested on the Firestore emulator.
- **Cloud Functions in Python** (`functions/`): `parse_quick_add` for AI quick add; `groups`, one callable for every group action (create / join / add expense / settle up / leave) that validates and computes every split; `stop_billing`, a cost kill switch.

```bash
cd backend/firebase && npm ci && npm test   # rule tests on the emulator (needs Java 21); npm run test:all adds the functions' integration tests
cd functions && uv venv -p 3.12 venv && VIRTUAL_ENV=$PWD/venv uv pip install -r requirements-dev.txt
venv/bin/ruff check . && venv/bin/pytest -q # Python functions
```

A merge into `main` that changes `backend/firebase/**` runs the tests and deploys the rules and functions (`.github/workflows/firebase.yml`). The deploy is keyless: GitHub's OIDC token is exchanged through Workload Identity Federation for a short-lived token of a dedicated deployer service account.

## How sync works

- Every record has an `id`, an `updatedAt` timestamp and a `deleted` flag. Deletes are "soft" (`deleted = 1`), so other devices learn about them too.
- Local changes are flagged as pending and pushed when online. Each pushed record gets a server timestamp (`syncedAt`); the app pulls everything changed since its last cursor.
- Conflicts are resolved with **last write wins**, based on `updatedAt`.
- Coming from v1? Export a backup in the v1 app (**Settings → Manual backup → Export**) and import the file in v2 (**Settings → Backup → Import**).

## Development

```bash
flutter pub get                                              # whole workspace, from the repo root
(cd apps/mobile && dart run build_runner build && flutter gen-l10n)
flutter analyze apps/mobile packages
(cd packages/vn_finance_parser && dart test) && (cd apps/mobile && flutter test)
(cd apps/mobile && flutter build apk --release)              # needs Android SDK + JDK 21 (CI does this for you)
npm test                                                     # v1 web parser tests (demo)
```

The Firebase client config (`apps/mobile/lib/config/firebase_options.dart`, `apps/mobile/android/app/google-services.json`) is not committed; generate it with `flutterfire configure` or get it from the project owner. CI writes it from repository secrets.

## Branches and releases

- **`develop`**: day-to-day work. Pushes only run the unit tests (`.github/workflows/ci.yml`); nothing is deployed or released.
- **`main`**: releases. Merge `develop` into `main` when a change is ready:

  ```bash
  git checkout main && git merge --no-ff develop && git push && git checkout develop
  ```

  That push deploys the demo to GitHub Pages, builds a new Android release and deploys the Firebase rules and functions. Each workflow only runs when its files change (docs-only merges don't produce a new APK), and each can also be started by hand from the Actions tab.

## Screenshots and demo

```bash
(cd web && python3 -m http.server 8765) &
node scripts/screenshots.mjs http://localhost:8765/ meta/design/screens
scripts/build-site.sh                      # → _site/ (open _site/index.html; serve _site/ to try /demo/)
```

Demo mode is `web/demo.js`: it turns on under `/demo/` or with `?demo`, uses its own IndexedDB database and seeds about three months of sample data.

## Run locally

```bash
cd web && python3 -m http.server 8080
# open http://localhost:8080
```
