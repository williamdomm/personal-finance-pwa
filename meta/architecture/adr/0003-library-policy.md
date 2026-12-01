# ADR-0003: Prefer well-maintained community libraries over hand-written code

- **Status:** Accepted (December 2026)

## Context
v1 was intentionally dependency-free (custom sheet drag, i18n, sync, plugins). For v2 the owner wants to **reuse widely adopted, long-term supported libraries** and only write code that is specific to this product.

## Decision

### Selection criteria (all should hold)
1. Published on pub.dev with a **verified publisher**; first choice `flutter.dev` / `dart.dev`, then `fluttercommunity.dev` / well-known companies, then popular individual maintainers.
2. High adoption (top of its category by likes / downloads) and a **release in the last 12 months**.
3. Supports **Android and iOS** (where the feature exists on both), null safety, current Flutter stable.
4. Permissive licence (BSD / MIT / Apache-2.0).
5. Does what we need without forks or patches.

If nothing meets the bar, write the code ourselves and record why in this file (or a new ADR).
Before adding a dependency, check pub.dev for its current status; versions are pinned with `^` in `pubspec.yaml` and the lockfile is committed.

### Chosen libraries (initial)
| Need | Library | Publisher / note |
|---|---|---|
| State + DI | `provider` (+ `ChangeNotifier` view models) | Used by the official architecture guide |
| Navigation | `go_router` | flutter.dev |
| Local database | `drift` (SQLite) + `drift_flutter` | De-facto standard SQL ORM; reactive streams, migrations |
| Immutable models / JSON | `freezed`, `json_serializable`, `build_runner` | Standard code generation |
| HTTP (Apps Script API) | `http` | dart.dev |
| Simple preferences | `shared_preferences` | flutter.dev |
| Secrets (sync key) | `flutter_secure_storage` | Keystore / Keychain (NFR-014) |
| Localization | `flutter_localizations` + `intl`, gen-l10n (ARB) | Official |
| Charts | `fl_chart` | Most used Flutter chart library |
| Voice input | `speech_to_text` | Replaces v1 `SpeechPlugin` on both platforms |
| Biometric lock | `local_auth` | flutter.dev (NFR-015) |
| Backup export / import | `share_plus`, `file_picker` | fluttercommunity.dev / popular |
| Receive shared text (bank SMS) | `receive_sharing_intent` or `share_handler` | Evaluate at implementation time against the criteria |
| Connectivity for sync | `connectivity_plus` | fluttercommunity.dev |
| Ids | `uuid` | Popular |
| Launch screen / icons | `flutter_native_splash`, `flutter_launcher_icons` | Popular build-time tools |
| Lints | `flutter_lints` (+ stricter rules in `analysis_options.yaml`) | Official |
| Tests | `flutter_test`, `integration_test`, `mockito` (+ `build_runner`) | Official (dart.dev); matches the official agent skills |

Built into Flutter, no package needed: bottom sheets with drag-to-dismiss, haptics (`HapticFeedback`), back handling (`PopScope`), theming (Material 3 + `ThemeExtension`).

### Justified exceptions (we write the code)
| Area | Why |
|---|---|
| Vietnamese bank-message and quick-add parsing (`packages/vn_finance_parser`) | Product-specific; no library exists. Ported from v1 with its tests. |
| Bank notification capture (`packages/bank_notifications`) | Existing notification-listener packages are small and not consistently maintained; we need a background queue that survives app death. ~200 lines of Kotlin ported from v1. Re-evaluate if a package meets the criteria. |
| On-device AI (`packages/on_device_ai`) | No widely adopted plugin wraps ML Kit GenAI Prompt API / Apple Foundation Models yet. Re-evaluate yearly. |

## Consequences
- + Less custom code to maintain; community fixes and platform updates for free.
- − Dependency updates need attention (Dependabot / `flutter pub outdated` each release).
