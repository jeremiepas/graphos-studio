## ADDED Requirements

### Requirement: The Configuration view SHALL let a person choose the console's global file or one served space's file

The Configuration view SHALL show a scope switch with *Console (global)* and each served space. Selecting a space
SHALL read `GET /api/config?space=S` and show that space's sections, and the global scope SHALL read `GET /api/config`
as before. The chosen scope SHALL be kept in memory for the session and kept when the view is reloaded.

#### Scenario: Selecting a space

- **WHEN** a person selects `hlibs` in the switch
- **THEN** the page reads `GET /api/config?space=hlibs` and shows that file's sections

#### Scenario: Reloading keeps the scope

- **WHEN** a person reloads the view while `hlibs` is selected
- **THEN** the page reads `GET /api/config?space=hlibs` again

#### Scenario: A space the console does not serve

- **WHEN** the console answers `404` to the read of a space
- **THEN** the page says the console does not serve that space and shows no editor

### Requirement: The Configuration view SHALL show the file of the selected space

For a space, the view SHALL show the file's path, its last modified time and whether it is the console's own file,
and when it is, the view MUST offer a way to the global view. The view MUST NOT show another space's file under a
space's name.

#### Scenario: The header of a space

- **WHEN** the console answers `config_file` with a path and a modified time for `hlibs`
- **THEN** the page shows `File of hlibs: <path>` and `Last modified <time>`

#### Scenario: The console's own file

- **WHEN** `config_file.own` is true
- **THEN** the page offers *Open the global view*

#### Scenario: A late answer

- **WHEN** the answer for a space the person has already left arrives
- **THEN** the page ignores it

### Requirement: The Configuration view SHALL be read-only with the console's reason when a space has no editable file

A space with no file of its own, or whose file is missing, unreadable, invalid or belongs to another space, SHALL be
shown read-only with the console's reason from `config_file.reason`. The view MUST NOT show an editor or Apply for a
space without a configuration to read.

#### Scenario: A space with no file

- **WHEN** the console answers `200` with `read_only` true, no leaf and the reason "this space has no configuration
  file of its own"
- **THEN** the page shows that reason, the file header, and no editor or Apply

#### Scenario: A broken file

- **WHEN** `config_file.reason` names a problem and the answer has sections
- **THEN** the values are shown, the reason is shown, and Apply is disabled

### Requirement: Preview and apply SHALL send the selected space and edit only its file

When a space is selected, preview and apply SHALL send `space` with the edits and the hash, and the page MUST NOT
send `space` for the global scope. A refusal by the console (`422`, `404`, `409`) SHALL be shown as for the global
file, and changing the scope with unsaved edits SHALL ask the person first.

#### Scenario: Apply for a space

- **WHEN** a person applies an edit while `hlibs` is selected
- **THEN** the body of `POST /api/config/apply` holds `"space":"hlibs"`

#### Scenario: The global apply is unchanged

- **WHEN** a person applies an edit in the global scope
- **THEN** the body holds no `space`

#### Scenario: Unsaved edits

- **WHEN** a person changes the scope while the form has unsaved edits
- **THEN** the page asks to keep editing or discard, and does not read the other file until they discard
