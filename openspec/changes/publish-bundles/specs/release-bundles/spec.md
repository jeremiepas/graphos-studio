## ADDED Requirements

### Requirement: A tag publishes the built bundles as release assets

On a `v*` tag push, `release-bundles.yml` SHALL build `public/studio.js` and `public/mnemo/mnemo.js` with the Elm of the
`devenv.yaml` nixpkgs pin and `--optimize`, package `studio-<tag>.tar.gz`, and attach it, `manifest.json` and
`SHA256SUMS` to the GitHub release of that tag. It SHALL NOT create a release.

#### Scenario: A tag whose release exists

- **WHEN** `v0.1.13` is pushed and its release exists
- **THEN** the release holds `studio-v0.1.13.tar.gz`, `manifest.json` and `SHA256SUMS`

#### Scenario: A tag without a release

- **WHEN** no release for the tag appears within 10 minutes
- **THEN** the release job fails and creates nothing

### Requirement: The tarball is servable and self-describing

The tarball SHALL contain `public/studio.js`, `public/mnemo/mnemo.js`, `public/mnemo/index.html`,
`public/mnemo/boot.js`, `assets/`, `manifest.json` and a `SHA256SUMS` of every file. `manifest.json` SHALL name the
version, the source commit, the nixpkgs revision, the Elm version, the build time and the sha256 of every file.

#### Scenario: Unpacking

- **WHEN** the tarball is unpacked and `public/mnemo` is served
- **THEN** `index.html`, `boot.js` and `mnemo.js` are present and `sha256sum -c SHA256SUMS` passes

### Requirement: A dispatch run publishes no release

`workflow_dispatch` SHALL upload a workflow artifact with an explicit retention and SHALL NOT create or modify a
release. Only the `release` job SHALL have `contents: write`, and only the `attest` job `id-token: write` and
`attestations: write`.

#### Scenario: Dispatching from a branch

- **WHEN** the workflow is dispatched on a branch
- **THEN** the `release` job is skipped and the artifact `studio-bundles` exists

### Requirement: A fork never publishes

Every job SHALL run only when `github.repository` is `jeremiepas/graphos-studio` (the `release` job through its `needs`).

#### Scenario: A fork

- **WHEN** the workflow is triggered in a fork
- **THEN** no job runs
