## Why

`studio:format` said the sources were not elm-format-clean, so CI never checked formatting and a contributor's
editor could rewrite unrelated lines in any diff (graphos-studio #68).

## What Changes

- Format `src` and `tests` once with elm-format 0.8.8 (formatting only; the `--optimize` bundles are byte-identical).
- CI runs `elm-format --validate` next to elm-review; `studio:ci` and a new `studio:format-check` task do the same.
- elm-format 0.8.8 reads no `.elm-format` file (only `--elm-version`, `0.18|0.19`), so the pin is the explicit
  `--elm-version=0.19` flag plus `elm.json` (0.19.2); no dead config file is added.

## Capabilities

### Modified Capabilities

- `ci-workflow-policy`: CI fails when an Elm source is not elm-format clean.

## Impact

`.github/workflows/studio.yml`, `devenv.nix`, `README.md`, and every `.elm` file under `src/` and `tests/`.
