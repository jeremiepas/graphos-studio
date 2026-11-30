# studio-tweak Specification

## Purpose
TBD - created by archiving change studio-tweak-lane. Update Purpose after archive.

## Requirements

### Requirement: A tweak runs through a short workflow

The repository SHALL hold a mnemo workflow `studio-tweak` with the parameters `name` and `idea` and
these steps, in order: `context` (the parameters as one JSON object), `prepare` (the tools, a fetch
of `main`, a clean tweak state), `worktree` (a worktree on the branch `tweak/<name>`, created from
`origin/main`), `develop` (a delegate, at most 1,800 seconds and 2 attempts), `pr` (the pull
request on `main`, not a draft), `gate`, `approve` (a human step), `merge` and `cleanup`. The
workflow MUST NOT write an OpenSpec change, MUST NOT hold a review step run by an agent, and MUST
NOT bump a version, tag or release. `name` SHALL be lower-case letters, digits and hyphens, at most
40 characters; another name SHALL be refused by `prepare` before anything is created.

#### Scenario: The definition imports

- **WHEN** `mnemo workflow import .mnemo/workflows/studio-tweak.yaml` is run
- **THEN** the import succeeds and the workflow holds the nine steps in that order, one of them
  human

#### Scenario: A name that is not a branch name

- **WHEN** the workflow is run with `name=Fix the Header`
- **THEN** `prepare` fails saying which characters a name may hold, and no worktree and no branch
  exist

#### Scenario: A tweak from one sentence

- **WHEN** the workflow is run with `name=run-list-spacing` and an idea, and the development
  commits a change to `src/Mnemo/RunList.elm`
- **THEN** a pull request from `tweak/run-list-spacing` is open on `main`, and the run waits at
  `approve`

### Requirement: The rule that bounds a tweak

`scripts/mnemo/studio-tweak.sh scope NAME` SHALL compare the branch of a tweak with `origin/main`
and exit 0 only when every changed file is under `src/`, `tests/` or `public/`, or is `README.md`;
no changed file is under `tests/fixtures/`, `tests/Mnemo/fixtures/` or `public/vendor/`; at most 8
files changed; and at most 300 lines were added and removed together. The two numbers SHALL be read
from `STUDIO_TWEAK_MAX_FILES` and `STUDIO_TWEAK_MAX_LINES` when they are set to positive integers.
A refusal SHALL exit 1, name each file or count that breaks the rule on standard error, and end with
the line `not a tweak: use openspec-release for this change`. A branch with no change SHALL be
refused as `nothing changed`.

#### Scenario: Two Elm files and a test

- **WHEN** a tweak changes `src/Mnemo/RunList.elm`, `src/Mnemo/Parts.elm` and
  `tests/Mnemo/AppTest.elm`, 60 lines together
- **THEN** `scope` exits 0

#### Scenario: A workflow file

- **WHEN** a tweak also changes `.mnemo/workflows/openspec-release.yaml`
- **THEN** `scope` exits 1, names that file, and says to use `openspec-release`

#### Scenario: A fixture of the console API

- **WHEN** a tweak changes `tests/Mnemo/fixtures/runs.json`
- **THEN** `scope` exits 1 and names that file

#### Scenario: Too large

- **WHEN** a tweak changes 9 files, or adds and removes 301 lines
- **THEN** `scope` exits 1 and gives the count and the limit

#### Scenario: A raised limit

- **WHEN** `STUDIO_TWEAK_MAX_LINES=500` is set and a tweak adds and removes 400 lines in 3 files
  under `src/`
- **THEN** `scope` exits 0

#### Scenario: Nothing changed

- **WHEN** the branch of a tweak equals `origin/main`
- **THEN** `scope` exits 1 saying `nothing changed`

### Requirement: The gate of a tweak

`scripts/mnemo/studio-tweak.sh gate NAME` SHALL exit 0 only when: the worktree of the tweak is clean
and its branch is pushed at its head; every commit since `origin/main` has a conventional subject
and none is a `fixup!` or a `squash!`; `scope` passes; the local CI passes in the worktree (the
commands of the task `studio:ci`); and the checks of GitHub for the pull request passed, or GitHub
holds none. Pending checks SHALL be waited for, at most `MNEMO_CI_WAIT` seconds (1,800 by default).
The `develop` step SHALL have the same conditions, without the checks of GitHub, as its evidence, so
that a development outside the rule fails its attempt with the reason on the card of the next one.

#### Scenario: A green tweak

- **WHEN** the worktree is clean, pushed, in scope, the local CI passes and GitHub's checks passed
- **THEN** `gate` exits 0 and says the tweak can be approved

#### Scenario: A failing test

- **WHEN** `elm-test` fails in the worktree
- **THEN** `gate` exits 1 and nothing is merged

#### Scenario: Out of scope after development

- **WHEN** the development changed `devenv.nix`
- **THEN** the `develop` step fails its attempt with the refusal of `scope`, and the next attempt
  reads it on its card

#### Scenario: Failed checks on GitHub

- **WHEN** the local CI passes and a check of GitHub failed
- **THEN** `gate` exits 1 naming the state of the checks

### Requirement: A person looks at the page before approving

`scripts/mnemo/studio-tweak.sh preview NAME [PORT]` SHALL build both bundles in the worktree of the
tweak and serve its `public/` directory on `127.0.0.1`, port 8092 by default, until it is
interrupted, and SHALL print the address of the graph Studio and, for the Mnemo page, the `mnemo
web` command that serves `public/mnemo` of that worktree against the configured space on another
port. A build that fails SHALL exit non-zero without serving. The instruction of the `approve` step
SHALL say where the pull request of the run is (the output of its step `pr`), give the `preview`
command, and say that approving merges into `main` without a release and that no agent reviewed the
change.

#### Scenario: Preview of a tweak

- **WHEN** `studio-tweak.sh preview run-list-spacing` is run for a tweak that builds
- **THEN** `http://127.0.0.1:8092/` serves the graph Studio of that worktree, and the command for
  the Mnemo page is printed

#### Scenario: A tweak that does not compile

- **WHEN** the worktree holds a compile error
- **THEN** `preview` exits non-zero with the compiler output and serves nothing

#### Scenario: No such tweak

- **WHEN** `preview` is given a name with no worktree
- **THEN** it exits 2 saying no worktree exists for that tweak

### Requirement: One approval, then a merge without a release

The `merge` step SHALL run only after `approve`, SHALL check the gate again, and SHALL squash-merge
the pull request of the tweak into `main` with its title as the subject. `cleanup` SHALL remove the
worktree, the local branch and the tweak state. Neither SHALL change a version, create a tag or
create a GitHub release. The title of the pull request SHALL be the conventional subject of the
first commit of the tweak. A merge whose gate fails SHALL merge nothing and leave the worktree and
the pull request as they are.

#### Scenario: Approve and merge

- **WHEN** a person approves a tweak whose gate passes
- **THEN** `main` holds one new commit with the title of the pull request, no new tag exists, and
  the worktree and the branch `tweak/<name>` are gone

#### Scenario: The branch moved after the gate

- **WHEN** a commit that fails the local CI is pushed to the branch after `gate` passed, and a
  person approves
- **THEN** `merge` fails, nothing is merged, and the pull request stays open

### Requirement: A tweak has its own state and agent target

A tweak SHALL record its name, worktree and branch in `<git directory>/mnemo/studio-tweak.state`,
apart from the state of `openspec-release`, so that a tweak can run while a release run of the same
checkout is in progress. `scripts/mnemo/agent.sh` SHALL enter the worktree of the state it is asked
for: `agent.sh` (no argument) reads `openspec-release.state` as before, `agent.sh studio-tweak`
reads `studio-tweak.state`. The `develop` step SHALL use the delegate target `studio-tweak-agent`.
A second tweak started in a checkout whose tweak state names a worktree that still exists SHALL be
refused by `prepare`, naming the tweak in progress.

#### Scenario: A tweak beside a release run

- **WHEN** an `openspec-release` run of the checkout is in `develop` and a tweak is started
- **THEN** the tweak's agent works in the worktree of the tweak, and the release state is unchanged

#### Scenario: The release agent is unchanged

- **WHEN** `agent.sh` is run with no argument while a tweak state exists
- **THEN** it enters the worktree of `openspec-release.state`, or stays in the checkout when there
  is none

#### Scenario: Two tweaks in one checkout

- **WHEN** a tweak is started while another's worktree exists
- **THEN** `prepare` fails naming the tweak in progress, and creates nothing

### Requirement: What was merged without a version can be released

The repository SHALL hold a mnemo workflow `studio-release` with three steps: `pending` lists the
pull requests merged into `main` since the latest `v*` tag and fails saying `nothing to release`
when there is none; `approve` is a human step that shows that list; `release` bumps the version of
`openspec-view` to the next patch version through a pull request titled `release: v<version>`,
squash-merges it once its checks passed, tags `main` and creates the GitHub release with generated
notes. `openspec-release` SHALL keep releasing at its merge, and that release SHALL cover the tweaks
merged since the tag before it.

#### Scenario: Three tweaks since the last tag

- **WHEN** three tweaks were merged since `v0.1.3` and `studio-release` is run and approved
- **THEN** `v0.1.4` is tagged on `main`, and its GitHub release notes list the three pull requests

#### Scenario: Nothing to release

- **WHEN** no pull request was merged since the latest tag
- **THEN** `pending` fails saying `nothing to release`, and nothing is tagged

#### Scenario: Not approved

- **WHEN** `studio-release` waits at `approve`
- **THEN** no version is bumped and no tag exists for the next version

### Requirement: The script of the tweak lane is tested without GitHub and without a model

`.scripts/studio-tweak-check.sh` SHALL run the `scope` cases of this specification, the name check,
the refusal of a second tweak and the two modes of `agent.sh` in a scratch git repository with a
local bare `origin`, with no network, no `gh`, no `elm` and no model, and SHALL exit non-zero naming
the first case that fails. The task `studio:ci` and the workflow of GitHub SHALL run it.

#### Scenario: The cases pass

- **WHEN** `.scripts/studio-tweak-check.sh` is run on a checkout of this change
- **THEN** it prints one line per case and exits 0

#### Scenario: A rule that lets a workflow file through

- **WHEN** `scope` is changed to accept `.mnemo/`
- **THEN** the check fails naming the case *A workflow file*
