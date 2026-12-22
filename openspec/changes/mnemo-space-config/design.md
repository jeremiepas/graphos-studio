## Context

The editor of `mnemo-config-editor-v2` edits one file, the console's. Console API v4 adds `?space=S` to the read and a
`space` member to preview and apply, and a `config_file` member on the read. Read on poc-graphos origin/main 8cf9cce.

## Decisions

### 1. The scope lives in the editor's model

`Mnemo.Config.Model` gets `scope : Maybe String` (`Nothing` is the console's global file) and `file : Maybe SpaceFile`
(the `config_file` of the last read). The scope is not reset by a reload, so the choice is kept for the session in
memory and nowhere else.

### 2. The body names the space; the console decides

`previewBody` and `applyBody` add `space` when the scope is a space. The studio never resolves a path and never falls
back to the global file: a scope the console refuses (`422`) is shown with the console's message.

### 3. A read answers the scope that asked

A read whose `config_file` does not name the current scope (a late answer after a switch) is ignored, so the values
shown always belong to the file named in the header and to the scope the next write sends.

### 4. An unmapped space is a read, not a failure

The console answers `200` with `read_only` and a reason; the page shows the header and the reason and no editor. A
`404` for a space is a load failure naming the space, not "the console offers no editing".

## Risks / Trade-offs

- The switch lists the served spaces of the session (and `GET /api/spaces` when read); a space the console does not
  serve offers no scope.
- Machine-wide sections of a space's file are editable in that file: the console's own file is flagged `own` and the
  page links to the global view for it.
