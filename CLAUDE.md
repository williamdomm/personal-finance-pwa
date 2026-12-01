# CLAUDE.md – project context for Claude Code

## Working agreement
- **Talk to the owner in Vietnamese.** Everything that goes into the repo (code, comments, docs, commit messages, PRs) is **English**.
- The repo is public: https://github.com/williamdomm/personal-finance-pwa (owner: williamdomm). Commit as `williamdomm <williamdomm@users.noreply.github.com>`.
- **Branches:** work on `develop` (small focused commits with conventional prefixes `feat:`, `fix:`, `docs:`…; run `npm test` before every commit; push `develop` freely). `main` is the release branch: merge `develop` into `main` (`git merge --no-ff develop`) **only when the owner asks for a release / new build**.
- A push to `main` deploys the web app to GitHub Pages and builds + releases the Android APK (see CI below); pushes to `develop` only run the tests. The owner tests on a **Samsung Galaxy S24** (Android, gesture navigation), installs the APK with `adb install -r personal-finance.apk` because **Play Protect blocks downloaded APKs that request notification access in Vietnam**.
- Never put secrets in the repo (Apps Script URL/key, Gemini API key, tokens).

## Product docs (`meta/`) – read before changing behaviour
- Only `meta/design/` is committed. `meta/product`, `requirements`, `releases`, `architecture` and `sad` are **local-only (git-ignored)** – read them if present, never `git add -f` them, and don't link them from public files (README).
- `meta/sad/SAD.md`: Software Architecture Document (C4, UML, ERD, data flow / data architecture, Mermaid). Keep it in sync when the architecture changes; the README has one overview diagram.
- `meta/product/overview.md`, `meta/requirements/functional.md` (FR-xxx), `non-functional.md` (NFR-xxx): source of truth for scope. Update the matching FR/NFR in the same commit when behaviour changes; never renumber ids.
- `meta/design/product-design.html` (+ `design-tokens.md`, `screens/`): design spec; also published as a Claude artifact and served at the Pages root.
- `meta/architecture/repository-structure.md` + `adr/`: **v2 (Flutter) must follow this layout – no ad-hoc folders**. ADR-0003: prefer widely used, long-term-maintained libraries (verified publishers, recent releases, Android + iOS) over hand-written code; exceptions must be justified there.
- `meta/releases/vN/`: scope and release notes per version.
- Agent skills for v2 (installed globally from `flutter/agent-plugins`, official Flutter/Dart team): use `flutter-apply-architecture-best-practices`, `flutter-setup-declarative-routing`, `flutter-setup-localization`, `flutter-add-widget-test`, `flutter-add-integration-test`, `dart-add-unit-test`, `dart-run-static-analysis`… when doing that kind of work.

## Roadmap
- **v1 (current):** web app + Capacitor Android wrapper, described below.
- **v2 (planned):** Flutter rewrite for Android + iOS (ADR-0001), same Apps Script API. The v1 web app stays only as the **live demo** on GitHub Pages (`/demo/`).

## What the app is
A personal finance app (income/expense by category, wallets, budgets, reports, calendar) that is **100% offline-first** and syncs to **Google Sheets** through a Google Apps Script web app when online.

- `web/` – the app itself: a dependency-free PWA (plain HTML/CSS/JS, no bundler).
  - `index.html` – shell; inline script applies the saved theme (`localStorage['pf-theme']`) before first paint; `#boot` launch overlay hidden after the first render.
  - `app.js` – all app logic (state, rendering, forms, sync, quick add, bubble, native bridge).
  - `i18n.js` – `window.I18N = {en, vi}` strings + `SEED_NAMES`. UI is bilingual; `L(key, vars)` looks up strings.
  - `bank-parser.js` – offline rule-based parser for Vietnamese bank / e-wallet notifications.
  - `quick-parser.js` – offline natural-language parser for quick add ("phở 45k tiền mặt hôm qua").
  - `demo.js` – demo mode (under `/demo/` or `?demo`): separate IndexedDB database `personal-finance-demo`, seeds ~3 months of sample data; also used by `scripts/screenshots.mjs`.
  - `sw.js` – cache-first service worker; `VERSION` is stamped with the commit hash by CI. **Add every new web file to `ASSETS`.**
  - `vendor/` – Chart.js, `capacitor.js` (copied from `node_modules/@capacitor/core/dist/capacitor.js` – needed because the page has no bundler; without it `Capacitor.registerPlugin` is undefined in the Android app), fonts (Plus Jakarta Sans incl. Vietnamese subset).
- `apps-script/Code.gs` – sync API on Google Sheets (`doPost` actions: `ping`, `sync`, `ai`, `aiStatus`). Last-write-wins by `updatedAt`, soft deletes (`deleted=1`), `SYNC_KEY` and `GEMINI_API_KEY` in Script Properties. Requests are POSTed as `text/plain` to avoid CORS preflight.
- `android/` – Capacitor 8 wrapper (appId `io.github.williamdomm.personalfinance`, minSdk 26). Custom plugins in `android/app/src/main/java/io/github/williamdomm/personalfinance/`:
  - `BankNotificationListener` + `BankNotificationsPlugin` – NotificationListenerService that queues bank notifications in SharedPreferences; JS: `isEnabled`, `openSettings`, `getPending`, `remove`, event `notification`.
  - `LocalAIPlugin` – Gemini Nano via ML Kit GenAI Prompt API (`status`, `download`, `generate`).
  - `SpeechPlugin` – voice input via the system recognizer (`RecognizerIntent`), because Android WebView has no Web Speech API.
  - Also uses `@capacitor/app` (back button → `handleBack()`, `minimizeApp`) and `@capacitor/splash-screen` (held until first render, then `hide()`).
  - Signing: `android/app/sideload.keystore` (committed on purpose; sideload builds only).
- `tests/` – `node:test` unit tests for both parsers (`npm test`).
- `docs/SETUP.md` – end-user setup (Apps Script, hosting, install, notification access, AI, Play Protect workaround).

## Key design decisions
- Data lives in IndexedDB (`S` state object persisted by `persist()`); every change goes through `upsert()` (marks `_dirty`) → `commit()` (save, re-render, schedule sync).
- Seed categories/wallets have fixed ids (`c_food`, `w_cash`, `w_bank`…) and English stored names; `seedName()` shows the localized name.
- Default wallet is **Bank** (`w_bank`) everywhere a wallet is chosen.
- Quick add: local parser first; if confidence isn't high and AI is on → Gemini Nano on device, then Gemini online via Apps Script; preview before saving; Undo on toasts.
- Add sheet has **Quick / Manual** modes (remembered in `S.prefs.quickMode`); typed text carries over to the form.
- Floating draggable "+" bubble: dimmed (opacity .4) unless pressed/dragged, snaps to the nearest side edge (kept 14px from the edge to avoid the Android back-swipe zone), position saved in `S.prefs.bubblePos`; tap = add sheet, hold = voice.
- Theme: `S.prefs.theme` = `auto` (dark 18:00–06:00) | `light` | `dark`; sun/moon switch + "switch automatically by time".
- Back gesture: native → `@capacitor/app` backButton; web → history API (one extra state above the start page). Order: close sheet → go Home → minimize/leave.
- Bottom sheets close by drag-down (`initSheetDrag`), backdrop tap or back.
- UX bar: the owner expects polished, modern fintech-style UX that behaves like native apps on popular Android phones (Samsung). Test gestures, not just clicks.

## CI (`.github/workflows/`)
- `ci.yml` – `npm test` on pushes to `develop` and on pull requests. No deploy, no release.
- `pages.yml` – on push to `main` touching `web/**`, `meta/design/**` or the build script: `scripts/build-site.sh` → Pages root = design spec, `/demo/` = web app in demo mode (https://williamdomm.github.io/personal-finance-pwa/), stamping `VERSION` in `sw.js`.
- `android.yml` – on push to `main` touching app files (`web/`, `android/`, package files, tests): Node 22 + Java 21 → `npm ci` → `npm test` → `npx cap sync android` → `./gradlew assembleDebug` → GitHub Release `android-v1.1.<run>` with asset `personal-finance.apk` (latest: `/releases/latest/download/personal-finance.apk`).

## Local commands
```bash
npm ci
npm test                       # parser unit tests
npx cap sync android           # after web/ or plugin changes
cd android && ./gradlew assembleDebug   # needs Android SDK + JDK 21
adb install -r android/app/build/outputs/apk/debug/app-debug.apk
```
For a quick UI check, serve `web/` (`npx serve web`) and open it in a mobile-sized browser window.
README screenshots: `(cd web && python3 -m http.server 8765) &` then `node scripts/screenshots.mjs http://localhost:8765/ meta/design/screens` (headless Chrome, demo data, previous month).

## Status / open items (as of 2026-12-01)
- Commit `16a65f4` (native bridge fix, back gesture, swipe-to-close sheets, Quick/Manual add, native voice, theme switch, launch screen) builds on CI (release `android-v1.1.2`) but is **not yet verified on a real device**.
- Still to verify on the S24: notification capture end-to-end with real Vietnamese bank apps, Gemini Nano availability (`LocalAI.status()`), voice recognizer, no white flash at launch, edge-swipe back.
- Optional: Gemini online needs `GEMINI_API_KEY` in Apps Script + a new deployment version.
- Ideas discussed but not built: publishing via Google Play internal testing (avoids Play Protect blocking); a "Lite" APK without notification access.
