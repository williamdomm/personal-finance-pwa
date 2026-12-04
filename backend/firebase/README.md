# Firebase backend

Project `personal-finance-2b338` (Firestore in `asia-southeast1`, Spark plan). See ADR-0004 for the decision:
the app works without an account; signed-in users sync their data here.

| File | Purpose |
|---|---|
| `firestore.rules` | Each user can only access `users/{uid}/{table}/{id}`; records must match the table's fields, carry `syncedAt = request.time`, and are never hard-deleted. |
| `firestore.indexes.json` | Composite indexes (none yet). |
| `test/` | Security-rule tests (`node:test` + `@firebase/rules-unit-testing`) on the Firestore emulator. |
| `functions/` | (later) Cloud Functions in **Python** (`firebase-functions`, pytest) for groups, invites and split bills – needs the Blaze plan. |

```bash
npm ci
npm test        # starts the Firestore emulator (needs Java 21) and runs test/*.test.js
```

Deploys run from CI on `main` (`.github/workflows/firebase.yml`): tests first, then a keyless deploy through
Workload Identity Federation. A manual deploy from the owner's Mac uses a service-account key kept outside the repo:

```bash
export GOOGLE_APPLICATION_CREDENTIALS=~/.config/personal-finance/firebase-admin.json
npx firebase deploy --only firestore --project personal-finance-2b338
```
