# v2 scope – Flutter app for Android + iOS

- **Status:** planned. Decision: [ADR-0001](../../architecture/adr/0001-rewrite-in-flutter.md). Layout: [repository-structure.md](../../architecture/repository-structure.md).

## Must have (release blocker)
- Parity with every `Done (v1)` FR in [functional.md](../../requirements/functional.md), except web-only FR-096 / FR-097.
- NFR targets marked **(v2)**: 60/120 fps interactions (NFR-031), ≤ 100 ms save with 10k transactions (NFR-032), secure sync key (NFR-014), accessibility basics (NFR-043), platform conventions (NFR-044).
- Same Apps Script API (NFR-022); a v1 and a v2 device can sync the same Sheet.
- Android: same `applicationId` and signing key as v1 so it installs over it; data comes back from the Sheet or a v1 JSON export.

## iOS specifics
- No notification capture (FR-027): share / paste + Shortcuts automation for bank SMS.
- On-device AI via Apple Foundation Models where supported, otherwise online Gemini only.
- Distribution: personal install via Xcode (free, 7-day) during development; TestFlight requires the Apple Developer Program.

## Should have
- App lock with biometrics (NFR-015).
- Google Play internal testing track (avoids Play Protect blocking).

## Later (backlog)
FR-B01 … FR-B06 (AI summary, anomaly alerts, forecast, Q&A, widget, recurring).

## Milestones
1. Workspace + `vn_finance_parser` with ported tests.
2. Data layer: drift schema, repositories, sync client against the existing Sheet.
3. UI shell: theme from tokens, router, bottom bar, sheets, bubble, back handling.
4. Screens: Home → Add (manual, quick, preview) → Activity → Insights → Settings → Inbox.
5. Plugins: bank notifications (Android), on-device AI, speech.
6. Hardening: performance measurement on S24 Ultra + a mid-range phone, accessibility pass, CI for APK / IPA.
