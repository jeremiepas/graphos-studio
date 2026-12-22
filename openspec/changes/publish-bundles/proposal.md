## Why

`studio.yml` builds `public/studio.js` and `public/mnemo/mnemo.js`, tests them, then discards them. The `mnemo/web`
image rebuilds the Mnemo bundle from source, so the two can drift and the image build needs an Elm toolchain (issue #66).

## What Changes

- `.github/workflows/release-bundles.yml` runs on a `v*` tag and on `workflow_dispatch`: it builds both bundles with
  the pinned Elm (`--optimize`), packages `studio-<tag-or-sha>.tar.gz` with `.scripts/package-bundles.sh`, uploads a
  workflow artifact, attests build provenance, and, for a tag, attaches the tarball, `manifest.json` and `SHA256SUMS`
  to the existing GitHub release.
- The release is created by the mnemo release workflows right after the tag; the new workflow waits for it and never
  creates one.
- `studio.yml` (pull request CI) is unchanged. A README "Release artifacts" section says how to consume the tarball.

Not in this change: the optional nginx image, the poc-graphos consumer.

## Capabilities

### New Capabilities

- `release-bundles`: what a tagged or dispatched run publishes and with which permissions.

### Modified Capabilities

None.

## Impact

`.github/workflows/`, `.scripts/`, `README.md`. No Elm source change.
