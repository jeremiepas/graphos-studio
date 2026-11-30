## Context

`graphos-studio` has one mnemo workflow, `openspec-release`, and one script behind it,
`scripts/mnemo/openspec-release.sh` (446 lines): `prepare`, `worktree`, `draft-pr`, `check`,
`review-gate`, `gate`, `archive`, `merge`, `released`, `cleanup`. It keeps one state file per git
directory (`<git dir>/mnemo/openspec-release.state`: change, worktree, branch), and the delegate
target `studio-agent` (`scripts/mnemo/agent.sh`) enters the worktree that file names before it
starts `opencode`. The local CI is written three times: the task `studio:ci` of `devenv.nix`,
`.github/workflows/studio.yml`, and `studio_ci` in the script.

The dev stack builds once: `scripts/dev-stack/studio.sh` runs an optimized `elm make` and serves
`public/` on 8090; the Mnemo page is a second bundle, `public/mnemo/mnemo.js`, served by the mnemo
console (`--frontend-dir public/mnemo`). Both bundles are ignored by git.

mnemo has no conditional step: a workflow is one fixed chain.

## Goals / Non-Goals

**Goals**

- An edit is built without a command.
- A small frontend change goes from one sentence to a merged pull request with one approval, checked
  by the same CI as a release.
- What "small" means is a rule a script checks, not a judgement.
- A person sees the page of the branch before approving.
- A tweak does not wait for a release run of the same checkout.
- `openspec-release` behaves as before.

**Non-Goals**

- Reloading the browser, or hot module replacement.
- A review of a tweak by an agent.
- Several tweaks at once in one checkout, or a queue of tweaks.
- Choosing or changing the model of the agent.
- A scheduled release.
- Changing the steps of `openspec-release`.

## Decisions

### 1. A second workflow, not a shorter path through the first

`studio-tweak` is its own definition. *Rejected: a parameter of `openspec-release` that skips the
proposal, the review and the release.* mnemo has no conditional step, so "skip" would be steps that
succeed without doing anything, a gate that is always approved, and a run whose status says less
than it shows. Two definitions say what each does.

### 2. The rule is paths and size

A tweak may change files under `src/`, `tests/`, `public/` and `README.md`, not the fixtures
(`tests/fixtures/`, `tests/Mnemo/fixtures/`, copied byte for byte from other repositories) nor
`public/vendor/`, within 8 files and 300 changed lines (`git diff --numstat origin/main...HEAD`,
added plus removed; a binary file counts as over the limit).

Everything that changes how the repository is built, checked or released is outside by
construction: `elm.json`, `devenv.*`, `.github/`, `.mnemo/`, `scripts/`, `.scripts/`, `openspec/`,
`review/`. The two numbers are a first guess, overridable by environment for one run; task 7.2
records what the first tweaks measured so that they can be corrected.

*Rejected: let the agent or a reviewer decide what is small.* That is the judgement that made #8 and
#10 go around the workflow with nothing written down. *Rejected: forbid new requests to the API by
reading the Elm source.* A new route needs a decoder and a fixture; the fixture rule already catches
the honest case, and a grep for `Http.` would refuse refactorings.

### 3. No agent review; the person looks at the page

The gate is mechanical (clean, pushed, conventional commits, scope, local CI, GitHub's checks), and
the approval comes after a look at the running page. *Rejected: keep the review step.* It is the
second longest step of a release (up to 3,600 seconds, three attempts), and what it checks in a
release (the tasks done, the specs implemented) does not exist for a tweak. The cost is stated in
the proposal: one approval merges to `main`. The rule of decision 2 is what makes that acceptable.

### 4. Its own state file, and `agent.sh` told which one

`studio-tweak.sh` writes `<git dir>/mnemo/studio-tweak.state` (name, worktree, branch).
`agent.sh` takes an optional first argument, the name of the state file without its extension
(`openspec-release` when absent), and enters the worktree that file names. The workflow's `develop`
step uses a second delegate target:

```yaml
# ~/.config/mnemo/graphos-studio.yaml, under `delegates:`
studio-tweak-agent:
  argv: [sh, -c, '"$(git rev-parse --show-toplevel)/scripts/mnemo/agent.sh" studio-tweak']
  slots_dir: /tmp/opencode-run-slots
  slots: 1
  timeout_seconds: 1800
```

That file is the person's, outside the repository; the README gives the block and task 5.2 adds it.
A run started before the target exists fails at `develop` with mnemo's own message, and nothing was
merged.

One tweak at a time per checkout: `prepare` refuses when the tweak state names a worktree that
exists. *Rejected: one state file per tweak.* The agent wrapper would have to learn the name of the
tweak, and a delegate target's command is fixed in the configuration; the card is a prompt, not an
argument. Tweaks are short; a second checkout or worktree runs a second one.

*Rejected: tell the agent in its instruction to `cd` to the worktree.* `openspec-release` chose the
wrapper because an agent that forgets edits the main checkout.

### 5. A shared library, and the release script unchanged in behaviour

`scripts/mnemo/lib.sh` holds what both scripts need: `err`, `json_str`, `studio_ci`, `checks_state`,
`conventional_subjects` (the loop of `check`), `next_version` and `release_main` (the tag and the
GitHub release of `merge`). `openspec-release.sh` sources it and keeps every command, message and
exit code. The first task of that group records the output of each of its read-only commands on a
scratch repository before the move and compares after.

*Rejected: copy the functions into `studio-tweak.sh`.* The CI commands would then exist four times.

### 6. The watcher is `watchexec`, and a script of the shell

`scripts/dev-stack/watch.sh` runs both `elm make` once, then `watchexec --watch src --watch elm.json
--exts elm,json --debounce 300ms` to run them again. It builds without `--optimize` (faster, and the
optimized build stays the one `devenv up` and CI make). `elm make` writes its output only when it
succeeds, which gives "the last good bundle stays".

It is `scripts.studio-watch` in `devenv.nix`, not a process of `devenv up`. *Rejected: a fourth
process.* The studio process exits before serving on a compile error, on purpose
(`Frontend is built before it is served`); a watcher beside it would rebuild a bundle that process
refused to serve, and `devenv up` would mean two things.

*Rejected: `elm-live` or `elm-watch`.* Each brings its own server; the Mnemo page must be served by
the console (same origin as its API), so a second server cannot serve it. A browser refresh after a
build is one key; reload is left out until it is missed.

### 7. The preview serves the worktree, and prints the command for the Mnemo page

`preview NAME [PORT]` builds both bundles in the tweak's worktree (optimized, as CI does) and runs
`python3 -m http.server --bind 127.0.0.1 -d public PORT`. The graph Studio is then complete. The
Mnemo page needs the console's API on the same origin, so `preview` prints, and does not run:

```
mnemo web --config "$MNEMO_CONFIG" --host 127.0.0.1 --port 7483 --frontend-dir <worktree>/public/mnemo
```

*Rejected: start that console.* It is a second process with a session and a token; starting it
belongs to the person. `preview` is a command of the script, not a step: a step that serves until
interrupted would never end.

### 8. A release is its own workflow, through a pull request

`studio-release`: `pending` → `approve` → `release`. `release` creates the branch
`release/v<version>` from `origin/main` with the one commit `release: v<version>` (the version line
of `openspec-view/openspec-view.cabal`), opens the pull request, waits for its checks, squash-merges,
then calls `release_main`. This is what `merge` of `openspec-release` does on the branch of a
change; `main` is never pushed to directly.

`pending` reads `gh pr list --state merged --search "merged:>=<date of the latest tag>"` and prints
number and title. *Rejected: release at every tweak.* A version per wording fix is the noise this
change removes. *Rejected: a weekly timer.* Nothing in the repository runs on a schedule; a release
with nothing in it is refused, so running it by hand each week is one command.

### 9. Tests of the script

`.scripts/studio-tweak-check.sh` builds a scratch repository with a bare `origin` under
`mktemp -d`, and runs the script with `MNEMO_WORKTREES` pointed inside it. It covers what needs no
network: the name check, `worktree` and the state, the second-tweak refusal, every `scope` scenario,
the commit-subject check, and both modes of `agent.sh` with `opencode` replaced by a stand-in on
`PATH` that prints its working directory. `gate`, `pr`, `merge` and `release` need GitHub; their
checks are the live run of task 7.1.

## Risks / Trade-offs

- **A merge to `main` after one approval and no agent review** → bounded by the rule, the local CI,
  GitHub's checks and the preview; a tweak that proves wrong is one squash commit to revert.
- **The limits 8 and 300 are guesses** → overridable per run, measured on the first five tweaks.
- **The agent's model is the slow part and this change does not touch it** → the tweak asks less of
  it (one sentence, no artifacts, 1,800 seconds); the model stays the person's setting.
- **Moving functions out of `openspec-release.sh` while release runs are in progress** → runs use
  the script of their own checkout, which changes only when that checkout pulls `main`; the move is
  compared command by command first.
- **A dev build left in `public/` by the watcher** → the bundles are ignored by git, and
  `devenv up`, `preview` and CI each build their own optimized one.
- **A second delegate target must be added by hand** → the README gives the block; without it the
  run fails at `develop` before any merge.

## Migration Plan

Nothing stored changes. After the merge: add `studio-tweak-agent` to the space configuration,
`mnemo workflow import` the two definitions, and enter `devenv shell` once so that `watchexec` is
fetched. Rollback is a revert; `openspec-release` is untouched in behaviour either way.

## Open Questions

- Whether a tweak should run on a faster model than a release. It is a setting
  (`MNEMO_STUDIO_MODEL`), decided by the person from the times of task 7.2.
