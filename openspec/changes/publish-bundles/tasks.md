## 1. Package

- [x] 1.1 Add `.scripts/package-bundles.sh`. Verify: `shellcheck` clean; run against locally built bundles it writes the
  tarball, `manifest.json` and `SHA256SUMS`, and `sha256sum -c` passes.

## 2. Workflow

- [x] 2.1 Add `.github/workflows/release-bundles.yml` and the README "Release artifacts" section. Verify: `actionlint`
  clean and `.scripts/check-workflow-pinning.sh` OK.
