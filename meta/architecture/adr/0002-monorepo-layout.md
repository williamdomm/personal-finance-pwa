# ADR-0002: Monorepo with a Dart pub workspace, MVVM app architecture

- **Status:** Accepted (December 2026)

## Context
The project has a mobile app, a backend (Apps Script), reusable parsing logic, and native code that exists on one platform only. The owner asked for a standard, documented structure instead of free-form folders.

## Decision
- One repository. Top level: `apps/` (runnable apps), `packages/` (libraries and plugins), `backend/`, `meta/`, `docs/`, `scripts/`.
- **Dart pub workspaces** (built into Dart 3.6+) link `apps/mobile` and `packages/*` with one lockfile – no extra tool required. Melos may be added later only for task scripts.
- The Flutter app follows the **official Flutter app architecture guide** (MVVM: views + view models in `ui/<feature>`, repositories + services in `data/`, optional `domain/`).
- Platform-specific code is isolated in Flutter **plugin packages** (`packages/bank_notifications`, `packages/on_device_ai`), each with `android/` and/or `ios/` folders and one Dart API.
- Parsing logic is a **pure Dart package** so it is testable with `dart test` and reusable in isolates.

Full layout: [repository-structure.md](../repository-structure.md).

## Consequences
- + Clear place for every file; parsers and plugins can be tested alone.
- + Shared code is shared by construction; platform code cannot leak into `lib/`.
- − Slightly more setup than a single `flutter create` project.
