## MODIFIED Requirements

### Requirement: The Mnemo page SHALL offer a Configuration view that reads the console's configuration

The Mnemo page SHALL offer a *Configuration* entry beside *Runs* and *Deliveries*. Opening it SHALL
read `GET /api/config` and show every section of the answer (searchable), with each leaf's path
key, its value, its default and whether the value comes from the file or the default. Each leaf's
`path` SHALL be read as an array of segments (a string `path` from an older console SHALL be split on
dots) and its `path_text` shown, and the `hash` of the read SHALL be kept. A console that answers `404`
MUST be shown as not offering configuration editing, and the view MUST NOT write anything while it only
reads.

#### Scenario: Reading the configuration

- **WHEN** a person opens *Configuration* on a console that serves `GET /api/config`
- **THEN** each section appears with its leaves, and `trace.retain_days` shows its value, `default: 7`
  and a `file` badge

#### Scenario: A value from the default

- **WHEN** a leaf's `source` is `default`
- **THEN** the leaf shows a `default` badge

#### Scenario: A console without the route

- **WHEN** `GET /api/config` answers `404`
- **THEN** the view says the console does not offer configuration editing and shows no editor

#### Scenario: A dotted record name

- **WHEN** the read has a leaf with `path` `["profiles", "ornith-1.5-9b", "slots"]`
- **THEN** the profile `ornith-1.5-9b` is one editable record and the leaf is sent by those three segments

#### Scenario: An older console

- **WHEN** a leaf's `path` is the string `trace.mode` and there is no `hash`
- **THEN** the leaf reads with the segments `trace` and `mode` and the page keeps no hash

### Requirement: Field editors SHALL match the type of the value and show inline validation

Each leaf SHALL get an editor from the `type` and `enum` the console answers for it: a text field for
`string`, a number field for `integer` and `number`, a true/false select for `boolean`, a one-per-line
list (or raw JSON for a list that is not of strings) for `list`, a credentials entry field for `entry`, and
a select over `enum` when it is not empty. A leaf from a console that answers neither SHALL get an editor
inferred from its value. A draft that does not parse SHALL show its reason under the field and MUST keep
Preview disabled. *Reset to default* SHALL be offered when a default exists and differs from the current
value; for a leaf the file sets it SHALL stage a removal of the key (`remove: true`), and for a leaf that
shows its default it SHALL only revert the draft.

#### Scenario: A number field

- **WHEN** a person types `many` in `trace.retain_days`
- **THEN** the field shows "a number is expected" and Preview is disabled

#### Scenario: The console's enum

- **WHEN** a leaf answers `type` `string` and `enum` `["off", "sizes", "content"]`
- **THEN** it is a select over those values

#### Scenario: Reset to default

- **WHEN** a person presses *Reset to default* on `trace.mode`, which the file sets
- **THEN** the draft shows the default value and the preview body holds `{path: ["trace", "mode"], remove: true}`

### Requirement: Profile and delegate records SHALL show their slot counts

A profile or a delegate SHALL be a card named after it and showing a `slots N` badge, and the section
SHALL show the global `concurrency` value above its cards. A record whose name holds a dot MUST be
editable like any other.

#### Scenario: Slots before a change

- **WHEN** the configuration holds a delegate with `slots: 4` and `concurrency: 1`
- **THEN** its card shows `slots 4` and the section shows "concurrency 1"

#### Scenario: A profile named with a dot

- **WHEN** the configuration holds the profile `ornith-1.5-9b`
- **THEN** its leaves have editors and no read-only notice

### Requirement: Preview SHALL show the console's diff, errors and restart scope, and Apply SHALL need a clean preview and a name

*Preview* SHALL post only the edited leaves, as `fields` entries with a path array, and the `hash` of
the read to `POST /api/config/preview` with the session's `X-CSRF-Token`, and show the console's unified
diff, validation errors, `changed_paths` and restart scope. *Apply* SHALL be enabled only after a preview
with no error, with a name typed, and with no edit since. An apply SHALL post the same entries, the hash
and `by` to `POST /api/config/apply` with the CSRF token, without reading the configuration again. A
preview with errors MUST disable Apply and show the errors. The page SHALL say that the comments of the
file are kept and that replacing a whole list drops the comments between its items, and MUST NOT say the
whole file is rewritten. The restart scope SHALL be told in words, and the page MUST NOT say a change is
live when a restart is needed.

#### Scenario: A clean preview

- **WHEN** a person edits `trace.retain_days`, presses *Preview* and types a name
- **THEN** the diff, the changed paths and "Restart needed: the console (mnemo web)" are shown and Apply
  is enabled

#### Scenario: A validation error

- **WHEN** the preview answers `errors: ["trace: retain_days must be at least 1"]`
- **THEN** the error is listed and Apply is disabled

#### Scenario: An edit after a preview

- **WHEN** a person edits a field after a preview
- **THEN** the preview is dropped and Apply is disabled until a new preview

### Requirement: Apply SHALL detect a concurrent change of the file and ask for a reload

The `hash` of the read SHALL be sent with preview and apply. A `409` to either SHALL stop the flow, write
nothing, say that the file changed since it was loaded and offer *Reload*, which SHALL drop the edits and
read the file again. The page MUST NOT read the configuration again before an apply.

#### Scenario: The file changed

- **WHEN** the console answers `409` to an apply
- **THEN** the page shows "The file changed since you loaded it", that nothing was written, and offers a reload

### Requirement: The page SHALL be read-only when the console cannot write

The page SHALL be read-only when the read answers `read_only` `true`, or, for an older console, when an
apply is answered `503` without having written: it SHALL show the reason, keep the values visible and
disable Apply. A `403` SHALL be shown as a refused CSRF token and a `422` as the console's validation
messages.

#### Scenario: A read-only console

- **WHEN** `GET /api/config` answers `read_only` `true`
- **THEN** the page shows a read-only notice before any apply and Apply stays disabled

#### Scenario: No write environment on an older console

- **WHEN** the apply answers `503 {"error": "this console has no write environment"}`
- **THEN** the page shows a read-only notice with the reason and Apply stays disabled

## ADDED Requirements

### Requirement: A record SHALL be added through a form and removed through an action, both previewed

Each record section (`profiles`, `delegates`, `sources`) SHALL show an *Add* form (a name, except for a source,
which takes the next index, and the leaves the form asks for) and each record SHALL show a *Remove* action. Add
SHALL stay disabled while the name is empty or already used or a leaf is empty or does not parse. Staging an
addition SHALL send `{path: [section, name], value: {leaf: value, ..}}` and staging a removal SHALL send
`{path: [section, name], remove: true}`, both in the next preview and apply; nothing is written before Apply.
A staged removal SHALL drop the edits of the leaves inside the record, and a staged record SHALL be taken
back before the preview.

#### Scenario: Adding a profile

- **WHEN** a person fills the name `fresh` and its leaves and presses *Add profile*, then *Preview*
- **THEN** the body holds `{path: ["profiles", "fresh"], value: {url, model, ..}}` and the record is listed as new

#### Scenario: Removing a record

- **WHEN** a person presses *Remove* on the profile `lfm3-1.7b-fast` and previews
- **THEN** the body holds `{path: ["profiles", "lfm3-1.7b-fast"], remove: true}` and the card says the removal is staged

#### Scenario: An incomplete form

- **WHEN** the model of the form is empty
- **THEN** *Add profile* is disabled and the form says "model is required"

### Requirement: An edit the console cannot place in the file SHALL show the console's reason and offer no Apply

A `422` with `in_place` `false` to a preview or an apply SHALL be shown as an edit that can't be placed without
rewriting the file, with the console's reason, SHALL write nothing and MUST NOT offer Apply.

#### Scenario: Not in place

- **WHEN** the console answers `422` with `in_place` `false` and a reason naming `memory.password_entry`
- **THEN** the page shows that reason and Apply is disabled
