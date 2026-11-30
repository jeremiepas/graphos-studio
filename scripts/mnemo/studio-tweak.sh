#!/usr/bin/env bash
#
# The mechanical half of the `studio-tweak` and `studio-release` workflows (space graphos-studio).
#
# A tweak is a small change of the frontend, asked in one sentence: no OpenSpec artifact, no review
# by an agent, one approval, a squash merge, no release. The workflows call this script from the
# root of the graphos-studio checkout, inside the devenv shell.
#
#   studio-tweak.sh prepare NAME        check the name, that no tweak is in progress, and the tools
#   studio-tweak.sh worktree NAME       create the worktree on `tweak/NAME` from origin/main
#   studio-tweak.sh scope NAME          the rule that bounds a tweak: paths and size
#   studio-tweak.sh settled NAME        clean, pushed at its head, conventional commits, in scope
#   studio-tweak.sh check NAME          settled + the local CI (the commands of the task studio:ci)
#   studio-tweak.sh pr NAME [IDEA]      push the branch, open the pull request
#   studio-tweak.sh gate NAME           check + the checks of GitHub
#   studio-tweak.sh merge NAME          gate again, then squash-merge; no version, no tag
#   studio-tweak.sh cleanup NAME        remove the worktree, the branch and the tweak state
#   studio-tweak.sh preview NAME [PORT] build the worktree and serve its public/ (default 8092)
#   studio-tweak.sh pending             the pull requests merged since the latest `v*` tag
#   studio-tweak.sh release             bump the version through a pull request, tag, release
#
# The rule of `scope`: every changed file is under src/, tests/ or public/, or is README.md; none
# is under tests/fixtures/, tests/Mnemo/fixtures/ or public/vendor/; at most 8 files
# (STUDIO_TWEAK_MAX_FILES) and 300 added and removed lines (STUDIO_TWEAK_MAX_LINES).
#
# Exit codes: 0 done, 1 refused or failed, 2 usage or environment error.

set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
readonly ROOT
readonly STATE_DIR="$(git rev-parse --absolute-git-dir)/mnemo"
readonly STATE="${STATE_DIR}/studio-tweak.state"
readonly WORKTREES="${MNEMO_WORKTREES:-${ROOT}-worktrees}"
readonly CI_WAIT_SECONDS="${MNEMO_CI_WAIT:-1800}"
readonly PREVIEW_PORT=8092

SCRIPT_NAME="studio-tweak"
# shellcheck source=scripts/mnemo/lib.sh
source "${ROOT}/scripts/mnemo/lib.sh"

tree_of() {
  printf '%s/tweak-%s' "${WORKTREES}" "$1"
}

branch_of() {
  printf 'tweak/%s' "$1"
}

open_pr_of() {
  local tree="$1" branch="$2"
  (cd "${tree}" && gh pr list --head "${branch}" --state open --json number --jq '.[0].number // empty')
}

require_name() {
  local name="$1"
  if ! [[ "${name}" =~ ^[a-z0-9][a-z0-9-]{0,39}$ ]]; then
    err "the name of a tweak holds lower-case letters, digits and hyphens, at most 40 characters, and starts with a letter or a digit: '${name}' does not"
    return 2
  fi
}

require_tree() {
  local name="$1" tree
  require_name "${name}" || return $?
  tree="$(tree_of "${name}")"
  if [[ ! -d "${tree}" ]]; then
    err "no worktree exists for the tweak ${name} at ${tree}"
    return 2
  fi
  printf '%s\n' "${tree}"
}

require_gh() {
  command -v gh >/dev/null || { err "gh is not on PATH"; return 2; }
}

positive_or() {
  local value="$1" default="$2"
  if [[ "${value}" =~ ^[1-9][0-9]*$ ]]; then printf '%s\n' "${value}"; else printf '%s\n' "${default}"; fi
}

# ---------------------------------------------------------------------------------------------------------------
# prepare, worktree

prepare() {
  local name="$1" other tree
  require_name "${name}" || return $?
  if [[ -f "${STATE}" ]]; then
    other="$(sed -n 's/^name=//p' "${STATE}" | head -1)"
    tree="$(sed -n 's/^worktree=//p' "${STATE}" | head -1)"
    if [[ -n "${tree}" && -d "${tree}" ]]; then
      err "the tweak ${other} is in progress in ${tree}; merge it or run 'studio-tweak.sh cleanup ${other}' first"
      return 1
    fi
  fi
  if [[ -d "$(tree_of "${name}")" ]]; then
    err "a worktree already exists for the tweak ${name} at $(tree_of "${name}"); run 'studio-tweak.sh cleanup ${name}' first"
    return 1
  fi
  command -v git >/dev/null || { err "git is not on PATH"; return 2; }
  require_gh || return $?
  git -C "${ROOT}" fetch -q origin main
  if ! git -C "${ROOT}" config user.email >/dev/null 2>&1; then
    err "git user.email is not set; set it before running the workflow"
    return 2
  fi
  rm -f "${STATE}"
  echo "prepare: tweak ${name} in ${ROOT}"
}

worktree() {
  local name="$1" tree branch
  require_name "${name}" || return $?
  tree="$(tree_of "${name}")"
  branch="$(branch_of "${name}")"
  if [[ -d "${tree}" ]]; then
    if [[ "$(git -C "${tree}" branch --show-current)" != "${branch}" ]]; then
      err "${tree} exists but is not on ${branch}"
      return 1
    fi
  else
    mkdir -p "${WORKTREES}"
    if git -C "${ROOT}" show-ref --verify --quiet "refs/heads/${branch}"; then
      git -C "${ROOT}" worktree add -q "${tree}" "${branch}"
    elif git -C "${ROOT}" show-ref --verify --quiet "refs/remotes/origin/${branch}"; then
      git -C "${ROOT}" worktree add -q -b "${branch}" --track "${tree}" "origin/${branch}"
    else
      git -C "${ROOT}" worktree add -q -b "${branch}" "${tree}" origin/main
    fi
  fi
  mkdir -p "${STATE_DIR}"
  printf 'name=%s\nworktree=%s\nbranch=%s\n' "${name}" "${tree}" "${branch}" >"${STATE}"
  printf '{"worktree":"%s","branch":"%s"}\n' "$(json_str "${tree}")" "$(json_str "${branch}")"
}

# ---------------------------------------------------------------------------------------------------------------
# the rule that bounds a tweak

scope() {
  local name="$1" tree max_files max_lines file added removed files=0 lines=0 bad=0
  tree="$(require_tree "${name}")" || return $?
  max_files="$(positive_or "${STUDIO_TWEAK_MAX_FILES:-}" 8)"
  max_lines="$(positive_or "${STUDIO_TWEAK_MAX_LINES:-}" 300)"

  while IFS=$'\t' read -r added removed file; do
    [[ -z "${file}" ]] && continue
    files=$((files + 1))
    case "${file}" in
      tests/fixtures/* | tests/Mnemo/fixtures/* | public/vendor/*)
        err "${file}: a fixture or a vendored file is not part of a tweak"
        bad=1
        ;;
      src/* | tests/* | public/* | README.md) ;;
      *)
        err "${file}: outside src/, tests/, public/ and README.md"
        bad=1
        ;;
    esac
    if [[ "${added}" == "-" || "${removed}" == "-" ]]; then
      err "${file}: a binary file is not part of a tweak"
      bad=1
    else
      lines=$((lines + added + removed))
    fi
  done < <(git -C "${tree}" diff --numstat "origin/main...HEAD")

  if ((files == 0)); then
    err "nothing changed"
    return 1
  fi
  if ((files > max_files)); then
    err "${files} files changed, the limit is ${max_files}"
    bad=1
  fi
  if ((lines > max_lines)); then
    err "${lines} lines added and removed, the limit is ${max_lines}"
    bad=1
  fi
  if ((bad != 0)); then
    err "not a tweak: use openspec-release for this change"
    return 1
  fi
  echo "scope: ${name} is a tweak (${files} files, ${lines} lines)"
}

# The commands of the task `studio:ci`: the local CI of a release, plus the Mnemo entry.
tweak_ci() {
  local tree="$1"
  studio_ci "${tree}"
  (
    cd "${tree}"
    elm make src/Mnemo/Main.elm --optimize --output=public/mnemo/mnemo.js
    .scripts/mnemo-entry-check.sh
  )
}

# What needs neither elm nor GitHub: clean, pushed at its head, conventional commits, in scope.
settled() {
  local name="$1" tree branch head remote
  tree="$(require_tree "${name}")" || return $?
  branch="$(branch_of "${name}")"
  if [[ -n "$(git -C "${tree}" status --porcelain)" ]]; then
    err "the worktree has uncommitted changes"
    return 1
  fi
  if ! git -C "${tree}" rev-parse --verify -q "refs/remotes/origin/${branch}" >/dev/null; then
    err "the branch ${branch} is not pushed"
    return 1
  fi
  head="$(git -C "${tree}" rev-parse HEAD)"
  remote="$(git -C "${tree}" rev-parse "origin/${branch}")"
  if [[ "${head}" != "${remote}" ]]; then
    err "the branch is not pushed at HEAD (${head:0:9} local, ${remote:0:9} remote)"
    return 1
  fi
  conventional_subjects "${tree}" || return 1
  scope "${name}" >/dev/null
}

check() {
  local name="$1" tree
  tree="$(require_tree "${name}")" || return $?
  settled "${name}" || return $?
  tweak_ci "${tree}"
  echo "check: the tweak ${name} is clean, pushed, in scope and green at $(git -C "${tree}" rev-parse --short=9 HEAD)"
}

# ---------------------------------------------------------------------------------------------------------------
# pull request, gate, merge, cleanup

pr() {
  local name="$1" idea="${2:-}" tree branch number url title body
  tree="$(require_tree "${name}")" || return $?
  require_gh || return $?
  branch="$(branch_of "${name}")"
  title="$(git -C "${tree}" log --reverse --format='%s' "origin/main..HEAD" | head -1)"
  if [[ -z "${title}" ]]; then
    err "nothing changed"
    return 1
  fi
  git -C "${tree}" push -q -u origin "${branch}"
  number="$(open_pr_of "${tree}" "${branch}" || true)"
  if [[ -z "${number}" ]]; then
    body="$(
      printf 'A tweak, opened by the mnemo `studio-tweak` workflow: no OpenSpec change, one approval, no release.\n\n'
      [[ -n "${idea}" ]] && printf '**Asked:** %s\n\n' "${idea}"
      printf '```\n%s\n```\n\n' "$(git -C "${tree}" diff --stat "origin/main...HEAD")"
      printf 'Look at it before approving: `scripts/mnemo/studio-tweak.sh preview %s`\n' "${name}"
    )"
    (cd "${tree}" && gh pr create --base main --head "${branch}" --title "${title}" --body "${body}") >/dev/null
    number="$(open_pr_of "${tree}" "${branch}")"
  fi
  url="$(cd "${tree}" && gh pr view "${number}" --json url --jq .url)"
  printf '{"number":%s,"url":"%s"}\n' "${number}" "$(json_str "${url}")"
}

wait_checks() {
  local tree="$1" number="$2" state waited=0
  state="$(checks_state "${tree}" "${number}")"
  while [[ "${state}" == "pending" ]] && ((waited < CI_WAIT_SECONDS)); do
    sleep 30
    waited=$((waited + 30))
    state="$(checks_state "${tree}" "${number}")"
  done
  printf '%s\n' "${state}"
}

gate() {
  local name="$1" tree number state
  tree="$(require_tree "${name}")" || return $?
  require_gh || return $?
  number="$(open_pr_of "${tree}" "$(branch_of "${name}")" || true)"
  if [[ -z "${number}" ]]; then
    err "no open pull request for $(branch_of "${name}")"
    return 1
  fi
  check "${name}" >/dev/null
  state="$(wait_checks "${tree}" "${number}")"
  case "${state}" in
    passed) ;;
    none) echo "gate: GitHub holds no check; the local CI stands for it" ;;
    *) err "the checks of GitHub are ${state}"; return 1 ;;
  esac
  echo "gate: the tweak ${name} can be approved (#${number}; scope, the local CI and the checks are green)"
}

merge() {
  local name="$1" tree number
  tree="$(require_tree "${name}")" || return $?
  require_gh || return $?
  number="$(open_pr_of "${tree}" "$(branch_of "${name}")" || true)"
  if [[ -z "${number}" ]]; then
    err "no open pull request for $(branch_of "${name}")"
    return 1
  fi
  gate "${name}" >&2
  (cd "${tree}" && gh pr merge "${number}" --squash) >&2
  git -C "${ROOT}" fetch -q origin main
  echo "merge: #${number} is merged into main; no version, no tag"
}

cleanup() {
  local name="$1" tree branch
  require_name "${name}" || return $?
  tree="$(tree_of "${name}")"
  branch="$(branch_of "${name}")"
  if [[ -d "${tree}" ]]; then
    if [[ -n "$(git -C "${tree}" status --porcelain --untracked-files=no)" ]]; then
      err "the worktree has uncommitted changes; nothing was removed"
      return 1
    fi
    # The bundles a build left are ignored by git: --force removes them with the worktree.
    git -C "${ROOT}" worktree remove --force "${tree}"
  fi
  git -C "${ROOT}" branch -q -D "${branch}" 2>/dev/null || true
  if git -C "${ROOT}" show-ref --verify --quiet "refs/remotes/origin/${branch}"; then
    git -C "${ROOT}" push -q origin --delete "${branch}" 2>/dev/null || true
  fi
  if [[ -f "${STATE}" ]] && [[ "$(sed -n 's/^name=//p' "${STATE}" | head -1)" == "${name}" ]]; then
    rm -f "${STATE}"
  fi
  echo "cleanup: removed ${tree} and ${branch}"
}

# ---------------------------------------------------------------------------------------------------------------
# preview

preview() {
  local name="$1" port="${2:-${PREVIEW_PORT}}" tree
  tree="$(require_tree "${name}")" || return $?
  (
    cd "${tree}"
    elm make src/Main.elm --optimize --output=public/studio.js
    elm make src/Mnemo/Main.elm --optimize --output=public/mnemo/mnemo.js
  ) >&2
  cat >&2 <<EOF
preview: the tweak ${name}, from ${tree}
  graph Studio   http://127.0.0.1:${port}/
  Mnemo page     needs the console's API on its own origin; start one on another port:
                 mnemo web --config "\${MNEMO_CONFIG:-\$HOME/.config/mnemo/graphos-studio.yaml}" --host 127.0.0.1 --port 7483 --frontend-dir ${tree}/public/mnemo
  Ctrl-C stops the preview.
EOF
  exec python3 -m http.server --bind 127.0.0.1 -d "${tree}/public" "${port}"
}

# ---------------------------------------------------------------------------------------------------------------
# release of what was merged without a version

pending() {
  local latest since="" list
  require_gh || return $?
  git -C "${ROOT}" fetch -q origin main --tags
  latest="$(git -C "${ROOT}" tag --list 'v*' --sort=-v:refname | head -1)"
  if [[ -n "${latest}" ]]; then
    # The time of the tagged commit, in UTC, as GitHub writes `mergedAt`: the two compare as text.
    since="$(date -u -d "$(git -C "${ROOT}" log -1 --format='%cI' "${latest}")" '+%Y-%m-%dT%H:%M:%SZ')"
  fi
  list="$(cd "${ROOT}" && gh pr list --state merged --base main --limit 200 --json number,title,mergedAt \
    | jq -r --arg since "${since}" 'map(select(.mergedAt > $since)) | sort_by(.mergedAt) | .[] | "#\(.number) \(.title)"')"
  if [[ -z "${list}" ]]; then
    err "nothing to release: no pull request was merged since ${latest:-the first commit}"
    return 1
  fi
  echo "pending since ${latest:-the first commit}:"
  printf '%s\n' "${list}"
}

release() {
  local version branch tree number state
  require_gh || return $?
  pending >&2 || return $?
  version="$(next_version)" || return $?
  branch="release/v${version}"
  tree="${WORKTREES}/release-v${version}"

  if [[ ! -d "${tree}" ]]; then
    mkdir -p "${WORKTREES}"
    git -C "${ROOT}" worktree add -q -b "${branch}" "${tree}" origin/main
  fi
  sed -i "s/^version:.*/version:            ${version}.0/" "${tree}/openspec-view/openspec-view.cabal"
  if ! git -C "${tree}" diff --quiet -- openspec-view/openspec-view.cabal; then
    git -C "${tree}" add openspec-view/openspec-view.cabal
    git -C "${tree}" commit -q -m "release: v${version}"
  fi
  git -C "${tree}" push -q -u origin "${branch}"
  number="$(open_pr_of "${tree}" "${branch}" || true)"
  if [[ -z "${number}" ]]; then
    (cd "${tree}" && gh pr create --base main --head "${branch}" --title "release: v${version}" \
      --body "The version of what was merged since the last tag, opened by the mnemo \`studio-release\` workflow.") >/dev/null
    number="$(open_pr_of "${tree}" "${branch}")"
  fi
  state="$(wait_checks "${tree}" "${number}")"
  case "${state}" in
    passed | none) ;;
    *) err "the checks of GitHub are ${state} on #${number}; nothing was released"; return 1 ;;
  esac
  (cd "${tree}" && gh pr merge "${number}" --squash) >&2
  release_main "${version}"
  git -C "${ROOT}" worktree remove --force "${tree}" >&2
  git -C "${ROOT}" branch -q -D "${branch}" 2>/dev/null || true
  git -C "${ROOT}" push -q origin --delete "${branch}" 2>/dev/null || true
  printf '{"version":"%s","tag":"v%s"}\n' "${version}" "${version}"
}

# ---------------------------------------------------------------------------------------------------------------

main() {
  local action="${1:-}" name="${2:-}"
  if [[ -z "${action}" ]]; then
    err "usage: studio-tweak.sh <action> [name] [idea | port]"
    return 2
  fi
  case "${action}" in
    prepare) prepare "${name}" ;;
    worktree) worktree "${name}" ;;
    scope) scope "${name}" ;;
    settled) settled "${name}" ;;
    check) check "${name}" ;;
    pr) pr "${name}" "${3:-}" ;;
    gate) gate "${name}" ;;
    merge) merge "${name}" ;;
    cleanup) cleanup "${name}" ;;
    preview) preview "${name}" "${3:-${PREVIEW_PORT}}" ;;
    pending) pending ;;
    release) release ;;
    *) err "unknown action ${action}"; return 2 ;;
  esac
}

main "$@"
