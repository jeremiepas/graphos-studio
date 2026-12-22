## Why

The configuration editor of `mnemo-config-editor` (graphos-studio #75) had to work around five gaps of the
console: a leaf was addressed by a dotted string, so a profile named `ornith-1.5-9b` was read-only; there was no
content hash, so the page read the file again just before an apply and left a race window; a write dropped every
comment of the file; a key or a record could not be removed; and the editor kinds and the read-only state were
inferred (from values, from a `503`). poc-graphos #122 (`config-edit-in-place`) closes all five and changes the
read: `path` is now an array. This change moves the editor to that contract.

## What Changes

- **Path arrays.** The read answers `path` as an array of segments and `path_text` for display; the page addresses
  leaves by segments and sends `fields` as a list of `{path, value}` and `{path, remove: true}`. A record whose
  name holds a dot is editable. An older console that sends `path` as a string is still read (split on dots); it
  cannot be written to, as it does not take the list form of `fields`.
- **The hash.** `hash` of the read is sent with preview and apply. A `409` is shown as "the file changed since you
  loaded it" with a *Reload*. The re-read before apply is removed.
- **The schema.** The editor kind comes from each leaf's `type` and `enum`; the inference stays only for a console
  that sends none. The top-level `read_only` puts the page in read-only mode on load; a `503` still does for an
  older console.
- **Reset to default is a removal** (`remove: true`) for a leaf the file sets and that has a default, so the key
  leaves the file instead of being written with the default.
- **Add and remove records** (profiles, delegates, sources): an *Add* form per section (a name and the leaves the
  console's validation requires) and a *Remove* action on each record, staged and sent by the same preview and
  apply.
- **Not in place.** A `422` with `in_place: false` shows the console's reason and offers no Apply.
- **Comments.** The "comments are lost" warning is replaced by a note that only the changed lines are edited and
  that replacing a whole list drops the comments between its items (a limit of the contract). The plan shows
  `changed_paths`.
- Fixtures: the six `config*.json` of poc-graphos `mnemo/test/fixtures/console-api/` are copied byte for byte.

Task 3.2 of `mnemo-config-editor` (the poc-graphos follow-ups) is done by #122 and this change.

## Impact

- Code: `Mnemo.Config`, `Mnemo.ConfigView`, `Mnemo.State` (the recheck effect goes), `Studio.DesignSystem.Tokens`.
- Tests: `tests/Mnemo/ConfigTest.elm`, `tests/Mnemo/Fixtures.elm`, `tests/Mnemo/fixtures/console-config/`,
  `.scripts/fixture-drift-check.sh`.
- Capability: `mnemo-config-editor` (modified requirements below).
