# 💰 Personal Finance

![PWA](https://img.shields.io/badge/PWA-offline--first-0f766e) ![No build step](https://img.shields.io/badge/build-none-success) ![Google Sheets sync](https://img.shields.io/badge/sync-Google%20Sheets-34a853)

A mobile personal-finance app that **works 100% offline** and **syncs to your own Google Sheet** whenever you're online.

It's a Progressive Web App (PWA): install it straight from Chrome on Android or Safari on iPhone. You don't need an app store.

<p align="center">
  <img src="docs/screenshots/overview.webp" width="200" alt="Overview">
  <img src="docs/screenshots/calendar.webp" width="200" alt="Calendar">
  <img src="docs/screenshots/reports.webp" width="200" alt="Reports">
</p>
<p align="center">
  <img src="docs/screenshots/transactions.webp" width="200" alt="Transactions">
  <img src="docs/screenshots/budgets.webp" width="200" alt="Budgets">
  <img src="docs/screenshots/add-transaction.webp" width="200" alt="Add transaction">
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
- **Floating quick-add button**: drag it anywhere, it snaps to the nearest edge and remembers its place. Tap to open quick add, hold to speak
  - Quick add sheet: plain-language input, one-tap repeat of your frequent transactions (with Undo), category shortcuts
- **English / Vietnamese** interface (default follows the phone's language)
- **Light / dark theme**: Auto (dark 6 pm–6 am), System, Light or Dark
- **Default wallet** setting (Bank by default)
- **Manual backup**: export and import a JSON file

## Project structure

```
web/                     The PWA (plain HTML/CSS/JS, no build step)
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
.github/workflows/       Automatic deploy to GitHub Pages
netlify.toml             Config for deploying via Netlify
docs/SETUP.md            Step-by-step installation guide
```

## Deploy

The app is just the static files in `web/`. Pick one of these options:

### Option 1: GitHub Pages (automatic on every push)
1. Go to **Settings → Pages → Build and deployment → Source** and choose **GitHub Actions**.
2. Push to `main`. The workflow in `.github/workflows/pages.yml` deploys the app.
3. The app will be live at `https://<username>.github.io/<repo>/`.

### Option 2: Netlify connected to GitHub
On Netlify, choose **Add new project → Import from Git** and pick this repo. `netlify.toml` already holds the settings, so every push redeploys.

### Option 3: Manual drag & drop
Run `./scripts/bump-version.sh`, then drag the `web/` folder onto https://app.netlify.com/drop.

## Android app (bank notifications)

A PWA can't read other apps' notifications, so the same web app is also packaged as a native Android app with [Capacitor](https://capacitorjs.com/). A small native `NotificationListenerService` (`android/app/src/main/java/.../BankNotificationListener.java`) queues notifications that look like account movements; the web app reads the queue and shows each one in the **Bank inbox**.

- Every push to `main` builds the APK with GitHub Actions (`.github/workflows/android.yml`) and publishes it as a release.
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

## Run locally

```bash
cd web && python3 -m http.server 8080
# open http://localhost:8080
```
