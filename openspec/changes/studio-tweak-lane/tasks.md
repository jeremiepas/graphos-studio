# Tasks

Each group writes its checks before its code. Every command runs through `devenv shell`. Decision
numbers refer to `design.md`; requirement and scenario names are those of the two specs. Each group
ends with `devenv tasks run studio:ci` green and `openspec validate studio-tweak-lane --strict`
passing. Measurements go, with the date and the command, in `verification.md` of this change. No
Elm source changes.

## 1. The build on save

- [ ] 1.1 Check first: `devenv shell -- studio-watch` is not a command (record the refusal in `verification.md`).
- [ ] 1.2 Add `pkgs.watchexec` and `scripts.studio-watch` to `devenv.nix`, and `scripts/dev-stack/watch.sh` (decision 6). Verify by hand and record: a valid save of an Elm file rebuilds both bundles with a line each; a compile error prints the compiler's output and leaves the bundle's modification time unchanged; the next valid save builds; `devenv up` starts no watcher.

## 2. The shared library

- [ ] 2.1 Check first: record in `verification.md` the output and exit code of `scripts/mnemo/openspec-release.sh` with no argument, with an unknown command, and of `prepare x`, `check x` and `archived x` in a scratch clone with no worktree.
- [ ] 2.2 Move `err`, `json_str`, `studio_ci`, `checks_state`, the commit-subject loop of `check`, `next_version` and the tag-and-release part of `merge` to `scripts/mnemo/lib.sh` (decision 5); `openspec-release.sh` sources it. Verify: the five outputs of 2.1 are unchanged, and `bash -n` passes on both files.

## 3. The tweak script: name, worktree, state, scope

- [ ] 3.1 Checks first: `.scripts/studio-tweak-check.sh` (decision 9) with the cases of *The rule that bounds a tweak* (six scenarios), *A name that is not a branch name*, *Two tweaks in one checkout*, the worktree and its state file, and the commit-subject check. Add it to the task `studio:ci` and to `.github/workflows/studio.yml`. Verify: it fails, naming the first case, because the script does not exist.
- [ ] 3.2 Add `scripts/mnemo/studio-tweak.sh` with `prepare`, `worktree`, `scope` and `check` (clean, pushed, conventional, scope, local CI); make 3.1 pass.

## 4. Pull request, gate, merge, cleanup, preview

- [ ] 4.1 Checks first, in `.scripts/studio-tweak-check.sh`: `preview` of a name with no worktree exits 2; `cleanup` removes the worktree, the branch and the state and is safe to run twice; `gate`, `pr` and `merge` refuse, exit 2, when `gh` is not on `PATH`. Verify: they fail.
- [ ] 4.2 Add `pr`, `gate`, `merge`, `cleanup` and `preview` to the script (decisions 3 and 7); make 4.1 pass.

## 5. The workflow and its agent

- [ ] 5.1 Checks first, in `.scripts/studio-tweak-check.sh`: the two modes of `agent.sh` with a stand-in `opencode` (scenarios *A tweak beside a release run* and *The release agent is unchanged*); and a check that `.mnemo/workflows/studio-tweak.yaml` names the nine steps in order, one `executor: human`, the target `studio-tweak-agent`, and no `openspec`, `tag` or `release` command. Verify: they fail.
- [ ] 5.2 Add the state argument to `scripts/mnemo/agent.sh` (decision 4) and write `.mnemo/workflows/studio-tweak.yaml`; make 5.1 pass. Needs the person's file: add the delegate target `studio-tweak-agent` to `~/.config/mnemo/graphos-studio.yaml` (the block of decision 4), keeping a dated copy of the file. Verify: `mnemo workflow import .mnemo/workflows/studio-tweak.yaml` succeeds (scenario *The definition imports*).

## 6. The release on demand

- [ ] 6.1 Checks first, in `.scripts/studio-tweak-check.sh`: `pending` and `release` refuse, exit 2, without `gh`; and a check that `.mnemo/workflows/studio-release.yaml` names `pending`, `approve` (human) and `release` in order. Verify: they fail.
- [ ] 6.2 Add `pending` and `release` to the script (decision 8) and write `.mnemo/workflows/studio-release.yaml`; make 6.1 pass. Verify: `mnemo workflow import .mnemo/workflows/studio-release.yaml` succeeds.

## 7. Documentation and the live check

- [ ] 7.1 Check first: a grep of `README.md` for `studio-tweak` (none before the edit). Then the README: `studio-watch`; when a change is a tweak and when it is an OpenSpec change (the rule and its two limits); the commands of a tweak from start to merge, with `preview`; the delegate target to add; `studio-release`.
- [ ] 7.2 Needs a person, GitHub and a live model: run one real tweak from `mnemo run studio-tweak` to the merge, with `preview` looked at before approving, and record in `verification.md` the run, the pull request, the time from start to merge, the files and lines changed, and what the person said of the preview. Then, for the first five tweaks: the same figures side by side, against the 17 hours of pull request #6, and whether the limits 8 and 300 refused something that was a tweak. Five runs are examples, not a result.
- [ ] 7.3 Needs a person and GitHub: after at least one tweak is merged, run `studio-release` to its end and record the version, the tag and the pull requests its notes list.
