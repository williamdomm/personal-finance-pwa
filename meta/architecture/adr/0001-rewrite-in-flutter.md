# ADR-0001: Rewrite the app in Flutter for Android and iOS

- **Status:** Accepted (December 2026)
- **Deciders:** owner

## Context
v1 is a plain HTML/CSS/JS web app wrapped in Capacitor for Android. It works offline and integrates native features through custom plugins, but:
- Scrolling, sheet dragging and the floating bubble run in a WebView; full re-renders on every change and heavy CSS effects can cause jank on mid-range phones (NFR-031).
- The owner wants a native-feeling app on **both Android and iOS**, built from one codebase.
- iOS cannot read other apps' notifications regardless of technology, so the iOS app's value is the rest of the product.

Options considered:
1. **Optimise v1** (partial rendering, lighter effects): cheapest, keeps web + Android, but stays a WebView and iOS stays a PWA.
2. **Flutter**: AOT-compiled Dart, own GPU renderer (Impeller), one codebase for Android + iOS, close to native performance.
3. **Native Kotlin + Swift**: best platform fidelity, but two codebases for a one-person project.
4. React Native: viable, but the team has no React investment and Flutter gives more consistent custom UI.

## Decision
Rewrite the app in **Flutter** (option 2). Keep the Apps Script backend and its API contract unchanged. Keep the v1 web app only as a live demo on GitHub Pages.

## Consequences
- + Smooth 60/120 Hz UI, one codebase, an iOS app.
- + Platform-specific features (notification capture, on-device AI) stay native inside small plugin packages.
- − Full rewrite; v1 stays in use until v2 reaches parity with every `Done (v1)` FR.
- − Larger APK (~+10 MB) and an Apple Developer account (99 USD/year) to distribute on iOS beyond 7-day personal installs.
- − No installable web version any more (Flutter web is not a good PWA); the demo remains the v1 web app.
