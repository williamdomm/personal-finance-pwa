# Firebase backend

Project `personal-finance-2b338` (Firestore in `asia-southeast1`, functions in `us-central1` to stay inside the free tier, Blaze plan). See ADR-0004 for the decision:
the app works without an account; signed-in users sync their data here.

| File | Purpose |
|---|---|
| `firestore.rules` | Each user can only access `users/{uid}/{table}/{id}`; records must match the table's fields, carry `syncedAt = request.time`, and are never hard-deleted. |
| `firestore.indexes.json` | Composite indexes (none yet). |
| `test/` | Security-rule tests (`node:test` + `@firebase/rules-unit-testing`) on the Firestore emulator. |
| `functions/` | Cloud Functions in **Python** (ADR-0005). `parse_quick_add`: online step of quick add (after Gemini Nano on the phone) – sign-in required, 50 calls per user per day, Gemini Flash-Lite through the Gemini API with a free-tier AI Studio key from Secret Manager (`GEMINI_API_KEY`, key created in a separate project without billing). `groups`: one callable for every group action (create, join, addExpense, deleteExpense, settleUp, leave). `stop_billing`: cost kill switch. |

```bash
npm ci
npm test        # starts the Firestore emulator (needs Java 21) and runs test/*.test.js

cd functions
uv venv -p 3.12 venv && VIRTUAL_ENV=$PWD/venv uv pip install -r requirements-dev.txt
venv/bin/ruff check . && venv/bin/pytest -q
```

Deploys run from CI on `main` (`.github/workflows/firebase.yml`): tests first, then a keyless deploy through
Workload Identity Federation. A manual deploy from the owner's Mac uses a service-account key kept outside the repo:

```bash
export GOOGLE_APPLICATION_CREDENTIALS=~/.config/personal-finance/firebase-admin.json
npx firebase deploy --only firestore,functions --project personal-finance-2b338
```

## Cost guard

- Spend caps of **1 VND** per month on Cloud Run Functions, Gemini Developer API, Agent Platform API and App Hosting
  (set in the Firebase console), plus a 1 VND budget on the whole project that emails the owner.
- **Kill switch** `stop_billing` (Pub/Sub topic `billing-alerts`, runs as `stop-billing@`): when the project budget
  reports any cost, it unlinks the billing account, so nothing more can be charged. Re-link billing in the console to
  turn paid services back on. Firestore data and accounts are kept.
- Old function images are deleted after 1 day (Artifact Registry cleanup policy).
