# Design tokens

Source of truth today: `web/style.css` (`:root` and `[data-theme="dark"]`). Visual reference: [product-design.html](product-design.html).
v2 maps these to a Material 3 `ThemeData` (`ColorScheme` for neutrals and primary) plus a `ThemeExtension<FinanceColors>` for the finance-specific colours.

## Colour
| Token | Light | Dark | Flutter mapping | Use |
|---|---|---|---|---|
| `bg` | `#f4f5fa` | `#0b0d14` | `ColorScheme.surface` (scaffold) | Screen background |
| `card` | `#ffffff` | `#151823` | `surfaceContainerLowest` | Cards, sheets |
| `card-2` | `#f7f7fb` | `#1b1f2d` | `surfaceContainer` | Inputs, segmented track, chips |
| `text` | `#0f172a` | `#f1f5f9` | `onSurface` | Primary text |
| `muted` | `#5b6678` | `#94a3b8` | `onSurfaceVariant` | Secondary text, captions |
| `line` | `#e6e9f0` | `#242a3a` | `outlineVariant` | Dividers, borders |
| `pri` | `#6d5dfc` | `#8b7dff` | `primary` | Primary actions, selection |
| `pri-2` | `#9b5cf6` | `#b18cff` | `secondary` | Gradient end, accents |
| `pri-soft` | `#efecff` | `#262150` | `primaryContainer` | Selected segment background, badges |
| `inc` / `inc-soft` | `#059669` / `#e7f8f1` | `#34d399` / `#0f2c24` | `FinanceColors.income(+Soft)` | Income amounts, OK budget |
| `exp` / `exp-soft` | `#e11d48` / `#fdecef` | `#fb7185` / `#34161e` | `FinanceColors.expense(+Soft)` | Expense amounts, over budget |
| `tr` | `#3b82f6` | `#3b82f6` | `FinanceColors.transfer` | Transfers |
| `warn` | `#f59e0b` | `#f59e0b` | `FinanceColors.warning` | Budget ≥ 80 % |
| `hero` | `135°: #5b4cf5 0%, #8b5cf6 55%, #d946ef 110%` | `135°: #4636d8, #7c3aed, #c026d3` | `FinanceColors.heroGradient` | Balance card, “+” button |
| `theme-color` (status bar) | `#f4f5fa` | `#0b0d14` | `SystemUiOverlayStyle` | System bars |

Category colours are per record (user-editable); tiles use the colour at ~12 % alpha (`1f` hex suffix) as background.

## Typography
Font: **Plus Jakarta Sans** (SIL OFL), bundled with the Vietnamese subset. Numbers use tabular figures (`FontFeature.tabularFigures()`).

| Role | Size / weight | Example |
|---|---|---|
| Display (balance) | 34 / 800, letter-spacing −3 % | `97,186,000 ₫` |
| Title (screen) | 24 / 800 | Good morning |
| Heading (section) | 17 / 700 | Top spending |
| Body | 15 / 500–600 | Food & Drinks |
| Caption | 12 / 500, `muted` | Nov 30 · Cash · Phở |
| Overline label | 11 / 700, uppercase, +8 % tracking | REPEAT IN ONE TAP |

## Shape, depth, layout
| Token | Value |
|---|---|
| `r` card radius | 22 |
| Control radius | 14 (inner segment 11), chips pill |
| Bottom bar | height 68, docked full width, hairline top border, square “+” (52 px, radius 17) in the centre |
| Shadow | `0 1 2 rgba(15,23,42,.04)`, `0 8 24 rgba(15,23,42,.06)`; large: `0 10 40 rgba(15,23,42,.14)`; dark: `0 1 2 rgba(0,0,0,.3)` |
| Screen padding | 16 |
| Touch target | ≥ 48 dp (v2, NFR-043) |

## Motion
| Interaction | Value |
|---|---|
| Sheet open / close | ~250 ms ease-out; drag-to-dismiss past ~30 % or a fast flick |
| Add button | square + in the docked bar; tap = add sheet, hold = voice (the floating bubble was removed) |
| Respect reduced motion | Disable non-essential animation when the OS asks |
