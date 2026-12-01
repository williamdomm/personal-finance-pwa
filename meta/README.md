# meta/ – product knowledge base

> Only `meta/design/` (design spec, tokens, screenshots) and this index are published in the repository.
> `product/`, `requirements/`, `releases/`, `architecture/` and `sad/` are **kept locally** (git-ignored) – back them up yourself.

Everything that describes **what** the product is and **why**, independent of the code.
Code explains *how*; this folder is the source of truth for scope, requirements and design decisions.

```
meta/
  product/
    overview.md            Vision, users, problems, scope, glossary
  requirements/
    functional.md          FR-xxx – what the product does (backfilled from v1)
    non-functional.md      NFR-xxx – quality attributes (offline, privacy, performance…)
  design/
    product-design.html    Product design spec (screens, flows, gestures, components, tokens).
                           Published as a Claude artifact; this file is the offline copy and is
                           served on GitHub Pages (scripts/build-site.sh wraps it into a full page)
    screens/               App screenshots (scripts/screenshots.mjs), used by the spec and README
    design-tokens.md       Colors, type, radius, spacing, motion (source for the Flutter theme)
  architecture/
    repository-structure.md  Target monorepo layout for the Flutter rewrite (follow it, no freestyle)
    adr/                     Architecture Decision Records, one decision per file
  sad/
    SAD.md                 Software Architecture Document: C4 (context, container, component, code),
                           UML (use case, sequence, state, activity), ERD, data flow & data architecture
  releases/
    README.md              Version index
    v1/                    Current product: PWA + Capacitor Android wrapper
    v2/                    Planned: Flutter app for Android + iOS
```

## Conventions
- **English only** (same rule as the rest of the repo).
- Requirement ids are stable: never renumber; mark removed ones as `Deprecated in vX` instead of deleting.
- Every requirement has a **status**: `Done (v1)`, `Planned (v2)`, `Deprecated`…, and v2 work links back to the ids it implements.
- A new product version gets `releases/vN/` with at least `scope.md` (what is in / out) and `release-notes.md` once shipped.
- An architecture or library decision that is hard to reverse gets an ADR (`adr/NNNN-title.md`, status `Proposed → Accepted → Superseded`).
- When code changes behaviour, update the matching FR/NFR in the same commit.
