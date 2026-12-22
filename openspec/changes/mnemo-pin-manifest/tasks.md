## 1. Pin

- [x] 1.1 Move `dev-stack/pins.json` to poc-graphos `ffe6c9d` and update the README. Verify: `devenv tasks run dev-stack:fetch`.

## 2. Manifest

- [x] 2.1 Record `dev-stack/console-api-manifest.json`. Verify: `.scripts/fixture-drift-check.sh` compares it with the pin.
- [x] 2.2 Check each copy by sha256 against it. Verify: appending a byte to `tests/Mnemo/fixtures/spaces.json` fails the check and names the file and the version.
- [x] 2.3 `expectedApiVersion` and the muted line. Verify: `elm-test`.
