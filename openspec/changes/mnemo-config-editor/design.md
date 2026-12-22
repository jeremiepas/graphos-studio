## Context

The console contract (poc-graphos #48, archived `issue-48-mnemo-configuration-editing-foundation`)
answers `GET /api/config` as one member per section; each leaf is `{path, value, default, source}`
and a credentials leaf is `{entry, status}`. `POST /api/config/preview` and `/apply` take
`{"fields": {path: value}}` (or a merge `patch`) and, for apply, `by`. A preview answers
`{yaml, diff, errors, warnings, changed, restart}` with status `200` even when `errors` is not empty;
an apply with errors answers `422 {error, errors}`; an unknown path is `400 {error}`; a missing CSRF
token is `403`; a console without the route is `404`; a console that cannot write is `503`.

## Decisions

1. **Pure rules in `Mnemo.Config`, no request inside.** `update context msg model` returns an
   `Effect` (`Fetch`, `Recheck`, `Send route body`) that `State` turns into `Api` calls, so every flow
   (preview, apply, conflict, refusals) is tested without a console.
2. **Editor kind inferred.** The contract has no schema: the kind comes from the value, else the
   default, plus a table of known enums (`trace.mode`, `profiles.*.kind`) and `console.spaces`. A
   number is sent as an integer when it has no fraction. *Rejected:* a hard-coded schema in the
   studio, which would drift from `config.example.yaml`.
3. **Only edited leaves are sent.** A draft exists only while its text differs from the original, so
   an untouched credentials leaf is never sent back. A draft that does not parse blocks Preview and is
   shown under its field.
4. **Reset to default is an edit, not a deletion.** `fields` cannot remove a key; reset sets the
   default value explicitly (the leaf then reports `source: file`). A leaf with no default offers no
   reset.
5. **Optimistic concurrency without a hash.** `GET /api/config` carries none. The page keeps the
   encoded JSON of its last read and, on Apply, reads again: a difference is `Conflict`, nothing is
   sent. The window between that read and the write is not closed; a server-side hash is the proper
   fix. *Rejected:* trusting the preview's diff, which is computed against the file at preview time.
6. **Read-only is learned, not assumed.** A `503` to an apply that did not write puts the page in
   read-only mode (values shown, Apply disabled, reason shown). A `503` that starts with "the
   configuration was written" is an applied change whose audit record failed, shown as applied.
7. **After an apply the editors lock** and the page says to reload: the values on screen are the
   ones read before, and a restart may be needed. The restart scope is told in words.
8. **Records by marker.** Profiles are grouped by their `kind` key, delegates by `argv`, sources by
   index, so cards can show slots. A record whose name holds a dot is shown read-only because the
   console addresses leaves by dotted path and cannot name it (observed on a live console: `400 not a
   configuration leaf`).
9. **Same name field as other writes** (`model.by`, the heartbeats/orchestrator one), and the
   session's `X-CSRF-Token` like every write.
10. **Room for #65 and #50.** `Config.Section`, `Leaf`, `Plan` and the decoders do not depend on the
    page; a trace panel filters the `trace` section, and a per-space editor passes another path to
    the same flows.

## Risks

- The re-read before an apply leaves a short race window (decision 5).
- The console re-encodes the YAML: comments and layout are lost; the preview's diff shows it and the
  console writes a backup first. The page says so next to the diff.
- Kind inference can mis-type a leaf whose value and default are both null; it then is a text field
  and the console's validation is the guard.
