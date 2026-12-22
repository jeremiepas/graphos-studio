## Context

elm-format 0.8.8 (the nixpkgs pin) has no configuration file. `--elm-version` accepts `0.18` or `0.19`; the
default `auto` reads `elm.json`. A `.elm-format` file would be ignored, so the version is passed explicitly.

## Decisions

1. **One formatting commit, no hand edits.** Two elm-format passes were needed (`Mnemo/Format.elm` is not
   idempotent in one pass); the result validates clean and compiles to byte-identical `--optimize` bundles.
2. **Gate in CI with the pinned nixpkgs**, resolved by `.scripts/nixpkgs-rev.sh` like every other tool.
3. **No pre-commit hook**: the repository has no git-hooks mechanism, and the CI gate is the requirement.
