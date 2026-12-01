# Functional requirements (FR)

> Backfilled from v1 (commit `16a65f4`). Status: **Done (v1)** unless noted. v2 = Flutter rewrite must keep parity with every *Done (v1)* item unless it is marked otherwise.
> Platform notes: **A** = Android app, **W** = web/PWA, **i** = iOS (v2).

## 1. Transactions
| ID | Requirement | Status |
|---|---|---|
| FR-001 | The user can add an **expense** or **income** with amount (VND), category, wallet, date and optional note. | Done (v1) |
| FR-002 | The user can add a **transfer** between two different wallets; transfers do not count as income or expense. | Done (v1) |
| FR-003 | The user can edit and delete any transaction. Deletion is a soft delete (FR-081). | Done (v1) |
| FR-004 | The wallet field defaults to the user's **default wallet** (initially *Bank*). | Done (v1) |
| FR-005 | Saving actions that create records (quick add, repeat) show a toast with **Undo**. | Done (v1) |

## 2. Quick add (plain language)
| ID | Requirement | Status |
|---|---|---|
| FR-010 | The add sheet has **Quick** and **Manual** modes; the last used mode is remembered. Text typed in Quick carries over to the Manual form. | Done (v1) |
| FR-011 | Quick add parses Vietnamese (with or without diacritics) and simple English into one or more draft transactions: amounts (`45k`, `1tr2`, `2 triệu`, `3 củ`, `45.000`, `1,2 tỷ`), relative/absolute dates (`hôm qua`, `thứ 2`, `12/11`), wallets (`tiền mặt`, `ck`, `momo`), income/expense keywords, several items separated by commas / “và”. | Done (v1) |
| FR-012 | The category is guessed from the note, first from the user's **own past transactions** (learned), then from built-in keywords, else *Other*. | Done (v1) |
| FR-013 | If the offline parser is not highly confident and AI is enabled, the app asks AI in order: **on-device model** (Gemini Nano on Android) → **online Gemini** via the user's Apps Script. | Done (v1) |
| FR-014 | Parsed results are shown as a **preview** the user can edit or remove before saving. | Done (v1) |
| FR-015 | **Voice input**: the user can dictate the quick-add sentence (A: system speech recognizer, W: Web Speech API where available). | Done (v1) |
| FR-016 | **Repeat in one tap**: the user's most frequent transactions are offered as chips; tapping adds the same transaction today (with Undo). | Done (v1) |
| FR-017 | **Category shortcuts** in the quick sheet open the manual form with that category preselected. | Done (v1) |
| FR-018 | AI can be turned off in Settings; the app then only uses the offline parser. | Done (v1) |

## 3. Bank messages & inbox
| ID | Requirement | Status |
|---|---|---|
| FR-020 | **(A)** The app captures notifications from bank / e-wallet apps in the background (even when closed), after the user grants notification access. | Done (v1) |
| FR-021 | Settings shows whether notification access is enabled, opens the system screen to enable it, and refreshes the status when the user returns. | Done (v1) |
| FR-022 | Each message that looks like an account movement is parsed offline into a draft (type, amount, note, date, balance if present) and put in the **Inbox**. | Done (v1) |
| FR-023 | The same message is never offered twice (seen-ids list). | Done (v1) |
| FR-024 | The user can confirm (optionally changing category / wallet), or dismiss each inbox item; confirm-all is available. | Done (v1) |
| FR-025 | The user can **share** a bank SMS / message to the app (Android share sheet, PWA share target) or **paste** it. | Done (v1) |
| FR-026 | The home screen shows a banner with the number of inbox items. | Done (v1) |
| FR-027 | **(i)** iOS cannot read other apps' notifications; v2 offers share/paste and an iOS Shortcuts automation for bank SMS instead. | Planned (v2) |

## 4. Wallets & categories
| ID | Requirement | Status |
|---|---|---|
| FR-030 | Default wallets *Cash* and *Bank*, default expense and income categories (fixed ids, localized names). | Done (v1) |
| FR-031 | The user can create, rename, re-icon (emoji) and delete wallets, each with an initial balance. | Done (v1) |
| FR-032 | The user can create, edit (name, emoji, color) and delete categories, separately for expense and income. | Done (v1) |
| FR-033 | Wallet balance = initial balance + income − expense ± transfers. | Done (v1) |

## 5. Home dashboard
| ID | Requirement | Status |
|---|---|---|
| FR-040 | Greeting by time of day and today's date. | Done (v1) |
| FR-041 | **Total balance** card with per-wallet balances (tap a wallet to edit it). | Done (v1) |
| FR-042 | Month income and expense tiles with % change vs. the previous month. | Done (v1) |
| FR-043 | Budget alerts (FR-061) and **top spending** categories of the month. | Done (v1) |
| FR-044 | Five most recent transactions with *See all*. | Done (v1) |
| FR-045 | A month switcher (previous / next, month picker) applies to Home, Activity and Insights. | Done (v1) |

## 6. Activity
| ID | Requirement | Status |
|---|---|---|
| FR-050 | **List** of the month's transactions grouped by day with daily totals; filter by wallet and type; search notes / categories. | Done (v1) |
| FR-051 | **Calendar** of the month with daily income / expense totals, month summary (income, expense, net, average daily spending). | Done (v1) |
| FR-052 | Tapping a day shows that day's transactions; adding from there uses that date. | Done (v1) |

## 7. Insights
| ID | Requirement | Status |
|---|---|---|
| FR-060 | **Reports**: doughnut chart of the month by category (expense / income switch) with amounts and %; bar chart of income vs. expenses for the last 6 months. | Done (v1) |
| FR-061 | **Budgets**: monthly limit per expense category; progress bars; warning at **≥ 80 %**, alert when **over 100 %**; total spent / total budget. | Done (v1) |

## 8. Sync & backup
| ID | Requirement | Status |
|---|---|---|
| FR-080 | The user connects their own **Google Apps Script** web app (URL + sync key); the app tests the connection. | Done (v1) |
| FR-081 | Every record has `id`, `updatedAt`, `deleted`; local changes are flagged dirty and pushed automatically when online; changes from other devices are pulled with a server cursor; conflicts: **last write wins** by `updatedAt`. | Done (v1) |
| FR-082 | Sync status is always visible (Local only / Synced / Pending n / Error) and a manual *Sync now* exists. | Done (v1) |
| FR-083 | The user can disconnect sync without losing local data. | Done (v1) |
| FR-084 | **Export** all data to a JSON file and **import** it back. | Done (v1) |

## 9. Personalisation & app shell
| ID | Requirement | Status |
|---|---|---|
| FR-090 | **Language**: Vietnamese / English; default follows the phone language. | Done (v1) |
| FR-091 | **Theme**: light / dark switch plus “switch automatically by time” (dark 18:00–06:00, default on). | Done (v1) |
| FR-092 | **Floating quick-add bubble**: draggable, snaps to the nearest side edge (14 px inset to avoid the back-gesture zone), dimmed until touched, position remembered; tap = add sheet, hold = voice; can be turned off and reset. | Done (v1) |
| FR-093 | **Back navigation**: system back / edge swipe closes the open sheet → returns to Home → leaves (minimizes) the app. | Done (v1) |
| FR-094 | Bottom sheets close by dragging down, tapping the backdrop, or back. | Done (v1) |
| FR-095 | Launch screen in the theme's colours until the first frame is drawn (no white flash). | Done (v1) |
| FR-096 | **(W)** The app announces when a new version is installed. | Done (v1) |
| FR-097 | **(W)** Download link to the Android APK from Settings. | Done (v1) |

## Backlog (ideas, not committed)
| ID | Idea |
|---|---|
| FR-B01 | Monthly AI summary of spending. |
| FR-B02 | Unusual-spending alerts. |
| FR-B03 | End-of-month forecast. |
| FR-B04 | Ask questions about spending in natural language. |
| FR-B05 | Home-screen widget with balance / quick add. |
| FR-B06 | Recurring transactions (rent, subscriptions). |
