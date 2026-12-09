# Tasks

Each group writes its checks before its code. Every build and test runs through `devenv shell`;
no test reaches a console. Each group ends with `devenv tasks run studio:ci` green.

## 1. The name

- [x] 1.1 Checks first: the four scenarios of *A run has a readable name* on `Format.runName`, and a
  run fixture with and without `params` (a copy of `runs.json` with one `params`, under
  `tests/Mnemo/fixtures/provisional/`). Then the optional `params` in `Decode.elm` and `runName`;
  make them pass.

## 2. Where it is shown

- [x] 2.1 Checks first: the scenarios of *The name is shown wherever a run is named* in the list,
  the graph header, the thread and the decisions, and the filter. Then the views; make them pass.
- [x] 2.2 Checks first: the scenario of *The run links to its pull request* and a run with no such
  step run. Then the link; make them pass.

## 3. Documentation

- [x] 3.1 The README: how a run is named, and that `openspec-release` runs keep their short form in
  the list until the console serves `params`.
- [ ] 3.2 Needs a person: on the live console, read the list and the selected run, and record the
  names shown in `verification.md`. The pinned console serves no `params`, so the live read is
  deferred to the pin move that adds them; `verification.md` records why.
