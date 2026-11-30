## Context

See `proposal.md`, Why. What shapes the design:

- **The page that exists.** The Mnemo page is one Elm entry (`src/Mnemo/Main.elm`, built to
  `public/mnemo/`), with `Api.elm` (reads, and the writes of `mnemo-decisions`, `mnemo-space-workflow`
  and the space selection, all with the session's `X-CSRF-Token`), `Decode.elm`, `App.elm` (the model
  and the messages), and tests against fixtures in `tests/Mnemo/fixtures/`. It polls at the interval
  the session names. `mnemo-workbench` lists the runs, reads `/api/runs/<run>` per selected run, and
  says the page writes nothing except the space selection (before the other changes added their
  writes).
- **What the companion change adds**, read on 2026-11-29 in `poc-graphos`
  (`console-start-run`, spec `run-start`): `GET /api/workflows` answers, for the session's space and
  in configuration order, one object per `console.startable` entry — `workflow`, `description`
  (null when none), `params` (the declared parameters of the imported workflow), `available` and
  `reason` — with a `digest`; and `POST /api/runs` takes the session's `X-CSRF-Token` and a body
  `{"workflow", "params", "by"}`, answers `202` with the run object of `GET /api/runs/<run>` and
  `launch` (`{pid, log}`), and `403`, `400`, `404`, `409`, `503` for its refusals. The suite writes
  these, and the refusals, to files under `mnemo/test/fixtures/console-api/` (`workflows.json`, the
  `202` answer and one file per refusal).
- **What a mnemo-plan run waits on**, read on 2026-11-29 in `mnemo-plan.yaml`: its `direction` step
  is a `human` executor that asks a question with an answer schema `{direction: string}`; the
  `proposal` step writes `openspec/changes/<change>/proposal.md`. The gate that accepts a proposal is
  a `human` approval of the same kind the console serves as an inbox item.
- **What `mnemo-decisions` already has**, in this change: the answer form drawn from an answer schema
  and the approve form, each posted to a console write route with the session's header, and the
  "never says more than the console said" model. This change reuses both when the `mnemo-decisions`
  capability is present.
- **The rules the page must not weaken**: the design system, the keyboard, a text for every status,
  the stale/error-and-retry notice, and the "never says more than the console said" rule.

## Goals / Non-Goals

**Goals:**

- For the selected space, the page lists the workflows the console may start, lets a person pick one,
  fills the prompt and a suggested change name, and starts the run from the page where the runs are.
- The page follows the new run as a thread, shows the brainstorm and the proposal texts when a step
  output or a file of the change names them, and shows every question and gate with an inline answer
  or approve control.
- The answers reuse the answer and approve forms of `mnemo-decisions` when they are present.

**Non-Goals:**

- Any change of Mnemo: its API, its use cases, the rule of who may start or decide.
- The console routes and the use case that starts a run (`console-start-run`, in `poc-graphos`).
- Who a person is: the `by` is typed, as on the rest of the page.
- Editing a brainstorm, a proposal or a file from the page; a start is a post, not an edit.
- Cancelling or resuming the run from the thread.
- The questions of a workflow that is not `mnemo-plan` or `openspec-release` (the page answers any
  gate the console serves, but this change is specified and tested for those two).

## Decisions

### 1. A view of the Mnemo entry, not a third entry

The New proposal panel and the conversation thread are a view of `src/Mnemo/Main.elm`, next to the
runs: the same session, the same poll, the same space selection, and the same CSRF header. A person
starts a run and answers a gate where the runs are, without a page load and without a second session.

| Alternative | Why not |
|---|---|
| A third entry (`public/new-proposal/`) | A second copy of the session and space handling, and a `401` on the panel a different message than on the runs. |
| A tab inside the run graph | The panel must list the workflows of the space, not of one run, and the thread follows the run the person selects, not only the one opened. |

### 2. The start reads the console's contract, not its command

The panel reads `GET /api/workflows` and starts with `POST /api/runs`, the two routes of
`console-start-run`, with the session's `X-CSRF-Token` and the JSON body it answers. The page never
runs `mnemo run`; the console queues and launches detached. So a start is accepted at once (`202`),
the run is stored with `queued_by`, and the page shows the run object and the `launch` (`pid`, `log`).

| Alternative | Why not |
|---|---|
| A shell command from the page | The page has no shell, and a run holds the shell until a gate waits. |
| Start from `mnemo run --resume` | No run exists yet; the console must queue it first. |

### 3. The prompt is the idea or the topic; the name is suggested

The chosen workflow's parameters become fields. The page fills the `idea` parameter with the prompt
for `openspec-release`, the `topic` parameter with the prompt for `mnemo-plan`, the `change`
parameter with a kebab-case name suggested from the prompt, and leaves any other parameter empty. The
suggested name is a pure function of the prompt (lower-case, single hyphens, no leading or trailing or
double hyphen), corrected to the nearest valid name, and editable before the start is posted.

| Alternative | Why not |
|---|---|
| Ask the person to type the name | The prompt gives a good name for free; asking duplicates a field the prompt already fills. |
| Suggest no name | A change needs a name before it starts, and a suggestion keeps the panel one prompt away from the start. |

### 4. The thread comes from the run the page already polls

The thread is the steps of the selected run, in the order of the workflow, each marked with its
status as it passes. The page reads it from `/api/runs/<run>`, already polled for the selected run,
and refreshes it at the poll interval. A step that reaches a human gate is marked as waiting. The
page fetches a run's thread when the run is selected in the panel, not every run at every poll.

The run's board carries no gate, question or answer schema (measured on 2026-11-30 in
`poc-graphos` `console-start-run-s1`, `Console.hs:672`): the waiting question and its schema are on
`GET /api/inbox`. The thread therefore joins the steps of the selected run with the inbox items whose
`run` is that run; the inbox is read on the same poll, and its items are kept only for the run the
person follows. The write routes are the console's own `/inbox/<step-run>/answer` and
`/inbox/<step-run>/approve`, as its own forms post them.

| Alternative | Why not |
|---|---|
| A history route per step | The step runs are on the run the page already reads; a second route repeats it. |
| Poll every run's thread | N threads per poll, and no way to say which run the person is following. |

### 5. The texts come from a step output or a file the output names

The thread shows the brainstorm and the proposal texts when a step output names a file of the change
(for example `brainstorm.md` and `proposal.md` of the worktree) or names the text itself. The page
reads the file as the console wrote it, with its path, and shows it read-only. Until an output names
it, the thread says the text is not written yet. The page never edits a file or a step output.

| Alternative | Why not |
|---|---|
| Read the worktree from the page | The page has no worktree; the files live in the run's directory, read from the console. |
| Edit a file from the page | Editing is a write of the change, an out-of-scope write; a start and an answer are enough. |

### 6. The question and gate controls reuse `mnemo-decisions` when present

A question in the thread is answered with a form drawn from the answer schema, and an approval with an
approve control. When the `mnemo-decisions` capability is present, the page reuses its answer and
approve forms; when it is not, the page provides its own, of the same shape. Both post to the console's
own write route with the session's header. The page shows an item answered or approved only after the
console answered `200`, and on `409`, `422`, `401` shows what the console said.

| Alternative | Why not |
|---|---|
| A third set of forms | A second answer form would disagree with `mnemo-decisions` on the same gate, and duplicates it. |
| Answer a gate from the run list only | The gate waits in the thread; the control is beside the question it answers. |

### 7. A start, an answer and an approval are never optimistic

The model keeps, per control, one of: waiting, sending, started or answered or approved (with what the
console recorded), refused (with the console's decision or message), failed (no answer). The view
changes only when the answer arrives. Each control is disabled while sending, so one click sends one
write. A start that is refused leaves the panel with the prompt and the suggested name, so a person can
start again.

| Alternative | Why not |
|---|---|
| Mark the start as done at the click | A start can merge a proposal; showing it done before the console said so is the one confusion this view must not create. |
| Optimistic text load | A text read from a wrong or absent file would lie about the run. |

### 8. The fixtures are copied byte for byte once `console-start-run` is merged

The decoders are tested against files in `tests/Mnemo/fixtures/`: `workflows.json`, the `202` answer,
one file per refusal, and the answer of each question and gate write. They are copied byte for byte
from `poc-graphos` origin/main `mnemo/test/fixtures/console-api/` once `console-start-run` is merged,
so the page never takes a hand-written shape for a measured one. Before that merge the task copies
them and marks them, and a new step of `studio:ci` prints the name of every copied file. (The existing
fixture-drift check is not changed.)

| Alternative | Why not |
|---|---|
| Wait for the API before proposing the view | `mnemo-workbench` and `mnemo-decisions` were built the same way, against fixtures of unapplied changes; the wait would only move the work. |
| Write the fixtures here without a mark | A decoder that passes its test and fails on the real console is the cost of that. |

### 9. The name lives in the page

The `by` is a field of the model: typed once, used for every start, answer and approval while the page
is open, gone at a reload. It is not carried in the browser's storage, so a shared browser cannot sign
the next person's start or answer.

| Alternative | Why not |
|---|---|
| Keep it in the browser's storage | `mnemo-workbench` stores nothing outside the console session; a name kept in a shared browser would sign the next person. |
| Take it from the session | The console's session has no person; adding one is an identity, a non-goal. |

## Risks / Trade-offs

- [The companion change is never applied] → Groups 1 to 7 are built and tested on fixtures; the live
  check (group 10) says it is blocked. The panel hides the picker when `GET /api/workflows` answers
  `404`, and says that the console does not list startable workflows yet.
- [The real shapes differ from the copied fixtures] → The copied folder is printed by the CI, and the
  live check re-copies the files before it runs and checks that the copy is up to date.
- [A start merges a proposal by mistake] → The page asks for the `by` and sends one write per click;
  it adds no confirmation dialog, because the console has none and a second click protects nobody who
  clicks fast. The thread shows who started and when.
- [The thread shows a text that is not written yet] → The thread says so until a step output names the
  file, and reads the file as the console wrote it.
- [A gate waits in a thread the page does not follow] → The thread shows the gate only for the run the
  person selected; a gate of another run stays on the console.
- [Two people start the same proposal at once] → The console refuses the second with `409` naming the
  first run; the page shows it.
- [A long output breaks the layout] → Texts are shown as the console cut them; the thread wraps and
  scrolls, and adds no cut of its own.

## Migration Plan

The view is additive. It is merged with its tests; the Mnemo pin of the dev stack moves when
`console-start-run` is applied in `poc-graphos`, and the live check of group 10 runs then. Until then
the built page meets a console without `GET /api/workflows` and hides the picker. Rollback is a revert
of the merge: the page writes nothing the console does not record itself.

## Open Questions

- Should the panel also show a link to the pull request the change is in? The thread shows the proposal
  file; a link needs the workflow to put it in a step output.
- Should the thread offer the resume that the console's inbox offers after a gate? Left out here; it is
  a second write of the run, and `mnemo-decisions` covers it on the decisions view.
