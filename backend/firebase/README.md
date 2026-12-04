# Firebase backend

Project `personal-finance-2b338` (Firestore in `asia-southeast1`). Deployed from this folder with a
service-account key kept outside the repo:

```bash
export GOOGLE_APPLICATION_CREDENTIALS=~/.config/personal-finance/firebase-admin.json
npx firebase-tools deploy --only firestore
```

- `firestore.rules` – each user can only access `users/{uid}/…`.
- `firestore.indexes.json` – composite indexes (none yet).
