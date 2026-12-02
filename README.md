# 💰 Personal Finance

![PWA](https://img.shields.io/badge/PWA-offline--first-0f766e) ![No build step](https://img.shields.io/badge/build-none-success) ![Google Sheets sync](https://img.shields.io/badge/sync-Google%20Sheets-34a853)

A mobile personal-finance app that **works 100% offline** and **syncs to your own Google Sheet** whenever you're online.

Today (v1) it ships as an Android app built from a web app. A Flutter rewrite for **Android and iOS** (v2) is planned.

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
- **Fully offline**: data is stored in IndexedDB on the device
- **Google Sheets sync**: changes are pushed automatically when online; on a new device, just enter your URL and key
- **Bank inbox**: balance-change messages from your bank become draft transactions you confirm with one tap
  - **Android app** reads bank / e-wallet notifications automatically (even when closed)
  - On any device: share or paste a bank SMS into the app
  - Category is guessed from the description and learns from your past choices
- **Quick add in plain language**: type or say “hôm qua phở 45k tiền mặt, cafe 30k” → two transactions
  - Offline rule-based parser for everyday notes (amounts like 45k / 1tr2 / 2 triệu, dates, wallets, categories)
  - Longer sentences: **Gemini Nano** on-device (Android app, supported phones) or **Gemini** online via your Apps Script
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

```mermaid
flowchart LR
  user(["👤 User"])
  bank["🏦 Bank / e-wallet apps"]
  subgraph phone["📱 Phone – works 100% offline"]
    app["Personal Finance app<br/>v1: web app in Capacitor · v2: Flutter"]
    parser["Offline parser<br/>bank messages · quick add"]
    db[("Local database<br/>IndexedDB → SQLite")]
    nano["On-device AI<br/>Gemini Nano / Apple FM"]
  end
  subgraph google["☁️ User's own Google account"]
    gas["Apps Script<br/>sync + AI API"]
    sheet[("Google Sheet")]
  end
  gemini["Gemini API"]

  user -- "add · review · analyse" --> app
  bank -- "notifications (Android)" --> app
  app --> parser
  app <--> db
  app -. "hard sentences" .-> nano
  app <-- "sync (HTTPS)" --> gas
  gas <--> sheet
  gas -. "hard sentences" .-> gemini
```

All data is written on the phone first; when online, changes are pushed to and pulled from a Google Sheet in the user's own account through their own Apps Script deployment. There is no backend run by us.

## Design

[`meta/design/`](meta/design/) holds the design spec ([product-design.html](meta/design/product-design.html)), the [design tokens](meta/design/design-tokens.md) and the screenshots. The [live demo](https://williamdomm.github.io/personal-finance-pwa/) is built from [showcase.html](meta/design/showcase.html).

## Project structure

```
web/                     The v1 app (plain HTML/CSS/JS, no build step); also served as the live demo
  index.html, style.css, app.js
  sw.js                  Service worker: stores the app on the device for offline use
  manifest.webmanifest   Install metadata
  vendor/chart.umd.js    Chart.js 4.4.1 (MIT), bundled for offline use
  icons/
web/i18n.js              English / Vietnamese texts
web/bank-parser.js       Parses Vietnamese bank / e-wallet messages (offline)
web/quick-parser.js      Parses quick-add notes like "phở 45k tiền mặt" (offline)
android/                 Capacitor Android project + native notification listener
apps-script/Code.gs      Sync server (Google Apps Script bound to a Google Sheet)
tests/                   Parser tests (npm test)
scripts/bump-version.sh  Bumps the app version for manual deploys
scripts/screenshots.mjs  Regenerates the README screenshots (headless Chrome, demo data)
scripts/build-site.sh    Builds the GitHub Pages site: design spec + live demo
meta/design/             Design spec, design tokens, screenshots
.github/workflows/       CI: tests, GitHub Pages deploy, Android APK release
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

## Android app (bank notifications)

A PWA can't read other apps' notifications, so the same web app is also packaged as a native Android app with [Capacitor](https://capacitorjs.com/). A small native `NotificationListenerService` (`android/app/src/main/java/.../BankNotificationListener.java`) queues notifications that look like account movements; the web app reads the queue and shows each one in the **Bank inbox**.

- Every merge into `main` that touches the app builds the APK with GitHub Actions (`.github/workflows/android.yml`) and publishes it as a release.
- **Download:** https://github.com/williamdomm/personal-finance-pwa/releases/latest/download/personal-finance.apk
- After installing: **Settings → Bank notifications → Enable access**, and turn on *Finance*.
- iPhone doesn't allow any app to read other apps' notifications; use share/paste there.

The APK is signed with a key committed to the repo (`android/app/sideload.keystore`) so updates install over the previous version. Use a private key stored in GitHub Secrets before publishing to Google Play.

## AI quick add

Quick add first tries the offline parser. If the sentence is long or unclear, it asks AI, in this order:

1. **Gemini Nano** on the phone (Android app only, via the ML Kit GenAI Prompt API in `LocalAIPlugin.java`). It works offline, but only on [supported devices](https://developers.google.com/ml-kit/genai#prompt-device). The model may need a one-time download (Settings → AI quick add).
2. **Gemini API** through your Apps Script (`ai` action in `Code.gs`), when online. Your API key stays in Apps Script; the app only sends the sentence plus your category and wallet names.

To enable online AI, get a free key at https://aistudio.google.com/apikey and add it in Apps Script → Project Settings → Script properties as `GEMINI_API_KEY`. Optionally set `GEMINI_MODEL` (default `gemini-flash-lite-latest`).

## Updating the app

The service worker is *cache-first*: every launch is served from the device and nothing is re-downloaded, so bandwidth use stays very low. A new version is only downloaded when the `VERSION` constant in `web/sw.js` changes.

- **GitHub Actions** or **Netlify + Git** deploys stamp `VERSION` with the commit hash automatically, so you don't need to do anything.
- **Manual** deploys: run `./scripts/bump-version.sh` before uploading.

After a new version is deployed, users who open the app while online see *"A new version is available"*. The next launch uses the new version.

## Setting up Google Sheets sync

See [docs/SETUP.md](docs/SETUP.md) for the full guide. In short:
1. Create a Google Sheet, open **Extensions → Apps Script**, and paste in `apps-script/Code.gs`.
2. Run the `setup` function and copy your **sync key** from the Execution log.
3. **Deploy → New deployment → Web app**, with *Execute as: Me* and *Who has access: Anyone*.
4. In the app, open **Settings → Google Sheets sync** and paste the `/exec` URL and your sync key.

Each user needs **their own Google Sheet and sync key**. Never share your sync key.

## How sync works

- Every record has an `id`, an `updatedAt` timestamp and a `deleted` flag. Deletes are "soft" (`deleted = 1`), so other devices learn about them too.
- Local changes are flagged as pending and pushed when online. The server returns everything changed on other devices since the previous sync, tracked with a `syncedAt` cursor.
- Conflicts are resolved with **last write wins**, based on `updatedAt`.

## Development

```bash
npm install
npm test                      # bank message parser tests
cd web && python3 -m http.server 8080   # run the web app at http://localhost:8080
npm run android:build         # needs Android SDK + JDK 21 locally (CI does this for you)
```

## Branches and releases

- **`develop`**: day-to-day work. Pushes only run the unit tests (`.github/workflows/ci.yml`); nothing is deployed or released.
- **`main`**: releases. Merge `develop` into `main` when a change is ready:

  ```bash
  git checkout main && git merge --no-ff develop && git push && git checkout develop
  ```

  That push deploys the web app to GitHub Pages and builds a new Android release. Both workflows only run when app files change (docs-only merges don't produce a new APK), and both can also be started by hand from the Actions tab.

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
