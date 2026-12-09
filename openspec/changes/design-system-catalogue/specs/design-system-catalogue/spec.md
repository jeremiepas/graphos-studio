## Purpose

Shows the whole Studio design system (tokens, components and Mnemo composites) on one static page,
so a reviewer can see the effect of a change to the system without running a page or a server.

## ADDED Requirements

### Requirement: The catalogue is a static entry of the bundle

The Studio SHALL build a third entry to `public/design-system/` (`index.html` and its script). The
page SHALL render from the design-system modules and from fixture data compiled into it, and MUST
NOT make any network request after it loads. The graph Studio and Mnemo entries MUST stay unchanged.

#### Scenario: Built by CI

- **WHEN** the Studio CI builds the bundle
- **THEN** `public/design-system/index.html` and its script exist next to the two other entries

#### Scenario: No network

- **WHEN** the page is opened from a static server with no API behind it
- **THEN** every section renders and the browser records no request after the page's own files

### Requirement: The catalogue shows every token

The page SHALL show, for each theme side by side: every colour role of `Tokens` as a swatch with
its name and value, and for each foreground/background pair used by a component, the contrast
ratio and whether it meets 4.5:1; every size, spacing and radius token on a scale; and the type
styles. A switch SHALL show the whole page in light or dark.

#### Scenario: A colour token changes

- **WHEN** a pull request changes the value of the `focus` token
- **THEN** the catalogue's `focus` swatch and every component state that uses it show the new value

#### Scenario: A pair below 4.5:1

- **WHEN** a component pair's contrast is under 4.5:1 in one theme
- **THEN** the catalogue marks that pair as failing for that theme

### Requirement: The catalogue shows every component in its states

The page SHALL show every function exposed by `Studio.DesignSystem.Components`, each with its
name, a short usage note, and every state it has: for example enabled, disabled, focused and
pressed for buttons; empty, filled and invalid for inputs; each level for banners and toasts; open
for dialogs. It SHALL also show the Mnemo composites (run row, notice banner, graph node in each
status, graph legend) drawn from the Mnemo test fixtures. Every interactive example SHALL be
operable by keyboard. CI SHALL fail when an exposed function of `Components.elm` has no catalogue
entry.

#### Scenario: A new component without an entry

- **WHEN** `Components.elm` exposes a new function and the catalogue has no entry for it
- **THEN** the catalogue coverage check fails in CI and names the function

#### Scenario: Graph node statuses

- **WHEN** the catalogue is opened
- **THEN** a graph node is shown in each status the Mnemo graph can show, each with its text label
