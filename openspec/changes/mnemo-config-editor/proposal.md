## Why

The console runs from one YAML configuration file that every space it serves shares: memory graph,
sources, model profiles and their slots, delegates, plasticity and walk tuning, the `console` block,
trace, concurrency, the orchestrator and delivery. Changing a profile's slots, a served space or the
trace mode means editing the file by hand and restarting `mnemo web`. poc-graphos #48 added the safe
write path (`GET /api/config`, `POST /api/config/preview`, `POST /api/config/apply`, CSRF, backup,
atomic write, restart scope); the studio has no view of it (graphos-studio #49: "have visual
configuration edits, globally").

## What Changes

- **A Configuration entry** next to *Runs* and *Deliveries* in the Mnemo page opens the editor in the
  detail area. It reads `GET /api/config` and shows every section of the file, searchable.
- **Field editors by value type**: text, number, true/false, enum (`trace.mode`, `profiles.*.kind`),
  list (one entry per line), raw JSON for anything else, and a check box list for `console.spaces`
  chosen from `GET /api/spaces` (served spaces checked, others offered as *add X to console.spaces*).
  Each leaf shows its default, whether the value comes from the file or the default, and a *Reset to
  default* that sets the default as an explicit edit.
- **Credentials**: a leaf that names a credentials entry shows the entry name and `configured` or
  `missing`, and an edit changes the name only; the page never holds or sends a value.
- **Profiles and delegates** are cards with their slot count and the global `concurrency` cap above
  them.
- **Preview then Apply**: *Preview* posts the edited leaves to `POST /api/config/preview` and shows
  the console's unified diff, validation errors and restart scope; *Apply* needs a clean preview and
  a name, posts the same leaves and `by` to `POST /api/config/apply` with the session's
  `X-CSRF-Token`, and shows the diff and restart scope. The page keeps showing the old values until
  a reload and never says a change is live while a restart is needed.
- **Conflict**: just before an apply the page reads `GET /api/config` again; if it differs from the
  read the page started from, nothing is written and the person is asked to reload.
- **Read-only** (the console answers `503` to an apply) and **not available** (`404` on
  `GET /api/config`) states; an unsaved-change guard when leaving the view or selecting a space.
- `Api.writes` lists the two new routes.

Non-goals: the trace/observability panel (#65) and the per-space editor (#50), which reuse this
page's leaves and plan decoders; adding or removing repeated records (profiles, delegates, sources):
the console's `fields` body can only set a leaf; editing a record whose name holds a dot (the
console addresses leaves by dotted path); editing credential values.

## Impact

New `src/Mnemo/Config.elm` (rules, decoders, bodies, flows) and `src/Mnemo/ConfigView.elm` (view);
small edits to `Api`, `State`, `App`, `RunList`, `Components` (a `checkbox`) and `Tokens` (config
rules); tests and fixtures under `tests/Mnemo/` (`ConfigTest.elm`, `fixtures/console-config/`),
the fixture drift script, README.

Gaps in the console contract that this change works around and does not fix (poc-graphos):
no content hash in `GET /api/config` (hence the re-read before an apply, which leaves a short race
window), no schema or type information (hence the editor kind is inferred), no read-only flag
(hence read-only is learned from a `503`), no way to remove a key or a list item through `fields`.
