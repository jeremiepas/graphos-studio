## ADDED Requirements

### Requirement: The Mnemo page SHALL offer a Configuration view that reads the console's configuration

The Mnemo page SHALL offer a *Configuration* entry beside *Runs* and *Deliveries*. Opening it SHALL
read `GET /api/config` and show every section of the answer (searchable), with each leaf's path
key, its value, its default and whether the value comes from the file or the default. A console that
answers `404` MUST be shown as not offering configuration editing, and the view MUST NOT write
anything while it only reads.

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

### Requirement: Field editors SHALL match the type of the value and show inline validation

Each leaf SHALL get an editor by its value: a text field, a number field, a true/false select, an
enum select (`trace.mode`, `profiles.*.kind`), a one-per-line list, or raw JSON. A draft that does
not parse (a non-number in a number field, a value outside an enum) SHALL show its reason under the
field and MUST keep Preview disabled. *Reset to default* SHALL be offered when a default exists and
differs from the current value, and SHALL set the default as an explicit edit.

#### Scenario: A number field

- **WHEN** a person types `many` in `trace.retain_days`
- **THEN** the field shows "a number is expected" and Preview is disabled

#### Scenario: Reset to default

- **WHEN** a person presses *Reset to default* on `trace.mode`
- **THEN** the draft holds the default value and is previewed like any edit

### Requirement: Credentials SHALL appear as an entry name and a status, never as a value

A leaf that names a credentials entry SHALL show the entry name and `configured` or `missing`. An
untouched credentials leaf MUST NOT be sent in a preview or an apply, and an edited one SHALL send
the entry name only.

#### Scenario: A configured entry

- **WHEN** `memory.password_entry` is `{entry, status: configured}`
- **THEN** the page shows the entry name and a `configured` badge and holds no value

#### Scenario: Nothing is sent back unchanged

- **WHEN** a person edits another leaf and previews
- **THEN** the body holds that leaf only, not the credentials leaf

### Requirement: console.spaces SHALL be chosen from the spaces of the memory graph

The `console.spaces` leaf SHALL be a list of check boxes over the spaces of `GET /api/spaces` and the
spaces the file names: a served space checked, any other offered as "add X to console.spaces".
Toggling one SHALL change the draft by that space only.

#### Scenario: Adding a space

- **WHEN** a person checks *add homelab to console.spaces*
- **THEN** the draft of `console.spaces` holds the served spaces and `homelab`

### Requirement: Profile and delegate records SHALL show their slot counts

A profile or a delegate SHALL be a card named after it and showing a `slots N` badge, and the section
SHALL show the global `concurrency` value above its cards. A record whose name holds a dot MUST be
shown read-only with the reason.

#### Scenario: Slots before a change

- **WHEN** the configuration holds a delegate with `slots: 4` and `concurrency: 1`
- **THEN** its card shows `slots 4` and the section shows "concurrency 1"

### Requirement: Preview SHALL show the console's diff, errors and restart scope, and Apply SHALL need a clean preview and a name

*Preview* SHALL post only the edited leaves to `POST /api/config/preview` with the session's
`X-CSRF-Token` and show the console's unified diff, validation errors and restart scope. *Apply*
SHALL be enabled only after a preview with no error, with a name typed, and with no edit since. An
apply SHALL post the same leaves and `by` to `POST /api/config/apply` with the CSRF token. A preview
with errors MUST disable Apply and show the errors. The restart scope SHALL be told in words, and the
page MUST NOT say a change is live when a restart is needed.

#### Scenario: A clean preview

- **WHEN** a person edits `trace.retain_days`, presses *Preview* and types a name
- **THEN** the diff and "Restart needed: the console (mnemo web)" are shown and Apply is enabled

#### Scenario: A validation error

- **WHEN** the preview answers `errors: ["trace: retain_days must be at least 1"]`
- **THEN** the error is listed and Apply is disabled

#### Scenario: An edit after a preview

- **WHEN** a person edits a field after a preview
- **THEN** the preview is dropped and Apply is disabled until a new preview

### Requirement: Apply SHALL detect a concurrent change of the file and ask for a reload

Before an apply the page SHALL read `GET /api/config` again and compare it with the read it started
from. A difference SHALL stop the apply, send nothing, and ask the person to reload; *Reload* SHALL
drop the edits and read the file again.

#### Scenario: The file changed

- **WHEN** the re-read differs from the first read
- **THEN** the page shows that the file changed, that nothing was written, and offers a reload

### Requirement: The page SHALL show an applied change's diff and restart scope and keep the old values until a reload

After a successful apply the page SHALL show the console's diff and restart scope, lock the editors,
and say that the values on screen are those it read before until a reload. An apply answered `503`
with "the configuration was written" SHALL be shown as applied with the audit failure.

#### Scenario: Applied

- **WHEN** the apply answers `200`
- **THEN** the page shows the diff, the restart scope and a *Reload from the file* control, and the
  editors are locked

### Requirement: The page SHALL be read-only when the console cannot write

When an apply is answered `503` without having written, the page SHALL show the reason, keep the
values visible and disable Apply. A `403` SHALL be shown as a refused CSRF token and a `422` as the
console's validation messages.

#### Scenario: No write environment

- **WHEN** the apply answers `503 {"error": "this console has no write environment"}`
- **THEN** the page shows a read-only notice with the reason and Apply stays disabled

### Requirement: Leaving a dirty form or switching space SHALL ask first

When the form holds unsaved edits, selecting another list view or another space SHALL show a guard
with *Keep editing* and *Discard and leave*, and MUST NOT navigate until the person chooses.

#### Scenario: Leaving with edits

- **WHEN** a person with an edit selects *Runs*
- **THEN** the guard is shown and the page stays on *Configuration*
