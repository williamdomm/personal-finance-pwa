# Product overview – Personal Finance

> Status: backfilled from v1 (commit `16a65f4`, Android release `android-v1.1.2`), December 2026.

## One-liner
A personal finance app for Vietnamese users that **records money in and out with almost no typing**, works **100% offline**, and keeps the data in **the user's own Google Sheet** instead of a vendor's cloud.

## Problem
- Logging every expense by hand is tedious, so people stop after a week.
- Most of a Vietnamese user's money movements already show up as **bank / e-wallet notifications** – but they are not turned into records.
- Existing apps lock the data into their own cloud, need an account, and often do not work offline.

## Target users
| Persona | Needs |
|---|---|
| **Owner / primary user** – salaried professional in Vietnam, Android phone (Samsung Galaxy S24 Ultra), several bank accounts and e-wallets | Capture spending automatically, see where money goes each month, keep budgets, own the data |
| **Privacy-minded user** | No sign-up, no third-party server, data in a spreadsheet they control |
| **iPhone user** (v2) | Same app on iOS; bank notifications are not available there (platform limit) |

## Value proposition
1. **Near-zero-effort capture** – bank notifications become draft transactions; plain-language quick add (“phở 45k tiền mặt hôm qua”), voice, one-tap repeat.
2. **Offline first** – every feature works without internet; sync is a background detail.
3. **Your data, your Sheet** – Google Sheets via the user's own Apps Script; no vendor backend, no account.
4. **Native-feeling, modern fintech UX** – gestures, dark mode, polished visuals.

## Scope
### In scope (v1, shipped)
Transactions (expense / income / transfer), wallets, categories, monthly budgets, home dashboard, activity list + calendar, reports, plain-language quick add with offline parser + on-device / online AI, bank notification capture (Android), share/paste bank messages, Google Sheets sync, JSON backup, Vietnamese / English, light / dark / auto theme, floating quick-add bubble.

### Out of scope
- Multi-currency (VND only), investments / stocks, debts & loans tracking, shared / family accounts.
- Direct bank connections (Open Banking APIs) – not available to individuals in Vietnam.
- A hosted backend run by us.

## Platforms
| Version | Platforms | Technology |
|---|---|---|
| v1 | Android app (Capacitor wrapper), PWA in any browser | HTML/CSS/JS, IndexedDB, Apps Script |
| v2 (planned) | Android + iOS native apps; web kept only as a **demo** on GitHub Pages | Flutter, SQLite, Apps Script (unchanged API) |

## Success metrics (personal product)
- ≥ 90 % of the month's bank movements end up as transactions without manual typing.
- Adding a cash expense takes ≤ 5 seconds (open → saved).
- The app is used daily for 3 months in a row.

## Glossary
| Term | Meaning |
|---|---|
| Wallet | A place money lives: cash, a bank account, an e-wallet (MoMo…). Has an initial balance. |
| Transaction | Expense, income or transfer (between two wallets). |
| Inbox | Draft transactions detected from bank messages, waiting for the user to confirm. |
| Quick add | Natural-language input that becomes one or more draft transactions. |
| Sync key | Secret shared between the app and the user's Apps Script. |
| Soft delete | Records are flagged `deleted = 1` instead of removed, so deletes sync to other devices. |
