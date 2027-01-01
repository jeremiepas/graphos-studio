# graphos-studio

Frontend of Graphos, split out of the Haskell monorepo (openspec change
`split-graphos-studio` in the Graphos repo). Three deliverables live here:

- **Graphos Studio** — a standalone Elm workbench for Graphos graphs (spec:
  `elm-graph-studio` in the Graphos repo). Load a `graph.json` (drag-and-drop,
  offline) or connect to `graphos serve`; navigate (LOD overview → community →
  node, deep links, browser Back/Forward, breadcrumb, Escape), edit nodes and
  edges with undo/redo, define Obsidian-style query+color groups, and extract
  subgraphs to the `json-graph-web-view` canonical shape (drop the download into
  `graphos-out/views/` and the views catalog serves it).
- **HTML viewer assets** — `viewer.js`, `viewer.css` and the vendored
  vis-network renderer, served at runtime by `graphos serve` from the bundle
  built here (no longer embedded into the Haskell binary at compile time).
  The viewer reads the payload inlined in `graph.html`; a remote-mode
  document (above Graphos' embed threshold) is booted from `graphos serve`'s
  `GET /api/payload` instead.
- **`openspec-view` package** — the `graphos view` backend (OpenSpec change
  list, artifact view, spec diff, state dashboard) as a standalone `base`-only
  Haskell package, `openspec-view/openspec-view.cabal`. It reads an
  `openspec/` workspace; the `graphos` executable depends on it as a normal
  package instead of an in-repo sub-library.

The only boundary with the Haskell repo is the `graph-json-contract` shape and
the `graphos serve` slice/query API; both are consumed unchanged.

## Dev stack

`devenv up` starts the studio, the Graphos query API and the mnemo console from
the artifacts pinned in `dev-stack/pins.json`:

```bash
direnv allow                       # or: devenv shell
devenv tasks run dev-stack:check   # preflight: pins, cache, config, graph, ports
devenv up                          # Ctrl-C stops it
```

| Service | Address |
|---|---|
| Studio | <http://127.0.0.1:8090/> |
| Graphos | <http://127.0.0.1:8080/graph.json> · query API `/api/query` |
| mnemo console | <http://127.0.0.1:7482/> (open the tokenised URL the log prints) |

The Graphos v0.3.0 release serves `/graph.json` and `/api/query`; it has no
slice API (`/api/slice/overview`, Graphos #328), so the studio connects in its
legacy mode. A `graphos serve` built from Graphos `main` since #328 boots the
studio in remote mode (see "Data sources"). The
studio's default origin is `http://localhost:8080`; on a host where the browser
does not fall back from `::1`, use `http://127.0.0.1:8080`. For a background
run use `devenv processes start`, and `devenv processes down` to stop it.

### Pins and cache

`dev-stack/pins.json` is the single record of what runs:

- **graphos**: GitHub release `v0.3.0`, asset `graphos-linux-x86_64`, verified
  against the published `.sha256`.
- **mnemo**: source pin `jeremiepas/poc-graphos` at
  `dad4ec26569dc9f359652a58214d8c5c9301d61a` (mnemo `dad4ec2`, console API v6: `library_proposals` on `/api/approvals` and the library-proposal routes (`library-refactor-proposals`, #141); v5 added the `abandoned` run with its interrupted attempts and `orchestrator.abandoned_grace_seconds` (`run-abandoned`, #139); v4 added `GET /api/config?space=S` and `space` on preview and apply (`console-space-config`, #133); v3 added `evidence_checks` and `changes` on the
  step run (`evidence-grouping`, #130), `issue_proposals` on `/api/approvals` and the issue-proposal routes
  (`issue-proposals`, #131); the versioned console API fixtures and manifest are those of `console-api-fixtures`, #129), built once from `mnemo/` with the
  shell's GHC, then verified against a recorded sidecar hash.

`dev-stack/console-api-manifest.json` is a byte copy of poc-graphos
`mnemo/test/fixtures/console-api/manifest.json` at that revision (its `api_version` and the sha256 of every
published fixture). `.scripts/fixture-drift-check.sh` checks each studio copy in `tests/Mnemo/fixtures/` of
a published file against it, and the copy against `git show <pin>:...` when a poc-graphos checkout is at hand
(`POC_GRAPHOS_DIR` or a sibling). poc-graphos is private and has no release tarball yet, so CI reads the recorded
copy. When you bump the pin, copy the manifest again, refresh the copies that changed and move
`Mnemo.Decode.expectedApiVersion` with the manifest's `api_version`: the check fails until all three agree.
The Mnemo page shows a muted "console API vN, the studio expects vM" when `GET /api/session` says another version.

Bump a pin by editing `dev-stack/pins.json` and running
`devenv tasks run dev-stack:fetch`. An already verified artifact is reused and
never downloaded or rebuilt again. The cache lives in `.devenv/dev-stack/`
(gitignored, removed by `devenv clean`) and is laid out per version, so a pin
change coexists with the previous artifact. A SHA-256 mismatch removes the
artifact and fails closed: the service does not start.

### Configuration

| Variable | Default | Used by |
|---|---|---|
| `GRAPHOS_CONFIG` | `$HOME/.config/graphos/graphos.yaml` | graph building only |
| `MNEMO_CONFIG` | `$HOME/.config/mnemo/graphos-studio.yaml` | `mnemo up`, `mnemo web` |

Both are exported in the dev shell and resolved again by the service wrappers,
so an exported value wins and the repository does not need editing.
`graphos serve` takes flags, not a configuration file: the stack passes
`--graph`, `--dir`, `--port` and `--host` and documents that `GRAPHOS_CONFIG`
is the graph builder's configuration. The mnemo path is passed explicitly to
`mnemo up` and `mnemo web`, and must exist.

### Graph

`GRAPHOS_GRAPH` wins; otherwise `graphos-out/graph.json` when it exists; then
`tests/fixtures/graph.json`, so a clean checkout still starts connected. The
selected graph is published as `/graph.json`. The checked-in contract fixture
uses numeric `community_aggregates` ids and only the contract fields, which the
pinned server cannot decode, so that section is dropped from the published copy;
the studio synthesizes aggregates from node community ids. When no graph
exists, the Graphos process exits with a message naming `GRAPHOS_GRAPH` and both
candidate paths.

### Without the stack

The individual commands remain available:

```bash
# devenv provides elm 0.19.2, elm-test, elm-format, elm-review:
elm make src/Main.elm --optimize --output=public/studio.js
elm-test
elm-format --validate --elm-version=0.19 src tests   # CI gate; `--yes` instead of `--validate` rewrites
git config blame.ignoreRevsFile .git-blame-ignore-revs   # once: blame skips the formatting commit
python3 -m http.server --bind 127.0.0.1 -d public 8090   # → http://127.0.0.1:8090
```

`devenv` tasks mirror CI: `devenv tasks run studio:ci` (both Elm entries,
tests, `elm-review`, `elm-format --validate`, fixture drift, the Mnemo entry check, the tweak lane
checks and token lint). The Haskell package tests with
`devenv tasks run openspec-view:test` (or `cd openspec-view && cabal test`).

### Build on save

```bash
devenv shell -- studio-watch   # Ctrl-C stops it
```

It builds `public/studio.js` and `public/mnemo/mnemo.js` once, then again each
time a file under `src/` or `elm.json` changes, and prints one line per bundle.
The builds are not optimized: refresh the browser to see them. A compile error
prints the compiler's output and leaves the last good bundle in place.
`studio-watch` starts no server and is not part of `devenv up`, which still
builds once, optimized, and refuses to serve on a compile error.

## Changing the frontend: a tweak or an OpenSpec change

Two mnemo workflows change this repository (space `graphos-studio`, run from
the checkout inside `devenv shell`):

| | `studio-tweak` | `openspec-release` |
|---|---|---|
| For | a small improvement asked in one sentence | everything else |
| Before any code | nothing | the four OpenSpec artifacts, accepted by a person |
| Review | the gate, then a person who looks at the page | an agent, the gate, then a person |
| Approvals | one | two |
| At the merge | a squash merge | a squash merge, a version, a tag, a GitHub release |

A change is a tweak when `scripts/mnemo/studio-tweak.sh scope` says so:

- every changed file is under `src/`, `tests/` or `public/`, or is `README.md`;
- none is under `tests/fixtures/`, `tests/Mnemo/fixtures/` or `public/vendor/`;
- at most 8 files and 300 added and removed lines (`STUDIO_TWEAK_MAX_FILES`,
  `STUDIO_TWEAK_MAX_LINES` raise them for one run).

So a tweak never changes how the repository is built, checked or released
(`elm.json`, `devenv.*`, `.github/`, `.mnemo/`, `scripts/`, `openspec/`), nor a
fixture copied from another repository. A change outside the rule is refused
with the reason; use `openspec-release` for it.

### A tweak, from one sentence to the merge

```bash
export MNEMO_CONFIG=$HOME/.config/mnemo/graphos-studio.yaml
mnemo workflow import .mnemo/workflows/studio-tweak.yaml      # once

mnemo run studio-tweak --param name=run-list-spacing \
  --param idea='more air between the rows of the run list'
# exit 3 at `approve`: the pull request is open, the gate passed.

scripts/mnemo/studio-tweak.sh preview run-list-spacing        # look at the page
mnemo approve RUN approve --by NAME && mnemo run --resume RUN  # squash merge, cleanup
```

The steps: `context`, `prepare`, `worktree` (on `tweak/<name>`, from
`origin/main`), `develop` (an agent, 1,800 seconds, two attempts), `pr`,
`gate`, `approve`, `merge`, `cleanup`. The gate is mechanical: the worktree is
clean and pushed, the commits are conventional, the change is within the rule,
the local CI passes (the commands of `studio:ci`) and the checks of GitHub
passed. No agent reviews a tweak: the person who approves is its review, and
approving merges into `main`.

`preview <name> [port]` builds the tweak's worktree and serves its `public/`
on <http://127.0.0.1:8092/> for the graph Studio. The Mnemo page needs the
console's API on its own origin, so `preview` prints the `mnemo web` command
that serves the worktree's `public/mnemo` on another port, and leaves starting
it to you.

One tweak at a time per checkout. A tweak keeps its own state
(`.git/mnemo/studio-tweak.state`), so it runs while an `openspec-release` run
of the same checkout is in progress. `scripts/mnemo/studio-tweak.sh cleanup
<name>` removes a tweak that was abandoned.

The development step uses its own delegate target, `studio-tweak-agent`; see
"Delegates of the space" below.

### Delegates of the space

The agent steps run `opencode` through two delegate targets of the space
configuration (`~/.config/mnemo/graphos-studio.yaml`, under `delegates:`):
`studio-agent` (the `proposal`, `develop` and `review` steps of
`openspec-release`) and `studio-tweak-agent` (the `develop` step of
`studio-tweak`). No wrapper script is involved:

```yaml
delegates:
  studio-agent:
    argv: [opencode, run, --auto, --format, json, --model, litellm/ollama-cloud/deepseek-v4.1-flash]
    answer_from: assistant_text
    slots_dir: /tmp/opencode-run-slots
    slots: 4          # the slot dir is shared with the other spaces
    timeout_seconds: 7200

  studio-tweak-agent:
    argv: [opencode, run, --auto, --format, json, --model, litellm/ollama-cloud/deepseek-v4.1-flash]
    answer_from: assistant_text
    slots_dir: /tmp/opencode-run-slots
    slots: 1
    timeout_seconds: 1800
```

- `--format json` makes opencode print one JSON event per line. The console
  decodes them into the turns of the node chat, live while the step runs.
- `answer_from: assistant_text` reads the step's answer (`head` and `summary`,
  or `status` and `reviewed`) from the last JSON object in the text of the
  assistant's turns, instead of from the whole standard output.
- `cwd: "${worktree.worktree}"` is set on the steps themselves, in the workflow
  files (`develop` and `review` of `openspec-release`, `develop` of
  `studio-tweak`). mnemo starts the agent in the directory that the `worktree`
  step of the same run answered, so a tweak and a release run in `develop` at
  the same time each work in their own worktree. The `proposal` step has no
  `cwd`: it runs in the checkout. `mnemo workflow import` refuses a `cwd` on a
  step that is not a `command` or `delegate`, and a placeholder that names no
  parameter or step.
- To change the model, edit the value after `--model` in both entries (a
  `provider/model` name that `opencode models` lists). The next delegate step
  reads the configuration; nothing else needs a restart. There is no
  `MNEMO_STUDIO_MODEL` any more.

The workflows need a mnemo built from the pin (`dev-stack/pins.json`, revision
`33029fd` or later, `0e01b5a` today): an older build refuses `cwd` at import.

#### Migrating an existing space

Do this in order, when no run of the space is in a `develop` or `review` step
(a run that waits at `accept-proposal`, `approve` or `approve-merge` is fine;
check on the Mnemo page):

1. Install mnemo from the pin: `devenv tasks run dev-stack:fetch` in the
   checkout, then put the built `mnemo` where your `mnemo` and
   `mnemo-graphos-studio` wrappers find it.
2. In `~/.config/mnemo/graphos-studio.yaml`, replace the `studio-agent` and
   `studio-tweak-agent` entries by the two above (they ran a wrapper
   script of this repository, which no longer exists).
3. Re-import both workflows: `mnemo workflow import
   .mnemo/workflows/openspec-release.yaml` and `mnemo workflow import
   .mnemo/workflows/studio-tweak.yaml`.

A run started before the switch keeps the definition it was imported with: let
it finish or start it again.

### Releasing what was merged without a version

A tweak makes no release. The next `openspec-release` merge releases it with
the rest, or, when there is none:

```bash
mnemo workflow import .mnemo/workflows/studio-release.yaml    # once
mnemo run studio-release
# `pending` lists the pull requests merged since the latest `v*` tag
# (it fails with "nothing to release" when there is none); exit 3 at `approve`.
mnemo approve RUN approve --by NAME && mnemo run --resume RUN
```

It bumps the version of `openspec-view` to the next patch version through a
pull request titled `release: v<version>`, tags `main` and creates the GitHub
release with generated notes.

## Release artifacts

A `v*` tag (and a manual `workflow_dispatch`) runs `.github/workflows/release-bundles.yml`, which builds both bundles
with the pinned Elm and packages them with `.scripts/package-bundles.sh`:

- `studio-<tag>.tar.gz`: `public/studio.js`, `public/index.html`, `public/ports.js`, `public/vendor/`,
  `public/mnemo/{mnemo.js,index.html,boot.js}`, `assets/`, a `manifest.json` (version, commit, nixpkgs rev, Elm
  version, build time, file hashes) and a `SHA256SUMS` of every file inside.
- `manifest.json` and `SHA256SUMS` (tarball and manifest) next to it.

For a tag they are attached to the GitHub release of that tag (the release is created by the mnemo release
workflows; the job waits for it and never creates one). A dispatch only uploads the workflow artifact
`studio-bundles` (30 days). Both carry a build provenance attestation:

```bash
gh release download v0.1.13 -R jeremiepas/graphos-studio -p 'studio-*.tar.gz' -p SHA256SUMS
sha256sum -c SHA256SUMS --ignore-missing
gh attestation verify studio-v0.1.13.tar.gz -R jeremiepas/graphos-studio
```

## Mnemo page

`src/Mnemo/Main.elm` is a second Elm entry, the Mnemo page
(`mnemo-workbench`): a left panel of the console's spaces, each workflow's runs
with status and token use, the graph of a selected run, and the note of a
selected space. The runs, the graph, the orchestrator and the note share the
same session and the same poll interval. It builds to
`public/mnemo/mnemo.js`; `public/mnemo/index.html` starts `Elm.Mnemo.Main` on `#app`
through `boot.js`, so the console's `script-src 'self'` policy holds.

When the console serves a frontend bundle (`mnemo web --frontend-dir
public/mnemo`, from `mnemo-console-in-studio`), `/studio/` is this page. Until
those API changes are applied to the pinned console, open it on the Studio's
own server:

```bash
devenv tasks run mnemo:build
python3 -m http.server --bind 127.0.0.1 -d public 8090   # → http://127.0.0.1:8090/mnemo/
```

The page reads `/api/session` (the spaces, the selected space, the poll
interval and the CSRF token), `/api/runs`, `/api/runs/<run>`,
`/api/runs/<run>/graph`, `/api/runs/<run>/proposal`,
`/api/step-runs/<step-run>`, `/api/step-runs/<step-run>/trace`, `/api/workflows`,
`/api/inbox`, `/api/orchestrator`, `/api/orchestrators`, `/api/spaces`,
`/api/deliveries` and `/api/deliveries/<issue>`. Its writes are
`POST /api/session/space` with `X-CSRF-Token` (the space selection, which also
takes the note of a space and its tags), `POST /api/runs` (the start of a run),
`POST /inbox/<step-run>/answer` or `/approve` (a question or a gate), the
Start, Stop and Beat now of an orchestrator described below, the approval
of a delivery described below, and `POST /api/runs/<run>/rerun`, `/cancel` and
`/resume` (the two reruns and the controls of a run described below). The
selection and the CSRF token live in the console session, not in the browser. A failed read keeps the last data and
offers a retry; a `403` refuses a note a space will not hold, and an empty note
with no session clears.

### Proposal section

The run view (`mnemo-proposal-summary`) shows the proposal of the selected run
beside its graph, and repeats it at an `accept-proposal` gate, so a person
validates the proposal before approving the run. It reads
`GET /api/runs/<run>/proposal` once when the run is selected and at the
session's poll interval while the section is open, and shows what the console
gave: the summary sentence, the Why text, the What Changes as bullets, the new
and modified capabilities, the task counts (done and open) and the source path
as copyable text. The page never opens the source path.

A run that works on no proposal is answered `404`: the page shows no section
and no error. Any other failure (a `401`, or a body that does not decode) shows
the console's error in place of the section, and a later failed read keeps the
last proposal, marked for a retry. The section is read-only: its only request
is a `GET` of the proposal route, and the approve action stays with
`mnemo-decisions` / `mnemo-run-controls`.

The decoder is tested against a fixture copied byte for byte from `poc-graphos`
`origin/main` `mnemo/test/fixtures/console-api`. The shape differences the real
fixture showed, and the live check, are in
`openspec/changes/mnemo-proposal-summary/verification.md`.

### Node view, action rail and Debug

`mnemo-node-view` (part 2). Clicking any node (or pressing Enter or Space on it)
opens the node view beside the graph (below it on a narrow screen; a
`clamp(380px, 32vw, 520px)` panel from 1100 px). Its header has the step and the
status badge, with "Close the node view". Under it the view shows the step's
executor (and that it fans out), the list of attempts and items with the shown
one marked, and for the shown step run the Status, Grants, Progress, Output and
Trace sections. A step with no step run says "This step has not run." and
requests none. The selected node is outlined. With no node open the graph takes
the full width.

The **action rail** sits at the right of the node view (above its content below
1100 px), in this order: *Stop*, *Run*, *Rerun*, *Accept* (or *Answer* for a
question), *Negotiate*, *Debug*. An action is shown only when the node's state
allows it, and each carries a help text. *Stop* cancels the whole run, not the
step alone, and asks for a reason; *Run* resumes a stopped or abandoned run;
*Rerun* lists the step and every step that depends on it before the
confirmation. *Accept* and *Answer* post the thread's own approval or answer for
the waiting step run, with the name above the graph. *Negotiate* sends a
finished step back with a note (required: blank disables the confirmation) and
shows the note on the new attempt's grant; for a waiting approval that offers
changes it opens the request for changes instead. A control pending for the run
disables the rail's control actions, and a control pending in the rail disables
the header's, until the console answers; *Debug* stays reachable.

The **Debug view** takes the place of the run graph, with the node view kept
beside it. It draws the step, every step it depends on and every step that
depends on it, with the edges between them (an implied edge dashed), each with
its status as colour and text, and marks the debugged node. A step that has not
finished names the ancestors that block it, with their statuses. Selecting a
step makes it the debugged node. *Back to the run graph*, or Escape, closes
Debug and restores the run graph at the zoom and pan it had. Below the
dependencies, the **Dialog with the model** reads
`/api/step-runs/<step-run>/trace` when Debug opens, when the shown step run
changes and on **Reload** (never before Debug, never polled). Each call is
numbered in a `details` block, the last open, with its messages and roles, then
the response, the reasoning and each tool call's name and output. A trace whose
mode kept no content, one the console marks unavailable, a step run that made no
call, a step with no step run and a `404` each say so in words; every text is
shown as text in a scrollable block, so nothing it holds runs or is followed.

Escape closes Debug first, then the node view; Escape on the graph, with no node
view or Debug open, or "Close the run" in the graph header, clears the selected
run and gives the run list back the page. Focus returns to the node, then to the
run's row. Closing writes nothing, keeps the zoom and pan, and a late answer for
a closed step run or run is dropped.

`mnemo-step-run-actions`. The node view also shows:

- **Output**: the step run's `output`, read-only, a string as its text and any
  other JSON value pretty-printed, in a block that scrolls instead of growing
  the page, with a copy action; "This step run recorded no output." otherwise.
- **Trace**: the dialog described above, plus the **trace id** of the run
  (`trace_id`, 32 hex characters, with a copy action) and, when the console
  answers a `grafana_url` that is an absolute `http(s)` URL, **Open in Grafana**
  in a new tab (`rel="noopener noreferrer"`). A malformed or relative address is
  refused with its reason and never becomes a link; without a template the
  panel says so and keeps the id to paste. **Open the transcript** is the
  console's step-run page (`page` of `/api/step-runs/<step-run>`), with the
  trace mode, the number of model calls and whether content was recorded. A
  console older than `console-trace-links` sends no ids, and one older than
  `console-step-run-links` no `page` (the panel says the trace is not available
  and shows no link). The page never builds the Grafana address: the console
  does, from `trace.grafana.url_template` and the two derived ids.
- **Grants**: for a step run the console sent back, who asked for it, when, and
  the note.
- **Rerun step**, for a `failed` or `passed` step run: `POST
  /api/runs/<run>/rerun` `{"by", "step", "note"?}`. It reopens the step and the
  steps after it, then the console launches the run. A step that never ran, runs
  or waits for a person offers nothing; a cancelled run or a run a process holds
  shows the control disabled with the reason.

A `failed` run offers **Put back in queue** above its graph. It posts the same
route with `{"by", "last_failed": true, "note"?}`: the console reopens the last
failed step and the steps after it and **launches the run at once**; it is not
left waiting in the queue (the console has no queue-without-launch write). Both
reruns need the name typed beside them (the same name as the other writes), are
disabled while posted, show the console's refusal inline and change nothing on a
refusal; on `200` the page shows the run's status and the launch's pid and log,
puts the run and steps the console answered in place of the stored ones (so a
reopened step or a requeued run no longer offers a second press), then reads
the run, its graph, the run list and the step run again. Rerun step reads the
step's status on the run's board, not the status of an older step run.

A `failed` step of a `failed` run also offers **Retry with a note** in the node
rail: the panel shows the failure reason and the last lines of the failed
attempt's log, then asks for your name and a note for the agent (optional). It
posts `by`, `step` and `note` as JSON to the console's
`POST /api/runs/<run>/retry`, which records the grant and launches the resume
itself, so the run continues from the failed step (the status may still read
`failed` in the answer). A refusal (`409`) is shown inline and nothing is
written; a `503` says the retry is recorded but the launch failed, so resume
the run. The note shows in the new attempt's grants and reaches `llm` steps as
the previous note, `command` steps as `MNEMO_PREVIOUS_NOTE` and `delegate`
steps in the prompt.

The console writes only the space it was started with (`mnemo web`'s configured
space), whatever space the session selected for its reads, and `/api/session`
does not say which one that is. A rerun of a run of another selected space is
refused with `404`; the page shows that refusal with this explanation.

The run filter offers **queued** for the runs stopped by `queued`, waiting for a
worker or a slot; their badge reads `queued` with the warning tone.

### Node inspector, Decision and node chat

`mnemo-node-inspector`, `mnemo-inspector-decisions` and `mnemo-node-chat`. A
selected run takes the page: the spaces and runs columns are hidden and the
graph spans the full width, with the proposal and the conversation below it.
"Close the run" in the graph header gives the run list back. Clicking a node (or
Enter or Space on it) opens the node inspector for the step's latest step run
(a right panel of `clamp(380px, 32vw, 520px)`, under the graph below 1100 px),
with the step id, the status badge and "Close the node inspector". It shows, in
this order:

- **Decision**, only when the step run has a pending decision in the run's
  inbox, directly under the header: for an approval gate the summary of what is
  approved, the name field and *Approve*; for a question the answer form drawn
  from the decision's schema, the name field and the answer control. One write
  per press, to the console's own route with `X-CSRF-Token`; the decision is
  shown as recorded only after a `200` (with its author and time), a `409` shows
  the decision that won, a `422` keeps the typed answer next to the console's
  message, a `401` says the session expired.
- **Status**, with the attempt, the times, the duration (or the time running
  so far) and the model and tool call counts of the trace summary.
- **Progress**, from the run's board (passed, failed, running, waiting, not
  started, "step 4 of 9"), which follows the poll without re-reading the trace.

Escape closes the inspector first (focus returns to the node) and then the run;
both close controls write nothing, keep the zoom and pan, and a late answer for
a closed inspector or run is dropped.

Under the graph, the **node chat** reads
`/api/step-runs/<step-run>/transcript?after=<n>` and shows what the step run's
agent said, thought and called: user and assistant messages as bubbles,
reasoning folded under "Thinking", each tool call as a card with its result
folded inside, step markers with tokens and cost, and consecutive output lines
as one block. Every text is a text node, never run, and each message, argument
and result has a copy action. While the answer says `live: true` the page asks
again every 2 seconds with `after` set to the last `next` and appends only new
turns; scrolled up, it keeps the position and offers a "N new turns" control.
Polling stops on `live: false`, when another node or nothing is opened, or
after a failed read (a notice with a retry).

The transcript needs a delegate that prints JSON events: the studio's
delegates run `opencode run --format json` with `answer_from: assistant_text`
(see the delegate entries above), and the run needs `trace.mode: content`. For
`source: none` the chat shows the console's reason and falls back to the step
run's raw log (standard output and error) under a note that it was recorded
before transcripts; a console that answers `404` to the route gets the same
fallback without a retry, and a `human` node says it has no agent.


### Run names

The page names a run once, with `Format.runName`, and shows that name as the
title wherever a run is named: the list row, the graph header, the conversation
and its decisions. A run of `openspec-release` with a `change` parameter reads
`openspec: <change>`; a run of `studio-tweak` with a `name` parameter reads
`tweak: <name>`; another workflow with a `change` parameter reads
`<workflow>: <change>`; a workflow named `dev-<change>` reads `<change>`;
otherwise the name is `<workflow> · <short id>`. The workflow and the short id
stay beside the name in secondary text, and the full key stays the tooltip and
the copied value. A settled step run that answered a pull request adds a
`#<number>` link beside the name.

The parameters come from the run object's optional `params`: a console that
does not serve them still decodes the run, and an `openspec-release` run keeps
its short form `openspec-release · <short id>` in the list until the console
serves `params`. The run filter matches the name, the workflow and the key, and
is case-insensitive.

### Orchestrator view

The orchestrator view (`mnemo-orchestrator-view`) is read-only: it starts,
stops and configures nothing, and launches no run. For the selected space it
shows whether an orchestrator holds the space, its last heartbeat (time, age,
sequence, and how many runs it held, launched and left to a person), and the
causes it acts on. The same one-line state is in the page header, so it is
visible from the runs. The age of a heartbeat is shown as an age and never
changes the state: only the console's lock answer does.

Every run that is not final is listed with its workflow, status, one word and
the reason Mnemo gives. The word also appears beside the status in the run
list, with the reason on it.

| Word | What it says |
|---|---|
| `held` | a process works on the run |
| `moves` | the next heartbeat launches it, for the cause named |
| `later` | it is not due yet; the reason says why and when |
| `waits` | a step waits for a person's approval or answer |
| `failed` | a step failed and no grant lets it continue |
| `remediation` | its launches did not take, or its endpoint stays unreachable |
| `off` | nothing moves it; the reason says why |

A word the page does not know is shown as the console gives it, with its
reason, so a word added later does not hide a run. A run in remediation shows
the path of its launches' output as copyable text; the page never reads the
file. Each line offers a button that selects its run in the runs view.

The view reads the console's `/api/orchestrator`, which serves the content of
`mnemo orchestrate status --json`. **Until the console serves that route the
view says "not served" and shows no state, heartbeat or word**; a `404` never
becomes "no orchestrator holds the space". A failed poll keeps the last state,
marked stale with its read time, names the route and offers a retry. The
recorded answers the tests use, and the fields the command's JSON has and has
not, are in
`openspec/changes/mnemo-orchestrator-view/verification.md`.

### Heartbeats view

The Heartbeats view (`mnemo-heartbeats-view`) shows, on one page, every
orchestrator the console configures across all the spaces it serves. It reads
`GET /api/orchestrators` at the session's poll interval, in the same poll as the
runs. One card per served space (the `console-orchestrators` item) gives its
name, or its space when it has no orchestrator entry, its directory, whether it
is live, the lock holder's pid, host and since, its last heartbeat as the
console's time and an age, its sequence, what it held, launched or left to a
person, its causes, and, for an entry, its state, restarts, last start, last
exit, next start and who stopped it, and the path of its log as copyable text.
The page header shows the one-line summary "n live of m orchestrators",
counting every entry and every live orchestrator; a space with neither is not
counted. Each item decodes on its own: one that does not decode shows a "could
not be read" row with the first error, and the others still render. A dead or never-started
orchestrator is shown as such, never hidden; the age of a heartbeat is shown as
an age and never changes the state.

A table lists every held run process (`processes` of the answer): run, workflow,
space, pid, host, since and what. Each row selects its run in the runs view of
its space. A failed poll keeps the last cards and table, marked stale with the
time it was read and a retry; a console that does not serve the route (`404`)
says this console does not serve the orchestrators and shows no state, heartbeat
or summary.

Each card offers **Start** for a supervised, not-live entry, and **Stop** and
**Beat now** for a live one, only when the lock holder's `controls` list it. A
space with no entry has no name to address, so it offers nothing. A write
is `POST /api/orchestrators/<name>/start|stop|beat` with the session's
`X-CSRF-Token` and the person's `by`, typed in the view; the page sends no
credential and shows the console's own origin. A control is disabled while it
is posted, so one click sends one write, and the card changes only when the
console answers: the recorded state on `200`, the console's decision on a
refusal, or an error with a retry when there is no answer. The view never reads
the log file, never schedules a beat, never configures an orchestrator, and
never starts or stops one except through the three writes the console offers.

The fixtures of the contract are the files `console-orchestrators` emits, in
`tests/Mnemo/fixtures/console-orchestrators/`: `orchestrators.json`,
`start.json`, `stop.json` and `beat-refused.json` are byte copies of poc-graphos
`mnemo/test/fixtures/console-orchestrators/` at the pinned rev;
`orchestrators-real.json` is the answer of a running console;
`orchestrators-three-cases.json` and `orchestrators-one-bad-item.json` are built
from it and from those files (supervised, unsupervised live, unsupervised dead,
and one item that does not decode). No orchestrator fixture is provisional any
more.

The transcript fixtures of `mnemo-node-chat` are the real files of poc-graphos
`delegate-live-transcript`, copied byte for byte (`tests/Mnemo/fixtures/step-run-transcript.json` and
`step-run-transcript-live.json`). Only the `source: none` answer,
`tests/Mnemo/fixtures/provisional/step-run-transcript-none.json`, is written by hand: the console has no file for it.

### Every space

The Spaces panel reads `GET /api/spaces` (`mnemo-delivery-links-spaces`, served by the pinned console)
with the session and after each selection. It lists the spaces the console serves first. Each one
is still a button that selects it through `POST /api/session/space`, with its runs, waiting and
failed runs, deliveries and last activity. Under "Not served by this console" it lists every other
space the memory graph holds, with its counts and the console's hint to add it to `console.spaces`.
Those spaces have no control: listing never selects, creates or deletes a space. Counts the console
could not read say "counts not available". A console that does not serve the route (`404`) leaves
the panel as it was, with the served spaces and no counts. A failed read keeps the served spaces and
says the list of every space is not available. The same list is printed by `mnemo spaces` (or
`mnemo space list --json`).

### Deliveries view

The Mnemo page lists, for the selected space, either its runs or its deliveries
(`mnemo-deliveries-view`). One switch above the list column chooses; the page
opens on Runs, keeps the choice while it is open and across a space change, and
stores it nowhere. The runs list, its filter and the run graph are unchanged.
The header counts the deliveries that wait for a person once `/api/deliveries`
has been read.

The Deliveries list reads `GET /api/deliveries` when it is opened, when the
space changes, after an approval, and on the poll while it is shown. One row per
delivery gives its issue, its Linear state (or "not synced"), its current step
(or "done"), who does that step ("a person" for a human step, otherwise the
model named), its done-of-total count, its pull requests, its blocker count and
each declared approval, given by whom or pending. Each pull request of the
console's `pull_requests` is a link to its `url`, labelled `<repo>#<number>` and
followed by its state. It opens in a new tab with `rel="noopener noreferrer"`
and is reachable by keyboard: the row is a group whose select button holds no
link. The page never builds a URL. A pull request without an `http(s)` `url` is
text, a console without `pull_requests` shows `prs` as text, and a delivery with
none says "none". The board of the selected delivery shows the same links. A delivery waits for a person
when its current step is human, or when a pending approval gates the current
step. The rows are ordered waiting first, then the other deliveries not done,
then the done ones, each by issue. A filter offers all, waiting for a person,
moving and done with the number of rows each would show; it hides rows only and
reads nothing again.

Selecting a row reads `GET /api/deliveries/<issue>` and shows its board in the
detail column: the steps and gates in order with their state and title, the
current one marked by the text "current" and not by colour alone, the blockers,
the approvals with the step each gates, whether the delivery has reached it,
who gave it and when (or that it waits), and the last events newest first with
step, kind, summary, author and time. The step's `model` comes from the list
row, so a human step shows the command a person runs to record it, `mnemo
delivery backfill <issue> --through <step> --summary "<what was delivered>"`,
as copyable text and never a control that records it.

An approval the delivery has reached and that is not given offers an Approve
control with the page's name field. The control is always drawn after a
read-only summary of what is approved, in the same block, and never without it.
The summary covers:

- the delivery, the approval id and label, and the gated step with its title
  and state;
- the current step with the done-of-total count, and the blockers;
- the pull requests as links, and the OpenSpec changes the board names;
- the recent events of the gate (stored under the gated step or naming the
  approval), newest first, with their pull request and evidence: three are
  shown and the rest are under "more".

What the console does not give says "not available". An approval gate of the
run thread draws the same kind of summary before its Approve button. That one
covers the run, the step run, the gated step's state, what the gate asks, how
many steps passed, what blocks the run, the recent step runs and the change of
the loaded proposal. Step titles and pull requests are not in a run, so they
say "not available" there. It posts `POST
/api/deliveries/<issue>/approvals/<approval>` with the session's
`X-CSRF-Token` and the JSON body `{"by"}`, and is disabled while it is sent. The
page shows what the console answered: the new board on `200` (and reads the
list again); the board kept pending, the person who gave it first and when, and
no second approval offered on `409`; the declared approvals on `404`; the
session-expired message on `401`. No approval is shown as given before the
console says so, and no control is offered for an approval already given or not
reached.

A console that does not serve `/api/deliveries` (`404`) says "not served" and
the poll does not read the route again; a retry is still offered. A failed poll
keeps the last rows and the last board, names the route and offers a retry. A
`404` of a board says the space no longer holds that delivery and clears the
selection. The view never records a step, raises or resolves a problem, changes
a gate, resumes a run, or reads the delivery canvas. The pinned console
(`0e01b5a`, which holds `7b100d4`) serves the delivery routes and `GET /api/spaces`. Their fixtures
(`deliveries.json`, `delivery.json`, `delivery-approve.json`,
`delivery-approve-given.json`, `delivery-approve-unknown.json` in
`tests/Mnemo/fixtures/`) are byte copies of the files `console-delivery` emits
in `poc-graphos` `mnemo/test/fixtures/console-api/`. `deliveries.json`,
`delivery.json` and `delivery-approve.json`, with `delivery-pending.json` and
`spaces.json`, are the files of `console-delivery-links-spaces` (merged as
poc-graphos #70), listed as merged by `.scripts/mnemo-fixture-check.sh`. The emitted samples hold no human step and no
synced or done delivery, so the tests of the waiting rule, the row order, the
filter counts and the human-step board also read hand-written scenario data in
`tests/Mnemo/DeliveryScenarios.elm`, which is not a contract fixture.

### Note

Each space has a note, edited as a single field in the page. The text is split
on `, ` into tags as you type and rejoined when you save. The note is written
with the space selection on `POST /api/session/space`; a save shows a short
"Saving the note…" notice, then reads the saved note and tags back. A note a
space will not hold refuses the save and keeps the last note. The note stays in
the page header as a one-line notice of its own.

The page reads the note from the space the session has selected. Until the
console serves the note write the page keeps the last note and its tags it
has; a note with no session clears. What the tests use is in
`openspec/changes/mnemo-space-workflow/verification.md`.

### New proposal and the conversation thread

The New proposal panel lists the workflows the console may start
(`GET /api/workflows`, in the console's configuration order), with each
workflow's description, its declared parameters and, when it is not available,
the console's reason. Picking a workflow draws its fields; the prompt fills
`idea` for `openspec-release` and `topic` for `mnemo-plan`, and the `change`
field holds a kebab-case name suggested from the prompt and editable before the
start. The start posts `POST /api/runs` with `X-CSRF-Token` and the body
`{"workflow", "params", "by"}`, shows the run only after the console answers
`202` with its launch, and opens the run's thread. A `403`, `400`, `404` or
`409` keeps the prompt and the name and shows the console's message; a `503`
keeps the stored, still queued run.

The thread follows the selected run in the order of its steps, with each
step's status as the console reports it and a text mark when a step waits for a
person. The question or gate is joined from `GET /api/inbox` by the run the
page follows. A question draws its fields from the answer schema; an approval
offers the approve control. Both post to the console's own
`POST /inbox/<step-run>/answer` and `/approve` routes with the session's
`X-CSRF-Token`, a `200` is shown only when the console records it, a `409`
shows the decision that won and its author, and a `422` keeps the typed answer
and shows the console's message next to the form. The control is disabled while
a write is in flight. When a step output names `brainstorm.md` or
`proposal.md`, the thread shows the file's path and its text read-only; until
then it says the text is not written yet.

The page never cancels, resumes or retries a run, never edits a file or a step
output, and writes nothing except the space selection, the note, the start, the
answer or approval of a thread, the orchestrator controls, the configuration (preview and apply), and the approval of
a delivery. Until `console-start-run` is applied in `poc-graphos`
the panel hides the workflow picker and says the console does not list startable
workflows yet; the name field stays, so a gate of an existing run is still
answered from the thread. The copied `console-api` fixtures, their provenance
and the live checks are in `openspec/changes/mnemo-new-proposal/verification.md`.

### Reruns

A rerun sits beside the orchestrator, the graph and each run. It replays a run,
a workflow or an orchestrator heartbeat from where it stopped. **The rerun routes
are not served by the pinned console yet, so the page hides the rerun buttons
until it can reach them.**

### Configuration

The **Configuration** entry (beside *Runs* and *Deliveries*) edits the console's
global configuration file through `GET /api/config`, `POST /api/config/preview`
and `POST /api/config/apply` (poc-graphos #48, edited in place since #122). Every
section is listed and searchable; each leaf shows its default and whether it
comes from the file or the default, with an editor from the `type` and `enum` the
console answers for it (text, number, true/false, enum, list, raw JSON; inferred
from the value only for an older console). `console.spaces` is a check box list
over `GET /api/spaces`. Credentials show an entry name and `configured`/`missing`,
never a value, and a leaf is sent only when edited. Profile and delegate cards
show their `slots` under the `concurrency` cap. A leaf is addressed by an array of
segments, so a profile named `ornith-1.5-9b` is editable.

**Preview** posts the edited leaves (`fields` as `{path: [..], value}` entries)
with the `hash` of the read and shows the console's diff, validation errors,
changed paths and restart scope; **Apply** needs a clean preview and a name (the
`by` field of the other writes) and sends the CSRF token. *Reset to default*
removes the key from the file (`remove: true`). Each record section has an
**Add** form (a name and the leaves the console requires) and each record a
**Remove** action; both are staged and go through the same preview and apply. The
page keeps the old values until you reload and never says a change is live while
a restart is needed. A `409` (the hash is stale) writes nothing and asks for a
reload; a `422` with `in_place: false` shows the console's reason and offers no
Apply. Comments, blank lines and quotes of the rest of the file are kept; replacing
a whole list drops the comments between its items. A read with `read_only` true is
shown as read-only before any apply (an older console learns it from a `503`), a
`404` as a console without configuration editing. Leaving the view or selecting a
space with unsaved edits asks first. Not offered: credential values. Fixtures:
`tests/Mnemo/fixtures/console-config/` (`config*.json` are byte copies of
poc-graphos `mnemo/test/fixtures/console-api/`; `records.json` and the others are
derived).

A switch at the top of the page chooses what is edited: *Console (global)* (the
console's loaded file, as above) or one served space, read with
`GET /api/config?space=S` (`mnemo-space-config`, console API v4, poc-graphos
#133). A space shows its file's path, last modified time and whether it is the
console's own file (with a button to the global view); preview and apply send
`space` and write only that file. A space with no file of its own, or a missing,
invalid or foreign one, is shown read-only with the console's reason and no
editor. Changing the scope with unsaved edits asks first; the scope is kept in
memory for the session. Fixtures: `config-space*.json`, byte copies as above.

The **Trace** section of that page starts with a **Trace health** panel
(`GET /api/trace/health`, `mnemo-trace-links`): the console's `trace.mode`,
`trace.dir`, byte caps and retention, whether the Lens and collector sinks and
Grafana are configured, and each sink's last success and last failure with the
console's own reason. The results are those of the console process that answered
(`scope: "process"`): a `null` result is shown as "no push seen by this console",
never as healthy, and a `404` as "this console does not report trace health yet".
The `trace.*` leaves, including `trace.dir` and the new `trace.grafana.url_template`,
are edited like any leaf (preview, then apply, and a restart: `trace.*` is read
when `mnemo web` starts). The template must be an absolute `http://` or `https://`
URL naming `{trace_id}`, with `{span_id}` the only other placeholder; the page
checks that before Preview, and the console checks it again. Fixtures:
`tests/Mnemo/fixtures/console-trace/`, byte copies of poc-graphos `console-trace-links`
(#128).

### To approve

The **To approve** entry (beside *Runs*, *Deliveries* and *Configuration*) lists every
approval that waits for a person, in every served space, oldest first, through
`GET /api/approvals` (poc-graphos #116). Its label carries the count, read on every poll. A
card says what approving lets go, links the pull requests (state, CI, mergeability) and the plan
files at the pull request head, lists the evidence and the open points (tasks, tasks left to a
person, checks), and shows what the console did not read muted, with its reason. **Approve**
sends exactly the item's `approve` descriptor (form or JSON body, CSRF token, the shared *Your
name* field), selecting the item's space first when the descriptor says so and putting the
session's space back afterwards; it is disabled with the console's reason when the console says
the approval cannot be given from here. A `409` shows who gave it first. There is no Refuse
control: the console has no refuse route. A console built before #116 answers `404`, shown as
"does not offer approvals yet". Fixture: `tests/Mnemo/fixtures/console-approvals/approvals.json`,
a byte copy of the console's file.

#### Proposed issues

Agents propose issues in other repositories (poc-graphos `issue-proposals`, #131, console API v3); only a
person creates them. The node inspector shows a **Proposed issues** section for the shown step run
(`GET /api/step-runs/<key>/issue-proposals`): repository, title, labels, evidence, status and the body
folded. **Create…** reads the similar open issues of the target repository and lists them, then asks for
*Your name*; with similar issues (or when they could not be read) the button says **Create anyway** and only
then does the request carry `acknowledge_similar`. **Discard…** asks a name and a reason. A created proposal
links its issue in a new tab, only for an `https://github.com/` address. The *To approve* page lists the
`issue_proposals` still proposed in every space under the approvals, without changing their count. The studio
never creates or discards on its own; the fixtures are byte copies in
`tests/Mnemo/fixtures/console-issue-proposals/`, checked by `.scripts/fixture-drift-check.sh`.

### Backlog

The **Backlog** entry (beside *To approve*) lists the workflows of the selected space that were
never started, through `GET /api/workflows/backlog` (poc-graphos #119). Its label carries
`counts.never_started`, read on every poll. A filter keeps *Never started* (the default), *Also all
cancelled* or *Show all*; rows are ordered unblocked first, then oldest `created`. A card shows the
description, the change, the source path and creation date (or "not found"), the run counts, the last
run (opens it in the Runs view), the prerequisites with their pass state and "blocked by X (last run
Y)", and `queued_by`. **Start** and **Queue** send `POST /api/runs` (CSRF token, the shared *Your name*
field, one field per parameter); Queue adds `"queue": true`, so the run is stored `stopped` by `queued`
and nothing is launched. Both are disabled with a reason when the workflow is unavailable, blocked, or
the name or a parameter is blank; `202`, `409` and `400` answers show on the card. A console built
before #119 answers `404`, shown as "does not offer the backlog yet". Fixture:
`tests/Mnemo/fixtures/console-backlog/workflow-backlog.json`, a byte copy of the console's file.

## Layout

| Path | What |
|---|---|
| `src/Main.elm` | TEA shell: Model/Msg/update/view, ports wiring |
| `src/Studio/Navigation.elm` | viewer-navigation semantics (invariants mirror the Lean model in the Graphos repo's `openspec/changes/viewer-navigation/lean/`) |
| `src/Studio/Data/Graph.elm` | graph-json-contract types/codecs, aggregate synthesis, BFS, identity fingerprint |
| `src/Studio/Edit.elm` | edit intents, validation, inverses, cypher translation, log |
| `src/Studio/Groups.elm` | query+color groups, first-match-wins, local evaluation |
| `src/Studio/Scope.elm` | extraction scope algebra + canonical view encoder |
| `src/Studio/Api.elm` | graphos serve client: probe, fetch, slice requests, `/api/cypher/mutate`, group counts |
| `src/Studio/Data/Slice.elm` | `graph-slice-api` wire contract: overview, community page, neighbourhood, errors |
| `src/Studio/Data/Payload.elm` | payload seam: embedded (in memory) or remote (slices); what a position needs |
| `src/Studio/Data/Residency.elm` | resident slices keyed by graph hash, paging progress, resident-graph projection |
| `src/Studio/DesignSystem/` | Tokens (single styling source — CI lints hex literals elsewhere) + Components |
| `src/Mnemo/` | the Mnemo page: entry, decoders, grouping, layout and SVG graph |
| `public/` | `index.html`, `ports.js` (renderer handle + localStorage only), vendored vis-network |
| `public/mnemo/` | the Mnemo page's `index.html`, `boot.js` and built `mnemo.js` |
| `assets/viewer/` | static HTML viewer assets (`viewer.css`, `viewer.js`, `view-selector.js`, vendored vis-network) served by `graphos serve`; `view-selector.js` lists the `graphos-out/views/` catalog (`/api/views`) and renders a chosen view through `window.graphosViewer.loadPayload` |
| `tests/` | 377 elm-tests: navigation invariants, codecs, editing, groups, scope, the Mnemo page |
| `tests/viewer/` | node tests of the static viewer (`viewer.js`): hash codec, history, breadcrumb, keyboard map, shortest path, CSS coverage, view selector and payload replacement (json-graph-web-view) — `.scripts/viewer-check.sh` |
| `review/` | `elm-review` configuration (`NoUnused.Variables`, `Simplify`), run by CI |
| `.scripts/fixture-drift-check.sh` | fails when `tests/fixtures/graph.json` and `Fixtures.fixtureJson` diverge |
| `openspec-view/` | base-only Haskell package behind `graphos view` (change list, artifacts, spec diff, dashboard) |
| `devenv.nix` / `devenv.yaml` | Elm toolchain on the nixpkgs pin that ships Elm 0.19.2, plus GHC/cabal for `openspec-view` |
| `.github/workflows/studio.yml` | build, test, `elm-review`, fixture drift and token lint |
| `.github/workflows/contract.yml` | cross-repo `graph-json-contract` check: decodes the real `graph.json` output of the Graphos `fixture` job |

The contract is checked from both sides, with no secret:

- here, `contract.yml` downloads the newest unexpired `graphos-fixture`
  artifact built on Graphos `main` (Graphos is public, so the run's own
  `GITHUB_TOKEN` reads it), embeds it with `tests/generate-contract-fixtures.sh`
  and runs `elm-test tests/ContractTest.elm`. It runs on a pull request or push
  that touches the decoders or the tests, and daily, so a Graphos change that
  merged while this repository was quiet still surfaces. A run that cannot get
  a real fixture fails; it never falls back to the empty placeholder. Only a
  successful `push` run of `haskell.yml` on `jeremiepas/Graphos` itself
  qualifies, never a fork's run. Graphos keeps the artifact for 14 days, so the
  job walks back to the newest run that still has one and fails if Graphos
  `main` has had no successful run for that long.
- in Graphos, the `fixture` job of `haskell.yml` checks out this repository's
  `main` and runs the same `ContractTest.elm` over the fixtures it has just
  produced, so a Graphos change that breaks these decoders fails Graphos CI.

A `graph-json-contract` `repository_dispatch` carrying the fixture files inline
is still accepted, and an optional `GRAPHOS_CONTRACT_TOKEN` secret replaces
`GITHUB_TOKEN` for the download; neither is needed.

To run the contract locally against a directory of `*.graph.json` files:

```sh
tests/generate-contract-fixtures.sh <dir>
elm-test tests/ContractTest.elm
git checkout tests/ContractFixtures.elm   # keep the committed placeholder
```

## Data sources (2.1–2.3)

The studio resolves one of three implementations at connect time
(`Studio.Data.Source.resolveKind`): `FileSource` (offline), `SlicesMode`
(server ships the slice API — boots from `/api/slice/overview`, never
`graph.json`), or `LegacyMode` (server has no slice API — full fetch, slice
affordances labeled with their unavailability reason).

### Remote mode (`progressive-graph-interface`)

The views read one payload seam (`Studio.Data.Payload`). File and legacy modes
are `Embedded`: the whole graph is in memory and nothing is requested. Slices
mode is `Remote`: the probe of `/api/slice/overview` is the boot payload
(aggregates, totals, graph hash; no node or edge). Drilling into a community
requests `/api/slice/community?id=&size=500` (hubs first) and the slice panel
shows "N of M members loaded" with **Load next page** (`next_cursor`). A page
is merged when it answers the cursor the walk asked for and its `next_cursor`
moves on, even with no new member (a member whose edges exceed the server's
edge cap is split across pages through a `<offset>:<skip>` cursor). A page that
names the requested cursor again stops that community's paging: the panel says
**paging stopped** and the cursor is not requested again.
Selecting a node requests `/api/slice/neighborhood?id=&depth=1&limit=200`. A
deep link (`#/n/<community>/<node>`) requests the overview, that community,
then the node's neighbourhood, and nothing else; an unknown node degrades to
its community.

The resident nodes stay within a budget (20,000 by default): when a slice
arrives above it, whole slices are evicted, least recently viewed first, never
the current community, the selected node's neighbourhood, the selection or a
pinned node (**Pin** in the node panel). An evicted community is drawn as a
faded dashed dot and fetched again on return; resident communities have a solid
ring. The top bar counts slices in flight, and a failed slice request shows a
toast with **Retry**.

Groups in remote mode are evaluated by the server over the whole graph. Each
group shows its total matches (`/api/groups/evaluate`), how many it colours
under first-match-wins (`/api/groups/resolve` of the ordered set) and how many
are resident. Colours come from one resolve per group over the resident ids, so
reorder, hide and isolate re-colour at once; hide, isolate and recolour send no
request, a reorder only the effective counts, and nothing is sent twice while it
is in flight. Overview dots of communities that
hold a group's members, loaded or not, get that group's colour as a ring. The
set is kept in localStorage by graph hash. It is carried over only when the same
server's graph is replaced mid-session; a new connection or a new file reads its
own stored set. Stored and served sets keep only groups the server accepts (the
rest is named in a notice);
**Export**/**Import** use the version-1 document of Graphos `query-groups`;
**Load**/**Save** read and write the server's `query-groups.json`
(`GET`/`PUT /api/groups`; saving needs the API token, `X-API-Key`). In remote
mode a set must pass the server's rules: unique names, `#rgb`/`#rrggbb`
colours, a query term longer than two characters.

The **Tuning** panel changes the running canvas without a reload or a
re-mount: live physics, central gravity, link distance and repulsion
(forceAtlas2Based parameters through `setOptions`; a change while frozen
re-stabilises, then freezes), node size by degree, a label threshold (minimum
degree), edge opacity and arrows (nodes restyled in place with
`DataSet.update`, so the selection stays). In remote mode it also sets the page
size of the next request (50–2,000, the server's cap; the panel says when the
server capped a page) and the resident budget (lowering it evicts at once). The
drill-down render cap keeps the highest-degree members, and always the selected
and pinned nodes. A slider applies to the canvas, the resident slices and
storage once it rests (150 ms); a change that moves no physics parameter never
freezes a layout that is still stabilising. The defaults
(`Studio.Tuning.defaults`) are the constants the Studio used before, so an
untouched panel changes nothing; **Reset to defaults** restores them. The
tuning is stored in localStorage by graph hash and applied from the first
render; like the group set, it is carried over only when the same server's
graph is replaced, and another graph starts from its own stored tuning.

Graphos' `graph_hash` covers labels, kinds, communities and edge relations and
weights (Graphos#379), so an edit made by the Studio, or the Graphos upgrade,
gives the same graph a new hash. The Studio records, per source
(`graphos-studio:lineage:origin:<url>` or `…:file:<name>`), the identity it last
loaded, the ones before it, when, and whether its own successful edit against
it moved it on (a late edit answer never marks a newer version; loading that
version again, after an undo, clears the mark). When a graph
loads with nothing stored under its identity:

- after the Studio's own edit, the previous version's groups and tuning are
  carried over (the tuning applied at once) and a notice says so;
- otherwise a dialog offers to adopt the previous version's groups and tuning,
  showing group names, tuning and last-loaded time. For an origin with no record
  it lists the stored states no source claims; a source's superseded and adopted
  hashes are claimed (`graphos-studio:claimed:<identity>`), so each origin can
  adopt its own pre-upgrade keys and is asked once.

The record is written once the decision is settled; an offer left unanswered is
made again at the next load. Cancel or Escape declines, remembered for that
identity (`graphos-studio:declined:<identity>`). Adopting never replaces state
the new identity got meanwhile; the previous hash keeps its own keys; the edit
log is never carried, its pending edits belong to the version they were made
against. Another tab's writes (the `storage` event) and failed writes reach the
Studio's view of storage through the `storageChanged` port.

Every request carries the graph hash it was issued under. An answer from an
older hash is ignored; an answer with a new `graph_hash`, or a `409` on a
cursor, drops the resident slices, keeps the position, reloads the overview and
says so. Connection state
(origin + capability badges + graph hash) is shown in the shell; a mid-session
connection loss transitions to `Disconnected` and Retry preserves local work
(groups, undo stack, edit log, scope) rather than wiping it.

### File-mode size guard (`sizeThresholdBytes`)

Refuse files above the ceiling *before* reading, so an oversized file keeps the
tab responsive and recommends connected mode. Pure and shared by the file picker
and drag-drop (`Source.exceedsSizeLimit`).

Measured on the reference machine (Node harness, `JSON.parse` as a proxy for the
Elm `Json.Decode` run atop the same bytes):

| Size        | Nodes  | Parse (best) | Parse (avg) | Peak RSS |
|-------------|--------|--------------|-------------|----------|
| 43.4 MB     | 402,764 | 206 ms      | 216 ms      | ~482 MB  |

A ~40 MB offline file decodes well under a sub-second responsiveness bar, so the
100 MB ceiling is retained: files up to 100 MB are accepted offline and anything
larger is refused before any read. Cabal-driven fixture regeneration lives in W7
(AVI-752); this ceiling is set from the data above, not arbitrarily.

## Editing semantics

- **Connected**: optimistic apply → `/api/cypher/mutate` (`cypher-mutation`
  subset, `persist: true`); server rejection reverts via the inverse intent.
- **File mode**: identity-keyed edit log (localStorage), replay offered on
  reload, export as contract `graph.json` + changelog.
