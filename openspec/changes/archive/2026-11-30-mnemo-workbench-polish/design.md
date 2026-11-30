## Context

The Mnemo page is `src/Mnemo/App.elm` (≈1160 lines): header, spaces, runs (with the orchestrator
words), and the detail with the SVG graph from `Layout.layout`. It uses `Studio.DesignSystem` (token
stylesheet, `btn`, `badge`, `panel`, `emptyState`, `toast`), and CI rejects any colour literal
outside `Tokens.elm`. The graph Studio already reads its theme from `graphos-studio:theme` through
flags (`src/Main.elm`). This change comes after `mnemo-runs-tolerant-decode`, so `Run.tokens` is a
`Maybe`.

## Goals / Non-Goals

**Goals:** a page that stays readable with tens of runs and a 16-step graph, using components that
go into the design system rather than staying page-specific.

**Non-Goals:** routing or deep links for the Mnemo page, virtualised lists, an editable graph,
animation.

## Decisions

1. **New components go into `Studio.DesignSystem.Components`** (`banner`, `segmented`,
   `iconButton`, `copyButton`), not into `App.elm`. The catalogue change shows them, and the graph
   Studio can reuse them. *Rejected:* page-local helpers, which would end up written twice.
2. **Viewport as a pure transform.** `Layout.Viewport = { scale : Float, x : Float, y : Float }`,
   with `fit : Size -> Layout -> Viewport`, `zoomAt` and `pan`, applied as one SVG `transform` on a
   `<g>`. Pure functions, tested in `LayoutTest`. *Rejected:* a JS pan-zoom library through a port,
   which adds a dependency and is not testable in elm-test. *Rejected:* changing the SVG `viewBox`,
   which also scales the stroke width and the focus outline.
3. **The viewport size comes from `Browser.Dom.getElement`** on selection and on `onResize`. Fit
   needs the real size. A fixed size would break the narrow layout.
4. **Theme from flags.** `boot.js` passes `{ storedTheme, prefersDark }`; a port `saveTheme` writes
   the key. Storage access is wrapped in try/catch in `boot.js`. *Rejected:* a CSS-only
   `prefers-color-scheme` stylesheet, because the stylesheet is generated from one `Tokens` record
   per theme, and the toggle has to win over the system.
5. **Contrast checked as a test, not by eye.** `ContrastTest` computes the WCAG relative luminance of
   each status token pair in both themes. Failing pairs get new token values in `Tokens.elm`.
6. **Relative times are computed from `model.now`** (already updated by the poll tick), so they
   refresh with the poll without a second timer.
7. **Dismissed notices are keyed by `(route, errorText)`** in the model, so a new error on the same
   route shows again.

## Risks / Trade-offs

- [Wheel zoom takes over page scroll] → zoom only with Ctrl or ⌘ held, and plain wheel scrolls the
  page.
- [Contrast fixes change colours the graph Studio also uses] → the shared tokens change for both
  pages, and the catalogue preview shows the result before merge.
- [App.elm grows further] → move the run list (`Mnemo/RunList.elm`) and the graph view
  (`Mnemo/GraphView.elm`) into their own modules as part of this change.
