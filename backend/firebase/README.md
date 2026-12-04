# Firebase backend

Project `personal-finance-2b338` (Firestore and functions in `asia-southeast1`, Blaze plan). See ADR-0004 for the decision:
the app works without an account; signed-in users sync their data here.

| File | Purpose |
|---|---|
| `firestore.rules` | Each user can only access `users/{uid}/{table}/{id}`; records must match the table's fields, carry `syncedAt = request.time`, and are never hard-deleted. |
| `firestore.indexes.json` | Composite indexes (none yet). |
| `test/` | Security-rule tests (`node:test` + `@firebase/rules-unit-testing`) on the Firestore emulator. |
| `functions/` | Cloud Functions in **Python** (ADR-0005). `parse_quick_add`: online step of quick add (after Gemini Nano on the phone) – sign-in required, 50 calls per user per day, Gemini on Vertex AI with the function's service account. Groups / split bills come here next. |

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
