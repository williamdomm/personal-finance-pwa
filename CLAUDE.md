# CLAUDE.md – project context for Claude Code

## Working agreement
- **Talk to the owner in Vietnamese.** Everything that goes into the repo (code, comments, docs, commit messages, PRs) is **English**.
- The repo is public: https://github.com/williamdomm/sapling-finance (owner: williamdomm). Commit as `williamdomm <williamdomm@users.noreply.github.com>`.
- **Branches:** work on `develop` (small focused commits with conventional prefixes `feat:`, `fix:`, `docs:`…; run `npm test` before every commit; push `develop` freely). `main` is the release branch: merge `develop` into `main` (`git merge --no-ff develop`) **only when the owner asks for a release / new build**.
- A push to `main` deploys the web app to GitHub Pages and builds + releases the Android APK (see CI below); pushes to `develop` only run the tests. The owner tests on a **Samsung Galaxy S24** (Android, gesture navigation), installs the APK with `adb install -r personal-finance.apk` because **Play Protect blocks downloaded APKs that request notification access in Vietnam**.
- Never put secrets in the repo (Gemini API key, service-account keys, tokens, Firebase config files).

## Product docs (`meta/`) – read before changing behaviour
- Only `meta/design/` is committed. `meta/product`, `requirements`, `releases`, `architecture` and `sad` are **local-only (git-ignored)** – read them if present, never `git add -f` them, and don't link them from public files (README).
- `meta/sad/SAD.md`: Software Architecture Document (C4, UML, ERD, data flow / data architecture, Mermaid). Keep it in sync when the architecture changes; the README has one overview diagram.
- `meta/product/overview.md`, `meta/requirements/functional.md` (FR-xxx), `non-functional.md` (NFR-xxx): source of truth for scope. Update the matching FR/NFR in the same commit when behaviour changes; never renumber ids.
- `meta/design/product-design.html` (+ `design-tokens.md`, `screens/`): design spec; also published as a Claude artifact and served at the Pages root.
- `meta/architecture/repository-structure.md` + `adr/`: **v2 (Flutter) must follow this layout – no ad-hoc folders**. ADR-0003: prefer widely used, long-term-maintained libraries (verified publishers, recent releases, Android + iOS) over hand-written code; exceptions must be justified there.
- `meta/releases/vN/`: scope and release notes per version.
- Agent skills for v2 (installed globally from `flutter/agent-plugins`, official Flutter/Dart team): use `flutter-apply-architecture-best-practices`, `flutter-setup-declarative-routing`, `flutter-setup-localization`, `flutter-add-widget-test`, `flutter-add-integration-test`, `dart-add-unit-test`, `dart-run-static-analysis`… when doing that kind of work.

## Roadmap
- **v2 (in progress, Android first):** Flutter app in `apps/mobile` + packages in `packages/` (ADR-0001/0002). Same `applicationId` and signing key as v1, so it installs over v1. iOS later (needs Xcode).
- **v1 (legacy):** web app (`web/`) + Capacitor wrapper (`android/`), described below. `web/` stays only as the **live demo** on GitHub Pages (`/demo/`); `android/` (Capacitor) is removed once v2 is verified on the phone.

## v2 – Flutter app (`apps/mobile`, `packages/`)
- **Pub workspace** at the repo root (`pubspec.yaml`): `apps/mobile`, `packages/vn_finance_parser` (pure Dart parsers, ported from v1 with its tests), `packages/bank_notifications` (Kotlin NotificationListenerService plugin), `packages/on_device_ai` (Kotlin, ML Kit GenAI / Gemini Nano).
- **Architecture:** official Flutter guide, MVVM. `lib/ui/<feature>/{view_models,widgets}`, `lib/data/{repositories,services}`, `lib/domain/{models,use_cases}`, `lib/config/dependencies.dart` (provider wiring), `lib/routing/` (go_router, StatefulShellRoute with 4 tabs). Platform code only inside plugin packages or `apps/mobile/android`.
- **Data:** drift (SQLite) via `LedgerRepository` (local-first, dirty flags, LWW merge, `wipe()`), `SyncRepository` (Firestore only; guest mode when signed out; `signIn`, `signOut(keepData:)`), `AuthRepository`, `GroupsRepository`, `InboxRepository`, `SettingsRepository` (shared_preferences; on load it deletes the Apps Script URL/key older versions kept in flutter_secure_storage). Online AI: `CloudAiService` calls the Python callable `parse_quick_add` (cloud_functions, region `us-central1`), only for signed-in users and only after Gemini Nano gave nothing; errors keep the offline result (quota → toast).
- **Plans (FR-110–112):** recurring transactions, debts and savings goals in `domain/models/plans.dart`, stored locally in one drift table `PlanRows` (kind + JSON, schema v2) and synced as `users/{uid}/{recurring|debts|goals}` (rules + tests in `backend/firebase`). Due recurring occurrences are turned into inbox drafts or transactions by `InboxRepository.runRecurring()` with stable ids `r{id}_{yyyymmdd}`. UI in `lib/ui/plans/`, reached from the Home shortcut tiles. Debts and goals do not change wallet balances.
- **App lock (FR-098):** `local_auth` (flutter.dev) via `DeviceAuthService`; `AppLock` wraps the navigator in `MaterialApp.builder`. Requires `MainActivity : FlutterFragmentActivity`, `USE_BIOMETRIC` and AppCompat launch themes (androidx.appcompat).
- **Icons:** nav bar and Home tiles use `hugeicons` (stroke rounded, verified publisher); keep Material icons elsewhere unless replacing a whole set.
- **UI:** `material_ui` / `cupertino_ui` packages (Flutter 3.47+ deprecates `package:flutter/material.dart` – never import it). Theme from design tokens in `ui/core/theme/app_theme.dart` (`FinanceColors` extension). Strings in `lib/ui/core/l10n/app_{en,vi}.arb` (gen-l10n); add every new string to both files.
- **Android specifics:** `MainActivity` handles `minimize` (back on Home moves the task to back). The listener service is declared in the app manifest as `io.github.williamdomm.personalfinance.BankNotificationListener` (v1's class name, subclass of the plugin's) so v1's granted access survives the upgrade; the queue uses v1's SharedPreferences file `bank_inbox`. versionCode = 2000 + CI run number (raised from 1000 after local test builds reached 1022). Local test builds installed with adb must use a code below the next CI release (e.g. `--build-number=$((2000 + last run))`), or the official APK cannot install over them.
- Generated code (`*.g.dart`, `*.freezed.dart`, `l10n/generated/`) is git-ignored; run build_runner + gen-l10n after `pub get`.
- **Backend = Firebase** (ADR-0004; project `personal-finance-2b338`, Firestore `asia-southeast1`, **Blaze** plan since the first Cloud Function, with a budget alert). **Account is optional:** guest mode keeps everything on the device; Google sign-in (Firebase Auth + `google_sign_in`) enables sync of `users/{uid}/{table}/{id}` (LWW push in transactions, pull by server `syncedAt` cursor, cursor per uid in the `meta` table). First sign-in of an account on a device marks everything dirty so guest data joins the account. Sign-out asks keep / remove-from-phone. **Apps Script / Google Sheets is removed completely** (code, Sheet import, docs); v1 data moves over with a JSON backup export → import. **Groups & split bills (FR-100/101, done):** `groups/{gid}` + `expenses` / `settlements` + server-only `invites/{code}`; app reads live (members only, no disk cache – `persistenceEnabled: false`), writes only via the Python callable `groups` (`data.action` = create / join / addExpense / deleteExpense / settleUp / leave; actions listed in `main._GROUP_ACTIONS`, mirrored in `GroupsService`); UI in `lib/ui/groups/` (Home card → `/groups`, `/groups/:id` pushed above the tabs), balances in `domain/use_cases/group_balances.dart` (same rules as `finance_backend/groups.py` – keep in sync). Planned next: shared funds (FR-102). Cloud Functions in **Python** in `backend/firebase/functions/`, region **us-central1** (Tier 1 pricing keeps compute in the free tier; asia-southeast1 produced sub-dong charges that tripped a 1 VND cap) (ADR-0005: firebase-functions + firebase-admin, pytest, ruff; rule tests stay in JS).
  - **Python functions** (`backend/firebase/functions`, ADR-0005, runtime python312): `main.py` entry, `finance_backend/` modules, `tests/` (pytest), ruff. `parse_quick_add`: sign-in required, 50 calls/user/day in `ai_usage/{uid}` (closed to clients), prompt built server-side (same text as `ParseQuickAddUseCase.buildPrompt` – keep both in sync), Gemini `gemini-flash-lite-latest` (v1beta alias; fixed model names get retired) via the Gemini API with a free-tier AI Studio key in Secret Manager `GEMINI_API_KEY` (key lives in a separate project **without billing**, otherwise it is paid tier); runs as `functions-runtime@`. Local: `uv venv -p 3.12 venv && VIRTUAL_ENV=$PWD/venv uv pip install -r requirements-dev.txt`, then `venv/bin/pytest`, `venv/bin/ruff check .`. The Firebase CLI deploys from `functions/venv`. Add App Check before a public release.
  - **Cost guard:** spend caps (Firebase console; a 1 VND cap on Cloud Run Functions **paused all functions** after the first micro-charge on 2026-12-04 – caps must sit above expected micro-costs), a project budget (email), and the kill switch `stop_billing` (Pub/Sub `billing-alerts`, runs as `stop-billing@` with Billing Account Administrator + Project Billing Manager) that unlinks billing when spending reaches the budget amount (floor 1,000 VND). Check caps with `gcloud billing budgets list --billing-account=015020-7635AD-43331A --format='value(displayName,budgetFilter.services,spendCap.outputState)'` (`ENFORCED` = paused). Artifact Registry cleanup: images older than 1 day. Billing Account Viewer is granted to `pf-cil` for checks (`gcloud billing budgets list --billing-account=015020-7635AD-43331A`).
  - IAM for functions: `github-deployer` also has cloudfunctions.developer, run.developer, artifactregistry.admin, secretmanager.viewer, firebaseextensions.viewer, eventarc.developer, pubsub.viewer and actAs on `functions-runtime@` / `stop-billing@` / the App Engine and Compute Engine default accounts (Cloud Build). zsh: write `${P}:…`, not `$P:…` (`:t` is a modifier).
  - Config: `apps/mobile/lib/config/firebase_options.dart` + `android/app/google-services.json` (FlutterFire). They contain API keys, which the org's pre-commit secret scan blocks, so they are **git-ignored**; CI writes them from the repository secrets `FIREBASE_OPTIONS_DART` and `GOOGLE_SERVICES_JSON` (base64 of each file). Never add a `secrets.allowed` exception to get them committed. Re-run `flutterfire configure --project=personal-finance-2b338 --platforms=android --android-package-name=io.github.williamdomm.personalfinance --out=lib/config/firebase_options.dart --yes` after enabling providers.
  - Rules / indexes: `backend/firebase/` (owner-only, per-table field whitelist, `syncedAt == request.time`, no hard deletes). **Rule tests** in `backend/firebase/test/` run on the Firestore emulator (`npm ci && npm test`, needs Java 21); keep them in sync with `toSyncJson()` fields. Deployed by `.github/workflows/firebase.yml` (tests first) on push to `main` touching `backend/firebase/**`, **keyless** via Workload Identity Federation (pool `github`, provider `github-actions`, condition: `williamdomm/sapling-finance` + `refs/heads/main`) impersonating `github-deployer` (roles: firebaserules.admin, datastore.indexAdmin, firebase.viewer, serviceUsageConsumer – no data access). Manual deploy from the Mac is still possible with the local key.
  - Local CLI auth is **token-based only** (service account `pf-cil`: firebase.admin + serviceUsageAdmin; IAM admin roles were granted temporarily for the WIF setup and removed): key at `~/.config/personal-finance/firebase-admin.json` (never in the repo) via `GOOGLE_APPLICATION_CREDENTIALS`; gcloud uses an isolated config `CLOUDSDK_CONFIG=~/.config/personal-finance/gcloud`. Never run interactive `firebase login` / `gcloud auth login` on the owner's Mac.
  - The signing key's SHA-1/SHA-256 are registered on the Android app (needed for Google sign-in).
- Toolchain on the owner's Mac (Homebrew): Flutter in `/opt/homebrew/share/flutter`, Android SDK in `/opt/homebrew/share/android-commandlinetools`, JDK 21 (`/opt/homebrew/opt/openjdk@21`). No IDE – build from the CLI or CI and install with adb.

## Name and icon
- The app is called **Sapling** (shown under the icon, in the notification-access list and in texts); the icon is logo concept 9 "Money sprout" (`apps/mobile/assets/icon/src`, `meta/design/logo-concepts/`). Code names stay `personal_finance` / `io.github.williamdomm.personalfinance` (changing the applicationId would break installs over older versions). The repo was renamed from `personal-finance-pwa` to `sapling-finance` on 2026-12-07: GitHub redirects old repo URLs, but the old Pages URL is gone; the Workload Identity Federation provider condition and the `github-deployer` binding use the new name (update both if the repo is renamed again). The local folder is `~/IdeaProjects/sapling-finance` (renamed the same day; Python venv and Flutter build caches were recreated).

## What the app is
A personal finance app (income/expense by category, wallets, budgets, reports, calendar) that is **100% offline-first**. The v2 Flutter app and Firebase backend are described above; this section describes **v1**, whose web app now only serves as the live demo (data stays in the browser, no sync).

- `web/` – the app itself: a dependency-free PWA (plain HTML/CSS/JS, no bundler).
  - `index.html` – shell; inline script applies the saved theme (`localStorage['pf-theme']`) before first paint; `#boot` launch overlay hidden after the first render.
  - `app.js` – all app logic (state, rendering, forms, quick add, bubble, native bridge); local only – the Apps Script sync and online AI were removed.
  - `i18n.js` – `window.I18N = {en, vi}` strings + `SEED_NAMES`. UI is bilingual; `L(key, vars)` looks up strings.
  - `bank-parser.js` – offline rule-based parser for Vietnamese bank / e-wallet notifications.
  - `quick-parser.js` – offline natural-language parser for quick add ("phở 45k tiền mặt hôm qua").
  - `groups.js` – demo version of groups & split bills (sample friends in `S.groups`, local only; same split / balance rules as `group_balances.dart` – keep in sync). Settings shows a guest-mode account card; Google sign-in is app-only.
  - `demo.js` – demo mode (under `/demo/` or `?demo`): separate IndexedDB database `sapling-demo-v2` (bump the name when the sample data changes, so returning visitors get the new data), seeds ~3 months of English sample data; also used by `scripts/screenshots.mjs`.
  - `sw.js` – cache-first service worker; `VERSION` is stamped with the commit hash by CI. **Add every new web file to `ASSETS`.**
  - `vendor/` – Chart.js, `capacitor.js` (copied from `node_modules/@capacitor/core/dist/capacitor.js` – needed because the page has no bundler; without it `Capacitor.registerPlugin` is undefined in the Android app), fonts (Plus Jakarta Sans incl. Vietnamese subset).
- `android/` – Capacitor 8 wrapper (appId `io.github.williamdomm.personalfinance`, minSdk 26). Custom plugins in `android/app/src/main/java/io/github/williamdomm/personalfinance/`:
  - `BankNotificationListener` + `BankNotificationsPlugin` – NotificationListenerService that queues bank notifications in SharedPreferences; JS: `isEnabled`, `openSettings`, `getPending`, `remove`, event `notification`.
  - `LocalAIPlugin` – Gemini Nano via ML Kit GenAI Prompt API (`status`, `download`, `generate`).
  - `SpeechPlugin` – voice input via the system recognizer (`RecognizerIntent`), because Android WebView has no Web Speech API.
  - Also uses `@capacitor/app` (back button → `handleBack()`, `minimizeApp`) and `@capacitor/splash-screen` (held until first render, then `hide()`).
  - Signing: `android/app/sideload.keystore` (committed on purpose; sideload builds only).
- `tests/` – `node:test` unit tests for both parsers (`npm test`).
- `docs/SETUP.md` – end-user setup for v2 (install, Google sign-in, notification access, groups, AI, Play Protect workaround).

## Key design decisions
- Data lives in IndexedDB (`S` state object persisted by `persist()`); every change goes through `upsert()` (marks `_dirty`) → `commit()` (save, re-render, schedule sync).
- Seed categories/wallets have fixed ids (`c_food`, `w_cash`, `w_bank`…) and English stored names; `seedName()` shows the localized name.
- Default wallet is **Bank** (`w_bank`) everywhere a wallet is chosen.
- Quick add: local parser first; if confidence isn't high and AI is on → Gemini Nano on device (v2: then the `parse_quick_add` function for signed-in users); preview before saving; Undo on toasts.
- Add sheet has **Quick / Manual** modes (remembered in `S.prefs.quickMode`); typed text carries over to the form.
- Floating draggable "+" bubble: dimmed (opacity .4) unless pressed/dragged, snaps to the nearest side edge (kept 14px from the edge to avoid the Android back-swipe zone), position saved in `S.prefs.bubblePos`; tap = add sheet, hold = voice.
- Theme: `S.prefs.theme` = `auto` (dark 18:00–06:00) | `light` | `dark`; sun/moon switch + "switch automatically by time".
- Back gesture: native → `@capacitor/app` backButton; web → history API (one extra state above the start page). Order: close sheet → go Home → minimize/leave.
- Bottom sheets close by drag-down (`initSheetDrag`), backdrop tap or back.
- UX bar: the owner expects polished, modern fintech-style UX that behaves like native apps on popular Android phones (Samsung). Test gestures, not just clicks.

## CI (`.github/workflows/`)
- `ci.yml` – on pushes to `develop` and PRs: Flutter (pub get → build_runner + gen-l10n → `flutter analyze` → `dart test` for the parser → `flutter test`), Firestore rule tests on the emulator, Python functions lint + pytest, and the v1 JS parser tests (demo). No deploy, no release.
- `pages.yml` – on push to `main` touching `web/**`, `meta/design/**` or the build script: `scripts/build-site.sh` → Pages root = live demo (`meta/design/showcase.html`: phone frame running `/demo/` in an iframe, screen/sheet list on the left driving the app through same-origin `eval`, light/dark and vi/en switches, deep links like `#calendar`), `/demo/` = web app in demo mode (https://williamdomm.github.io/sapling-finance/), stamping `VERSION` in `sw.js`.
- `firebase.yml` – on push to `main` touching `backend/firebase/**`: rule tests + functions pytest → OIDC → Workload Identity Federation → `firebase deploy --only firestore,functions --force` (no secrets).
- `android.yml` – on push to `main` touching `apps/mobile/**`, `packages/**` or the workspace pubspec: Java 21 + Flutter → codegen → tests → `flutter build apk --release` → GitHub Release `android-v2.0.<run>` with asset `personal-finance.apk` (latest: `/releases/latest/download/personal-finance.apk`).

## Local commands
```bash
flutter pub get                                   # whole workspace, from the repo root
(cd apps/mobile && dart run build_runner build && flutter gen-l10n)
flutter analyze apps/mobile packages              # must report no issues
(cd packages/vn_finance_parser && dart test)
(cd apps/mobile && flutter test)
(cd apps/mobile && flutter build apk --release)   # JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
adb install -r apps/mobile/build/app/outputs/flutter-apk/app-release.apk
npm test                                          # v1 JS parser tests (web demo)
(cd backend/firebase && npm ci && npm run test:all) # rule tests + functions integration tests (emulator, Java 21)
(cd backend/firebase/functions && venv/bin/ruff check . && venv/bin/pytest -q)   # Python functions
```
For a quick UI check, serve `web/` (`npx serve web`) and open it in a mobile-sized browser window.
README screenshots: `(cd web && python3 -m http.server 8765) &` then `node scripts/screenshots.mjs http://localhost:8765/ meta/design/screens` (headless Chrome, demo data, previous month).

## Status / open items (as of 2026-12-01)
- Commit `16a65f4` (native bridge fix, back gesture, swipe-to-close sheets, Quick/Manual add, native voice, theme switch, launch screen) builds on CI (release `android-v1.1.2`) but is **not yet verified on a real device**.
- Still to verify on the S24: notification capture end-to-end with real Vietnamese bank apps, Gemini Nano availability (`LocalAI.status()`), voice recognizer, no white flash at launch, edge-swipe back.
- Ideas discussed but not built: publishing via Google Play internal testing (avoids Play Protect blocking); a "Lite" APK without notification access.
