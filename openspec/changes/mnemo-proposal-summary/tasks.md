# Tasks

Each task writes its checks before its code. Every build and test runs through `devenv shell`.
No test reaches a console: the answers come from the fixtures. Decision numbers refer to
`design.md`; requirement and scenario names are those of `mnemo-proposal-summary`. Each task ends
with `devenv tasks run studio:ci` green. The graph Studio is not changed.

## 1. The fixture and the baseline

- [x] 1.1 Record what `poc-graphos` `origin/main` `mnemo/test/fixtures/console-api/` holds for
  `/api/runs/<run>/proposal`, and whether it exists there (read-only step, from the source at the
  pin).
- [x] 1.2 Hold the decoder test of `/api/runs/<run>/proposal` (a proposal shown, a `404` that shows
  nothing, an answer that does not decode that shows the error, the read-only rule) with no fixture
  yet, so it fails until the fixture is in. Make 1.1 pass by recording it.

## 2. The decoder and the read

- [x] 2.1 Checks first, on pure functions: a full proposal decodes to its summary, Why, What
  Changes, new capabilities, modified capabilities, task counts and source path; a body missing the
  summary or the changes fails the decoder; a renamed field fails it.
- [x] 2.2 Add the proposal types and decoder to `src/Mnemo/Decode.elm` and the read of
  `/api/runs/<run>/proposal` to `src/Mnemo/Api.elm`; make 2.1 pass.

## 3. The proposal section in the run view

- [x] 3.1 Checks first, on the view: the summary, the Why, the What Changes, each new and modified
  capability, the task counts (done, open) and the source path are shown for a proposal; a run
  selected again shows its own proposal (scenario *A second capability does not hide the first*).
- [x] 3.2 Add the section to `src/Mnemo/App.elm`, read once for the selected run (decision 2), and
  show it beside the graph of the run; make 3.1 pass.

## 4. No proposal and error states

- [x] 4.1 Checks first, on the update: a `404` of `/api/runs/<run>/proposal` shows no section and no
  error (scenario *A run that works on no proposal*), and an answer that does not decode shows the
  console's error without a partial section (scenario *An answer that does not decode*).
- [x] 4.2 Add the three states to the model of the section (decision 3), and make 4.1 pass.

## 5. The section at an accept-proposal gate

- [x] 5.1 Checks first, on the update: a run that waits at an accept-proposal gate shows its
  proposal section at the gate (scenario *A run that waits at an accept-proposal gate*), and a run
  that waits at another gate shows none (scenario *A run that waits at another gate*).
- [x] 5.2 Show the section at an accept-proposal gate, reusing the view of the run view; make 5.1
  pass.

## 6. Read-only and refresh

- [x] 6.1 Checks first: the scenario *No request but a read* (every request is a `GET` of the
  proposal route, none writes) and the scenario *A later read of the same run fails* (the last
  proposal stays, marked for retry).
- [x] 6.2 Keep the last proposal of the selected run in the model, refresh it while the section is
  open at the interval `/api/session.poll` names (decision 2), and make 6.1 pass.

## 7. Design system and keyboard

- [x] 7.1 Checks first: the scenarios *Keyboard* (every part of the section is reachable by
  keyboard) and *A colour literal* (a colour literal fails the token lint).
- [x] 7.2 Use the components of `Studio.DesignSystem` for the section; make 7.1 pass.

## 8. The byte-for-byte fixture and the live check

- [x] 8.1 After `run-proposal-summary` is merged in `poc-graphos`: copy the fixture of
  `/api/runs/<run>/proposal` from
  `poc-graphos` `origin/main` `mnemo/test/fixtures/console-api` into `tests/Mnemo/fixtures/`, and
  re-run the decoder tests until they pass on the real fixture.
- [x] 8.2 Record in `verification.md` each difference of shape found between the held test and the
  real fixture and the decoder change it needed, and that the live check of the section passes
  against it.

## 9. Docs and lint

- [x] 9.1 Checks first: a grep of `README.md` for the proposal section (none before the edit).
- [x] 9.2 The README: the section, where it is shown, what it reads, and what it never writes.
- [x] 9.3 `elm-review` and the CI build of the Mnemo entry pass.
