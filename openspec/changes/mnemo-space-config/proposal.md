## Why

Spaces are separate partitions of the memory graph and each project keeps its own mnemo configuration file, but the
Configuration view edits only the console's loaded file: nothing says which file a served space uses. poc-graphos #133
(`console-space-config`, console API v4) lets the console resolve each served space's file and edit it through the
same preview and apply. This change makes the studio use it (graphos-studio #50) and moves the mnemo pin to the
revision that has it.

## What Changes

- **Scope switch.** The Configuration page opens with a switch: *Console (global)* or one of the served spaces (from
  `GET /api/spaces`). Selecting a space reads `GET /api/config?space=S`; the global view is unchanged. The chosen scope
  is kept in memory for the session and survives a reload of the view.
- **File header.** For a space the page shows the file's path, whether it is the console's own file (with a button to
  the global view), its last modified time and, when it cannot be edited, the console's reason.
- **Read-only with a reason.** A space with no file of its own (`200`, `read_only`, no leaf), a missing, unreadable,
  invalid or foreign file are shown read-only with the console's reason; no editor and no Apply appear.
- **Writes name the space.** Preview and apply send `space` with the edits and the hash, so only that space's file is
  written. The restart scope shown is the console's answer (no `console` scope for a space's file).
- **Guard.** Changing the scope with unsaved edits asks first, like leaving the view.
- **Pin.** `dev-stack/pins.json` moves to poc-graphos `8cf9cce`; the manifest copy, `expectedApiVersion` (now 4), the
  byte copies and the README follow. The four `config-space*.json` fixtures are copied byte for byte.

## Impact

- Code: `Mnemo.Config`, `Mnemo.ConfigView`, `Mnemo.Api`, `Mnemo.State`, `Mnemo.Decode`.
- Tests: `tests/Mnemo/ConfigSpaceTest.elm`, `tests/Mnemo/Fixtures.elm`, `tests/Mnemo/fixtures/console-config/`,
  `.scripts/fixture-drift-check.sh`.
- Capability: `mnemo-config-editor` (added requirements below).
