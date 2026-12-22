## 1. Fixtures from mnemo

- [x] 1.1 Copy byte for byte from `poc-graphos` `origin/main:mnemo/test/fixtures/console-api/` (with
  `git -C ~/Documents/perso/poc-graphos fetch` then `git show origin/main:<path>`, never the files of a
  checkout, which may be on another branch) `runs.json` (runs with `process`), `run-held.json` (a run held with its record), the step-run
  fixture with a log, the four control answers and one `409`
  refusal into `tests/Mnemo/fixtures/console-api/`, and remove `tests/Mnemo/fixtures/provisional/rerun-run/`.
  Verify: `jq . file` on each, and the source commit noted in the test that reads it.
- [x] 1.2 Add `DecoderTest` cases for `process` (held with a record, held without, not held, absent),
  the log (cut, pruned, none), the run answer with and without
  `launch`, and the refusal. Verify: they fail before 2.x.

## 2. Decoders and requests

- [x] 2.1 Decode the run's optional `process` (`held`, and `pid`, `host`, `since`, `what` when
  present), `log`/`log_pruned`, `output` and `reason` of the step run, the control answer
  (`launch` optional) and the refusal in `Decode.elm`. Verify: 1.2 passes.
- [ ] 2.2 Add the four POSTs to `Api.elm` with the CSRF header and a JSON body holding `by`, and point
  the run rerun of `mnemo-space-workflow` at `/api/runs/<run>/rerun`. Verify: `elm make
  src/Mnemo/Main.elm` compiles; an `AppTest` case checks the request of each control.

## 3. The node panel

- [x] 3.1 Show output, reason and the log (decision 5) in the node panel, with the pruned and none
  cases. Verify: `AppTest` cases for the three scenarios of *The node panel shows what the step run did*.
- [x] 3.2 Add *Rerun from here* with the reopened steps computed from the graph and a confirmation
  (decision 1). Verify: `AppTest` cases for *Rerun a passed node* and *A running node*.

## 4. The run controls

- [ ] 4.0 Show the run's process in the run header and the run's row (the three scenarios of *The
  run shows its process*), with `since` in local time and its age. Verify: `AppTest` cases for the three
  scenarios.

- [ ] 4.1 Add the pure `controlsFor` (decision 4) and its unit tests over every status and
  `stopped_by`. Verify: the three scenarios of *The run offers the controls its status allows*.
- [ ] 4.2 Wire Pause, Resume, Rerun last failure and Stop (confirmation and reason) in the run
  header, the session name (decision 2), one pending control per run (decision 3), and the answers
  (`200`, `409`, `401`, `403`, `400`). Verify: `AppTest` cases for the two scenarios of *A control
  shows what the console recorded*.

## 5. Gates

- [ ] 5.1 Run `elm-test`, `elm-review`, both `elm make --optimize` builds and the token lint.
  Verify: all pass.
- [ ] 5.2 Against a console built from mnemo `main` with both changes, open the Mnemo page: read a
  failed node's log, rerun a passed node, pause and resume a run. Verify: each shows the console's
  answer and the next poll shows the new status.

## Status on main (2026-12-22)

Ticked from main: 1.1 and 1.2 (the console fixtures `run-held.json`, `control-cancel.json`,
`control-resume.json`, `control-rerun.json` are in `tests/Mnemo/fixtures/` and copied in
`tests/Mnemo/Fixtures.elm`; `provisional/rerun-run/` is still present, see below); 2.1 (`Decode.elm`
decodes `process.held`, `log`, `logPruned`, `output`, the control answer and refusal); 3.1 (output, reason
and log in the node panel, `tests/Mnemo/RunControlTest.elm`); 3.2 (Rerun step with confirmation, in
`mnemo-step-run-actions`, #25).

Not implemented or different, so this change is not archived:

- 2.2: only `rerun`, `cancel` and `resume` POSTs exist (`RunControl.controlRoute`); there is no Pause.
- 4.0: the run header shows no process line; held runs are in a "Held runs" table of the run list
  (`RunList.viewHeldRow`: pid, host, since, what), not on the run's own row or header.
- 4.1 and 4.2: no `controlsFor`, no Pause; the run controls are Stop (cancel) and Run (resume) in the
  node view's action rail (`Mnemo.NodeActions`) and Put back in queue in the run header.
- 5.1 and 5.2: the gates and the live check against a console built from mnemo `main` were not recorded.
- `tests/Mnemo/fixtures/provisional/rerun-run/` was to be removed by 1.1 and still exists.
