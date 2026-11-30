# Verification

Run on 2026-11-30 in the worktree of this change (`openspec/studio-tweak-lane`), in `devenv shell`,
by Claude Code for jeremie.

## 1. The build on save

- **1.1** On `main` (`ecdf7b4`): `devenv shell -- bash -c 'studio-watch --once'` answers
  `bash: line 1: studio-watch: command not found`.
- **1.2** `devenv shell -- studio-watch`, then three saves of `src/Mnemo/App.elm`:

  | Step | `public/studio.js` | `public/mnemo/mnemo.js` | Lines printed |
  | --- | --- | --- | --- |
  | start | 17:44:58 | 17:44:58 | `built` for both, then `watching src/ and elm.json` |
  | a valid edit | 17:45:01 | 17:45:01 | `built` for both |
  | a compile error | 17:45:04 | 17:45:01 (unchanged) | elm's `UNFINISHED DEFINITION … src/Mnemo/App.elm`, then `NOT built public/mnemo/mnemo.js (the last good bundle stays)` |
  | the fix | 17:45:07 | 17:45:07 | `built` for both |

  The graph Studio does not import the edited module, so its bundle built at each step. The bundles
  are ignored by git: the worktree was clean after the watcher was stopped. `processes` of
  `devenv.nix` is unchanged (studio, graphos, mnemo), so `devenv up` starts no watcher; `devenv up`
  itself was not started for this check.

## 2. The shared library

- **2.1 and 2.2** The script before the move (`git show main:scripts/mnemo/openspec-release.sh`) and
  after, run in a scratch clone with no worktree:

  | Command | Before and after |
  | --- | --- |
  | no argument | exit 2, `openspec-release: usage: openspec-release.sh <action> [change] [version]` |
  | `bogus` | exit 2, `openspec-release: unknown action bogus` |
  | `prepare x` | exit 0, `prepare: x in <root>` |
  | `check x` | exit 2, `openspec-release: no worktree for x at <root>-worktrees/x; the worktree step did not run` |
  | `archived x` | exit 2, the same message |

  The first `prepare x` also printed `prepare: git user.name set to … (repository-local)`: it sets
  the name once in a clone that has none, before and after alike. `bash -n` passes on
  `openspec-release.sh`, `lib.sh`, `studio-tweak.sh` and `agent.sh`. Not run: `gate`, `merge` and
  `released`, which need a pull request; this change's own release run exercises them with the
  script of `main`, not with the moved one.

## 3 to 6. The tweak script, the workflows, the agent, the release

- **Checks first.** `.scripts/studio-tweak-check.sh` copied onto the commit before the script
  existed fails at its setup: `cp: cannot stat '…/scripts/mnemo/studio-tweak.sh': No such file or
  directory`. It does not name a case, as tasks 3.1, 4.1, 5.1 and 6.1 ask: the checks and the code
  of groups 3 to 6 were written together and are one commit.
- **With the code:** `.scripts/studio-tweak-check.sh` prints `OK: 42 cases of the tweak lane`. The
  cases: the name check and that it creates nothing; the worktree and its state; the second tweak;
  `scope` (nothing changed, two Elm files and a test, a workflow file, a fixture, a vendored file,
  `devenv.nix`, 9 files, 301 lines, 400 lines refused then accepted at a raised limit, a limit that
  is not a number); `settled` (not pushed, pushed, uncommitted, a subject that is not
  conventional); the refusal of `pr`, `gate`, `merge`, `pending` and `release` without `gh`;
  `preview` of a name with no worktree; the two modes of `agent.sh`, alone and beside a release
  state, and an unknown state; `cleanup`, twice; the steps of the two definitions.
- **5.2** The delegate target `studio-tweak-agent` was added to
  `~/.config/mnemo/graphos-studio.yaml` (copy kept as
  `graphos-studio.yaml.bak-2026-11-30-tweak-agent`). `mnemo workflow import
  .mnemo/workflows/studio-tweak.yaml`: `steps 9 created`, `written`.
- **6.2** `mnemo workflow import .mnemo/workflows/studio-release.yaml`: `steps 3 created`,
  `written`.
- Not run, because they need GitHub and a tweak: `pr`, `gate`, `merge`, `preview` of a real tweak,
  `pending` and `release`. Tasks 7.2 and 7.3 are their check.

## The local CI

In this worktree, the commands of `studio:ci`: both `elm make --optimize` built; `elm-test` passed
190, failed 0; `elm-review` clean; the fixture drift check and the Mnemo entry check passed;
`.scripts/studio-tweak-check.sh` 42 cases; no color literal outside the tokens.
`openspec validate studio-tweak-lane --strict`: valid.

## 7. Left to a person

- **7.2** One real tweak from `mnemo run studio-tweak` to the merge, then the figures of the first
  five.
- **7.3** One `studio-release` to its end, after a tweak is merged.
