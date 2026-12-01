# v1 scope – web app + Android wrapper

- **Status:** shipped; in daily use on the owner's phone.
- **Stack:** plain HTML/CSS/JS PWA (`web/`), IndexedDB, Capacitor 8 Android wrapper (`android/`), Google Apps Script backend.
- **In scope:** every FR marked `Done (v1)` in [functional.md](../../requirements/functional.md).
- **Out of scope:** iOS app (PWA only), app lock, widgets, recurring transactions.
- **Known limits:** WebView performance on mid-range phones; Play Protect blocks side-loaded APKs that request notification access in Vietnam (install with `adb install -r`).
