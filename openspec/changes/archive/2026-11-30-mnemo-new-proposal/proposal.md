## Why

The Mnemo page shows what the runs are doing in a space; it cannot start one. On 2026-11-29, at
`main` `3359769`, the header of `mnemo/evaluation/workflows/mnemo-plan.yaml` is the recipe for a
proposal: `devenv shell`, `mnemo-pin`, `cd mnemo && export MNEMO_CONFIG=…`, an import, then
`mnemo-pinned run mnemo-plan --param change=… --param topic=…`, and the run holds the shell busy
until a `human` step waits. Measured in `graphos-studio`, a proposal of the change `new-proposal-plan`
waited at its `direction` step for hours, started from a shell no one left behind.

- **The page reads, the shell starts.** `mnemo-workbench` lists the runs and draws their graph, and
  its requirement says the page "MUST NOT write anything except the space selection", before
  `mnemo-decisions` and `mnemo-space-workflow` added their writes. A run starts only from a shell, in
  the right directory, with a pinned build, and that shell stays busy.
- **A run is a thread, not a list.** A proposal of mnemo runs through a brainstorm, a person's
  direction, a proposal and a gate that accepts it, each step in its own command. The page shows the
  run's graph and status, but not the thread: a person leaves the page to read `brainstorm.md` and
  `proposal.md` in the worktree and to approve or answer on the console's `/inbox` or on the command
  line.
- **The pieces of a start now exist**, read on 2026-11-29 in the companion poc-graphos change
  `console-start-run` (spec `run-start`, `POST /api/runs` answers `202` with the run and its
  `launch`, `GET /api/workflows` lists the startable workflows with their params): a list of what may
  be started, from where, and one write that starts a run without holding the shell.

**The hypothesis, not a result:** a person who, for the selected space, can start a run from the page
where the runs are and follow it as a thread, decides sooner and leaves the shell freer. The time a
step waits is not measured today; it is recorded in `verification.md`.

## What Changes

- **A New proposal panel.** For the selected space, the page lists the workflows the console may
  start (`GET /api/workflows`: `workflow`, `description`, `params`, `available`, `reason`), each with
  its declared parameters, and lets the person pick one. A workflow that is not available is shown
  with the reason it is not, so the page says before starting what the console would refuse.
- **A picker filled with the prompt.** The chosen workflow's parameters become fields. The page takes
  the prompt as the `idea` of `openspec-release` or the `topic` of `mnemo-plan`, fills the `change`
  parameter with a kebab-case name suggested from the prompt, and lets the person edit the name and
  every field before starting.
- **Start it with one POST.** The page posts `POST /api/runs` with the session's `X-CSRF-Token`, the
  workflow, the parameters and the `by`, and shows the console's answer: `202` with the run and its
  `launch` (`pid`, `log`), or a refusal (`403` without the header, `400` for a bad body or parameter,
  `404` for a workflow that is not startable or not imported, `409` for a live run with the same
  parameters, `503` for a launch that fails).
- **A thread that follows the run.** The page shows the run as a thread of steps, each as it passes.
  It shows the brainstorm and the proposal texts when a step output or a file of the change names
  them. And it shows every question or gate the run waits on — the `mnemo-plan` `direction` question,
  the `accept-proposal` gate — with an inline answer or approve control, posted to the console and
  reusing the answer and approve forms of `mnemo-decisions` when present.
- The page keeps its rules: the design system, the keyboard, a text for every status, and the last
  data kept when a read fails.

Not in this change: the console routes (`GET /api/workflows`, `POST /api/runs`, the questions and
gates) are Mnemo's, in `poc-graphos` (`console-start-run`); the use case that starts a run; who a
person is (the `by` is typed, as on the rest of the page); cancelling a run; the questions of a
workflow that is not `mnemo-plan` or `openspec-release`.

## Capabilities

### New Capabilities

- `mnemo-new-proposal`: the New proposal panel of the Mnemo page — the list of startable workflows,
  the picker, the suggested change name, the prompt and the start with the answer shown; and the
  conversation thread that follows the run — each step as it passes, the brainstorm and proposal
  texts, and the questions and gates with an inline answer or approve control.

### Modified Capabilities

- `mnemo-workbench`: the requirement *The page stays usable when the API fails* listed the space
  selection and the writes of `mnemo-decisions` and `mnemo-space-workflow`. It now lists the writes
  of `mnemo-new-proposal` as well: the start of a run, and the answer or approval of a question or
  gate.

## Impact

- **Code**: `src/Mnemo/**` (a module for the New proposal panel and its start; a module for the
  conversation thread, the step outputs and the question/gate controls; `Api.elm`, `Decode.elm` and
  `App.elm` gain the workflows read, the start, the thread and the answers), `tests/Mnemo/**`
  (fixtures copied byte for byte from `poc-graphos` origin/main `mnemo/test/fixtures/console-api`
  once `console-start-run` is merged), `README.md` (the panel, the thread and what it writes). No new
  Elm dependency is expected; task 2.1 confirms it.
- **Depends on `console-start-run` in `poc-graphos`** for `GET /api/workflows`, `POST /api/runs` and
  their `console-api` fixtures, and, for the question and gate answers, on `mnemo-decisions` for the
  answer and approve forms when they are present. The page is built and tested against those fixtures;
  its live check waits for them to be merged and for the Mnemo pin of the dev stack to move.
- **Security.** A start can launch a run that merges; an answer or an approval can change the run's
  direction or accept its proposal. The page uses the console's own origin, session cookie and write
  header, sends no credential, and never shows a start, an answer or an approval as done before the
  console said so.
- No new store, port or origin. The graph Studio is not changed.
