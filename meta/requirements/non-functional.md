# Non-functional requirements (NFR)

> Backfilled from v1 decisions; targets marked **(v2)** are new and apply to the Flutter rewrite.
> "Measured on" device for performance: Samsung Galaxy S24 Ultra (owner's phone) and one mid-range Android phone (e.g. Galaxy A3x) for v2.

## Availability & offline
| ID | Requirement | Status |
|---|---|---|
| NFR-001 | **Offline first**: every feature except sync and online AI works with no network. Data is written locally first; the UI never waits for the network. | Done (v1) |
| NFR-002 | Sync failures never lose or block local data; pending changes stay queued and retry on the next sync. | Done (v1) |
| NFR-003 | Bank notifications are captured while the app is closed and queued natively until the app reads them. | Done (v1) |

## Data & privacy
| ID | Requirement | Status |
|---|---|---|
| NFR-010 | **No vendor backend**: data stays on the device and in the user's own Google Sheet. No account, no analytics, no tracking. | Done (v1) |
| NFR-011 | Notification contents are processed on the device; only parsed drafts are stored (raw text truncated to 600 chars for review). | Done (v1) |
| NFR-012 | Online AI sends only the sentence plus category / wallet names to the user's own Apps Script; the Gemini API key stays in Script Properties. | Done (v1) |
| NFR-013 | Secrets (sync key, API keys, tokens) are never committed to the repository. | Done (v1) |
| NFR-014 | **(v2)** The sync key is stored in the platform secure store (Android Keystore / iOS Keychain), not in plain preferences. | Planned (v2) |
| NFR-015 | **(v2)** Optional app lock with device biometrics. | Planned (v2) |

## Data integrity & sync
| ID | Requirement | Status |
|---|---|---|
| NFR-020 | Records use globally unique ids; seed data uses fixed ids so several devices never duplicate it. | Done (v1) |
| NFR-021 | Conflict rule is deterministic: last write wins by `updatedAt` (ms); deletes are soft so they propagate. | Done (v1) |
| NFR-022 | The sync API contract (`ping`, `sync`, `ai`, `aiStatus` over `text/plain` POST) stays backward compatible so v1 and v2 clients can share one Sheet. | Done (v1) / must hold in v2 |
| NFR-023 | Money is stored as integer VND (no floating-point amounts). | Done (v1) |

## Performance
| ID | Requirement | Status |
|---|---|---|
| NFR-030 | Cold start to interactive Home ≤ 1.0 s on the reference phone; no white flash (themed launch screen). | v1: launch screen done; **(v2)** target measured |
| NFR-031 | **(v2)** Scrolling, sheet dragging and the bubble run at the display refresh rate (≥ 60 fps, 120 Hz where available) with no dropped-frame jank in normal use. | Planned (v2) |
| NFR-032 | **(v2)** Saving a transaction updates the UI in ≤ 100 ms with 10 000 transactions stored. | Planned (v2) |
| NFR-033 | Offline quick-add parsing completes in ≤ 50 ms per sentence. | Done (v1) |

## Usability & UX
| ID | Requirement | Status |
|---|---|---|
| NFR-040 | Modern fintech look; behaves like a native app on popular Android phones (Samsung, gesture navigation): edge-swipe back, drag-to-close sheets, no accidental exits. | Done (v1) |
| NFR-041 | Bilingual UI (vi / en); every user-visible string goes through the localization layer. | Done (v1) |
| NFR-042 | Light and dark themes with sufficient contrast (WCAG AA for text). | Done (v1) |
| NFR-043 | **(v2)** Touch targets ≥ 48 dp; supports system font scaling up to 130 % without broken layouts; screen-reader labels on icons. | Planned (v2) |
| NFR-044 | **(v2)** Follows platform conventions where users expect them (Android back, iOS swipe-back and safe areas). | Planned (v2) |

## Portability & compatibility
| ID | Requirement | Status |
|---|---|---|
| NFR-050 | Android 8.0+ (API 26). | Done (v1) |
| NFR-051 | **(v2)** iOS 15+ (on-device AI only where the OS supports it). | Planned (v2) |
| NFR-052 | Works on phone screens 360–480 dp wide; tablets get a centered layout. | Done (v1) |

## Maintainability & quality
| ID | Requirement | Status |
|---|---|---|
| NFR-060 | Text parsers are pure, platform-independent code with unit tests; tests run in CI before any build. | Done (v1) |
| NFR-061 | **(v2)** Follow the repository structure in `meta/architecture/repository-structure.md`; no ad-hoc folders. | Planned (v2) |
| NFR-062 | **(v2)** Prefer well-maintained, widely used libraries (see ADR-0003) over hand-written code. | Planned (v2) |
| NFR-063 | **(v2)** Static analysis with zero warnings; unit tests for domain / data layers, widget tests for key screens, one integration test of the add-transaction flow. | Planned (v2) |

## Delivery
| ID | Requirement | Status |
|---|---|---|
| NFR-070 | Work happens on `develop`; merging to `main` releases. Builds and deploys run only on `main`. | Done (v1) |
| NFR-071 | Android APK can be side-loaded (signed with a stable key so updates install over the previous version). | Done (v1) |
| NFR-072 | **(v2)** Release builds for Google Play (internal testing) and TestFlight use keys stored in CI secrets. | Planned (v2) |
