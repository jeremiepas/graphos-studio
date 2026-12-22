## Decisions

- Separate workflow file, so the pull request CI keeps its triggers, paths and secrets.
- Three jobs, each with its own permissions: `build` (`contents: read`), `attest` (`id-token: write`,
  `attestations: write`), `release` (`contents: write`, tag runs only). Top-level `permissions` is `contents: read`.
- The release is not created here: `studio-release` and `openspec-release` already run `gh release create` after
  tagging, and a second creator would race or duplicate. The job polls up to 10 minutes for it, then fails with a
  message; re-running the job after the release exists attaches the assets (`--clobber`).
- `workflow_dispatch` uploads a workflow artifact (30 days) and an attestation only; it never touches a release.
- Tarball = the issue's list plus `public/index.html`, `public/ports.js` and `public/vendor/` (without them
  `studio.js` cannot be served). The `SHA256SUMS` inside covers every file in the tarball; the release `SHA256SUMS`
  covers the tarball and `manifest.json`.
- Every job is guarded by `github.repository`, so a fork never publishes.
