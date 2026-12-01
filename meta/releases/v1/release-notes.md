# v1 release notes

Android releases are published automatically as `android-v1.1.<run>` (GitHub Releases). Highlights in order:

| Commit | Highlights |
|---|---|
| early | Offline-first PWA: transactions, wallets, categories, budgets, reports; Google Sheets sync (last write wins, soft deletes); GitHub Pages deploy |
| – | Calendar view with daily / monthly totals; redesigned fintech UI with centre “+” |
| – | Android app (Capacitor) capturing bank notifications into the Bank inbox; default wallet = Bank |
| `9598b15` | Quick add in plain language: offline parser, Gemini Nano on device, Gemini via Apps Script |
| `7a19023` | Vietnamese / English UI, light / dark / auto theme, floating quick-add bubble |
| `16a65f4` | Native bridge fix (notifications, Gemini Nano, sync at launch), back gesture, swipe-to-close sheets, Quick / Manual add, native voice, theme switch, launch screen |
| `android-v1.1.2` | First CI build containing `16a65f4` |
| develop (Dec 2026) | README refresh, develop/main release flow, product docs in `meta/`, design spec + live demo on GitHub Pages |
