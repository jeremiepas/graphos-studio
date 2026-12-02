## Why

`Studio.DesignSystem` exists (`Tokens.elm`: two themes, colour, size and radius roles; `Components.elm`:
buttons, inputs, panel, badge, nav item, empty state, dialog, toast), and CI rejects colour literals
outside it. But the only way to see it is to run a page and reach the state that uses a component.
A reviewer cannot see what a token change does to every component, and the two pages (graph Studio,
Mnemo page) drift into page-local styles. `mnemo-workbench-polish` adds banners, a segmented filter
and icon buttons, so the system is about to grow, and there is no place to look at it.

A pull request also has no way to show its result: reviewers read Elm diffs of colours and layout.
The homelab already serves `*.avionix.space` behind Traefik with a wildcard certificate and has a
registry at `registry.avionix.space`. That is enough to give every open pull request its own page.

## What Changes

- **A design-system catalogue page**, a third entry of the bundle (`public/design-system/`), built
  only from `Studio.DesignSystem` and fixtures. It shows the tokens (colour swatches with their
  contrast ratios, sizes, radii, type), every component of `Components.elm` in each of its states,
  and the Mnemo composites (run row, banner, graph node and legend) drawn from the Mnemo fixtures.
  Light and dark are shown side by side, and there is a theme switch. It makes no network call.
- **A completeness check**: CI fails when a function exposed by `Components.elm` has no catalogue
  entry.
- **A preview for each open pull request** at
  `https://graphos-studio-<pr>-design-system.avionix.space`. The CI job builds the catalogue, puts it
  in a static-server image, pushes the image to `registry.avionix.space`, and applies one
  Deployment, one Service and one IngressRoute for that pull request in the `previews` namespace of
  the homelab. It then posts or updates one comment on the pull request with the link and the commit.
  Each new commit replaces the image. Closing the pull request deletes the three objects. A daily
  sweep deletes previews whose pull request is closed.
- **Only pull requests from this repository** get a preview. Pull requests from forks never run on
  the self-hosted runner.

Not in this change: previews of the graph Studio or the Mnemo page with live data (they need a
console and a graph server); previews for other repositories (the naming allows them later); visual
regression testing; a public npm or Elm package of the design system.

## Capabilities

### New Capabilities

- `design-system-catalogue`: the catalogue page, what it shows, and the check that every component
  appears in it.
- `pr-preview`: the per-pull-request preview deployment, its host name, its life cycle, its
  pull-request comment and its security limits.

### Modified Capabilities

None.

## Impact

- `graphos-studio`: `src/DesignSystem/Catalogue.elm` (+ `Main`), `public/design-system/index.html`,
  `.scripts/catalogue-coverage-check.sh`, `preview/Containerfile` and `preview/k8s/*.yaml`
  (templated with the PR number), `.github/workflows/preview.yml` and `preview-sweep.yml`, the
  `studio.yml` build of the third entry, and the README.
- **`homelab` (a separate pull request, needed first)**: the `previews` namespace, a self-hosted
  runner for `jeremiepas/graphos-studio` (labels `self-hosted,kubernetes,graphos-studio`) with a
  ServiceAccount whose Role allows `create/update/delete` of Deployments, Services and IngressRoutes
  in `previews` only, a registry push credential as a SealedSecret, a ResourceQuota and a
  LimitRange on `previews`, and the ArgoCD Application that syncs them. ArgoCD does not manage the
  per-PR objects themselves: they are created and deleted by CI.
- DNS: `*.avionix.space` must resolve to the Traefik entry. This is checked in task 1.1.
- No secret goes into the image or the page. The catalogue holds only fixtures.

**Measurement.** Measured on 2026-11-27: `Components.elm` exposes 14 functions over 272 lines and
`Tokens.elm` is 469 lines; no page shows them together. The homelab has no ApplicationSet controller
(AVI-1536), no `previews` namespace and no runner for `graphos-studio`. Target, not a result: every
open pull request has a working link within 10 minutes of a push, and no preview outlives its pull
request by more than a day.
