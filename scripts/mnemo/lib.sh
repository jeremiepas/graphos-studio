#!/usr/bin/env bash
#
# What the mnemo scripts of this repository share (`openspec-release.sh`, `studio-tweak.sh`).
#
# Sourced, never run. It does not change the caller's shell options. The caller sets, before sourcing:
#   SCRIPT_NAME   the prefix of its messages on standard error
#   ROOT          the root of the checkout it works from
#
#   err MESSAGE                     a message on standard error, prefixed
#   json_str TEXT                   TEXT escaped for a JSON string
#   studio_ci TREE                  the local CI of .github/workflows/studio.yml, run in TREE
#   checks_state TREE PR            none | pending | passed | failed, from the checks GitHub holds
#   wait_checks TREE PR             the same, once pending checks ended and a fresh push had time to get its checks
#   conventional_subjects TREE      every commit since origin/main has a conventional subject
#   next_version                    the patch version after the latest `v*` tag
#   release_main VERSION            tag origin/main `vVERSION` and create its GitHub release

err() {
  echo "${SCRIPT_NAME:-mnemo}: $*" >&2
}

json_str() {
  printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

studio_ci() {
  local tree="$1" violations
  (
    cd "${tree}"
    if ! command -v elm >/dev/null || ! command -v elm-test >/dev/null || ! command -v elm-review >/dev/null; then
      echo "${SCRIPT_NAME:-mnemo}: elm is not on PATH; start the mnemo run inside 'devenv shell'" >&2
      exit 2
    fi
    elm make src/Main.elm --optimize --output=public/studio.js
    elm-test
    elm-review
    .scripts/fixture-drift-check.sh
    violations="$(grep -rnE '#[0-9a-fA-F]{6}' src/ --include='*.elm' | grep -v 'DesignSystem/Tokens.elm' || true)"
    if [[ -n "${violations}" ]]; then
      echo "${violations}" >&2
      echo "${SCRIPT_NAME:-mnemo}: color literals outside Studio.DesignSystem.Tokens" >&2
      exit 1
    fi
  )
}

checks_state() {
  local tree="$1" pr="$2"
  (cd "${tree}" && gh pr view "${pr}" --json statusCheckRollup --jq '
    .statusCheckRollup as $c
    | if ($c | length) == 0 then "none"
      elif any($c[]; ((.status // "COMPLETED") != "COMPLETED") or ((.state // "") == "PENDING")) then "pending"
      elif all($c[]; (.conclusion // .state // "") as $r | ["SUCCESS", "NEUTRAL", "SKIPPED"] | index($r)) then "passed"
      else "failed" end')
}

# The state of the checks of a pull request once there is something to read: pending checks are waited for, at
# most MNEMO_CI_WAIT seconds (1800), and so is "none" for MNEMO_CI_GRACE seconds (90), because right after a push
# GitHub holds no check for the new head yet. Asked every MNEMO_CI_POLL seconds (30). Prints the last state:
# passed, failed, none (the repository runs no check on this pull request) or pending (still running at the limit).
wait_checks() {
  local tree="$1" pr="$2" state waited=0
  local limit="${MNEMO_CI_WAIT:-1800}" grace="${MNEMO_CI_GRACE:-90}" step="${MNEMO_CI_POLL:-30}"
  state="$(checks_state "${tree}" "${pr}")"
  while { [[ "${state}" == "pending" ]] && ((waited < limit)); } || { [[ "${state}" == "none" ]] && ((waited < grace)); }; do
    sleep "${step}"
    waited=$((waited + step))
    state="$(checks_state "${tree}" "${pr}")"
  done
  printf '%s\n' "${state}"
}

# Every commit of TREE since origin/main: no fixup, no squash, a conventional subject.
conventional_subjects() {
  local tree="$1" subject bad=0
  while IFS= read -r subject; do
    [[ -z "${subject}" ]] && continue
    if [[ "${subject}" =~ ^(fixup|squash)! ]]; then
      err "fixup/squash commit found: ${subject}"
      bad=1
      continue
    fi
    if ! [[ "${subject}" =~ ^(feat|fix|refactor|test|docs|chore|build|ci|perf|style|openspec|release)(\(.+\))?:\ .+ ]]; then
      err "the commit is not atomic or not conventional: ${subject}"
      bad=1
    fi
  done < <(git -C "${tree}" log --format='%s' "origin/main..HEAD")
  ((bad == 0))
}

next_version() {
  local latest base
  latest="$(git -C "${ROOT}" tag --list 'v*' --sort=-v:refname | head -1)"
  if [[ -z "${latest}" ]]; then
    base="$(sed -n 's/^version:[[:space:]]*//p' "${ROOT}/openspec-view/openspec-view.cabal" | head -1)"
    if [[ -z "${base}" ]]; then
      err "openspec-view.cabal carries no version line"
      return 1
    fi
    printf '%s\n' "${base%.*}"
    return 0
  fi
  local major minor patch
  IFS=. read -r major minor patch <<<"${latest#v}"
  printf '%s.%s.%s\n' "${major}" "${minor}" "$((patch + 1))"
}

# The tag and the GitHub release of a version whose bump is on origin/main. Progress goes to standard error.
release_main() {
  local version="$1"
  git -C "${ROOT}" fetch -q origin main --tags
  if ! git -C "${ROOT}" rev-parse -q --verify "refs/tags/v${version}" >/dev/null; then
    git -C "${ROOT}" tag -a "v${version}" -m "Release v${version}" origin/main
    git -C "${ROOT}" push -q origin "v${version}"
  fi
  if ! (cd "${ROOT}" && gh release view "v${version}" >/dev/null 2>&1); then
    (cd "${ROOT}" && gh release create "v${version}" --title "v${version}" --generate-notes --verify-tag) >&2
  fi
}
