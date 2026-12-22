#!/usr/bin/env bash
# Checks of the tweak lane (`studio-tweak-lane`): `scripts/mnemo/studio-tweak.sh`, and the shape of the
# workflow definitions (the directory of each delegate step, no wrapper script, the README's delegates).
#
# Everything runs in a scratch git repository with a local bare `origin`, on a PATH that holds
# neither `gh` nor `elm` nor a model: no network, no GitHub. What needs GitHub (`pr`, `gate`,
# `merge`, `pending`, `release`) is checked only for its refusal without `gh`.
#
# One line per case; the first case that fails is named and the script exits 1.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

# A PATH with the tools the scripts need and nothing else: no gh, no elm, no opencode but the stand-in.
BIN="${TMP}/bin"
mkdir -p "${BIN}"
for tool in bash sh git sed grep head tail cat date mkdir rm cp dirname basename readlink mktemp env sort tr wc cut jq sleep python3; do
  path="$(command -v "${tool}" || true)"
  [[ -n "${path}" ]] && ln -s "${path}" "${BIN}/${tool}"
done
cat >"${BIN}/opencode" <<'EOF'
#!/usr/bin/env bash
pwd
EOF
chmod +x "${BIN}/opencode"

ORIGIN="${TMP}/origin.git"
WORK="${TMP}/work"
export MNEMO_WORKTREES="${TMP}/worktrees"
TREE="${MNEMO_WORKTREES}/tweak-t1"

cases=0
ok() {
  cases=$((cases + 1))
  echo "ok    $1"
}
fail() {
  echo "FAIL  $1" >&2
  [[ -n "${2:-}" ]] && echo "      $2" >&2
  exit 1
}

# Run the script under test in the scratch checkout, on the bare PATH. Sets OUT and CODE.
tweak() {
  set +e
  OUT="$(cd "${WORK}" && PATH="${BIN}" "${WORK}/scripts/mnemo/studio-tweak.sh" "$@" 2>&1)"
  CODE=$?
  set -e
}
expect() {
  local name="$1" code="$2" needle="${3:-}"
  [[ "${CODE}" == "${code}" ]] || fail "${name}" "exit ${CODE}, expected ${code}: ${OUT}"
  if [[ -n "${needle}" ]] && ! grep -qF -- "${needle}" <<<"${OUT}"; then
    fail "${name}" "no '${needle}' in: ${OUT}"
  fi
  ok "${name}"
}
g() {
  git -C "${TREE}" "$@" >/dev/null 2>&1
}
lines() {
  seq 1 "$1" | sed 's/^/line /'
}
# Bring the branch of the tweak back to origin/main, clean.
reset_tree() {
  g reset -q --hard origin/main
  g clean -q -fd
}

# --- the scratch repository ------------------------------------------------------------------------------------
git init -q --bare "${ORIGIN}"
git init -q "${WORK}"
git -C "${WORK}" config user.name "check"
git -C "${WORK}" config user.email "check@example.test"
git -C "${WORK}" config commit.gpgsign false
mkdir -p "${WORK}/src/Mnemo" "${WORK}/tests/Mnemo/fixtures" "${WORK}/public/vendor" "${WORK}/scripts/mnemo" "${WORK}/.mnemo/workflows"
echo "module A exposing (a)" >"${WORK}/src/A.elm"
echo "module T exposing (t)" >"${WORK}/tests/T.elm"
echo '{"runs": []}' >"${WORK}/tests/Mnemo/fixtures/runs.json"
echo "<html></html>" >"${WORK}/public/index.html"
echo "/* vendored */" >"${WORK}/public/vendor/lib.js"
echo "# readme" >"${WORK}/README.md"
echo "{ }" >"${WORK}/devenv.nix"
cp "${REPO}/scripts/mnemo/lib.sh" "${REPO}/scripts/mnemo/studio-tweak.sh" "${WORK}/scripts/mnemo/"
cp "${REPO}/.mnemo/workflows/studio-tweak.yaml" "${REPO}/.mnemo/workflows/studio-release.yaml" "${WORK}/.mnemo/workflows/"
git -C "${WORK}" add -A
git -C "${WORK}" commit -q -m "chore: scratch"
git -C "${WORK}" branch -M main
git -C "${WORK}" remote add origin "${ORIGIN}"
git -C "${WORK}" push -q -u origin main

# --- a name that is not a branch name --------------------------------------------------------------------------
tweak prepare "Fix the Header"
expect "a name that is not a branch name is refused" 2 "lower-case letters, digits and hyphens"
[[ ! -e "${MNEMO_WORKTREES}" ]] || fail "a refused name creates nothing" "${MNEMO_WORKTREES} exists"
[[ -z "$(git -C "${WORK}" branch --list 'tweak/*')" ]] || fail "a refused name creates nothing" "a tweak branch exists"
ok "a refused name creates no worktree and no branch"

# --- the worktree and its state ---------------------------------------------------------------------------------
tweak worktree t1
expect "the worktree of a tweak is created" 0 '"branch":"tweak/t1"'
[[ "$(git -C "${TREE}" branch --show-current)" == "tweak/t1" ]] || fail "the worktree is on tweak/t1"
STATE="$(git -C "${WORK}" rev-parse --absolute-git-dir)/mnemo/studio-tweak.state"
grep -qx "name=t1" "${STATE}" && grep -qx "worktree=${TREE}" "${STATE}" && grep -qx "branch=tweak/t1" "${STATE}" \
  || fail "the tweak state names the tweak, its worktree and its branch" "$(cat "${STATE}")"
ok "the tweak state names the tweak, its worktree and its branch"
git -C "${TREE}" config user.name "check"
git -C "${TREE}" config user.email "check@example.test"

# --- two tweaks in one checkout ---------------------------------------------------------------------------------
tweak prepare t2
expect "a second tweak is refused, naming the one in progress" 1 "the tweak t1 is in progress"
[[ ! -e "${MNEMO_WORKTREES}/tweak-t2" ]] || fail "a refused second tweak creates nothing"
ok "a refused second tweak creates nothing"

# --- the rule that bounds a tweak --------------------------------------------------------------------------------
tweak scope t1
expect "scope: nothing changed" 1 "nothing changed"

lines 20 >>"${TREE}/src/A.elm"
lines 20 >"${TREE}/src/B.elm"
lines 20 >>"${TREE}/tests/T.elm"
g add -A
g commit -q -m "feat: two Elm files and a test"
tweak scope t1
expect "scope: two Elm files and a test" 0 "is a tweak (3 files, 60 lines)"

# clean, pushed at its head, conventional subjects
tweak settled t1
expect "settled: a branch that is not pushed is refused" 1 "is not pushed"
g push -q -u origin tweak/t1
tweak settled t1
expect "settled: clean, pushed, conventional and in scope" 0
echo "more" >>"${TREE}/src/A.elm"
tweak settled t1
expect "settled: uncommitted changes are refused" 1 "uncommitted changes"
g add -A
g commit -q -m "wip"
g push -q origin tweak/t1
tweak settled t1
expect "settled: a subject that is not conventional is refused" 1 "not atomic or not conventional: wip"
reset_tree

echo "# changed" >>"${TREE}/.mnemo/workflows/studio-tweak.yaml"
echo "x" >>"${TREE}/src/A.elm"
g add -A
g commit -q -m "feat: a workflow file"
tweak scope t1
expect "scope: a workflow file" 1 ".mnemo/workflows/studio-tweak.yaml: outside src/, tests/, public/ and README.md"
[[ "$(tail -1 <<<"${OUT}")" == "studio-tweak: not a tweak: use openspec-release for this change" ]] \
  || fail "scope: a refusal ends with the advice" "${OUT}"
ok "scope: a refusal ends with the advice to use openspec-release"
reset_tree

echo '{"runs": [1]}' >"${TREE}/tests/Mnemo/fixtures/runs.json"
g add -A
g commit -q -m "fix: a fixture"
tweak scope t1
expect "scope: a fixture of the console API" 1 "tests/Mnemo/fixtures/runs.json: a fixture or a vendored file"
reset_tree

echo "/* changed */" >"${TREE}/public/vendor/lib.js"
g add -A
g commit -q -m "fix: a vendored file"
tweak scope t1
expect "scope: a vendored file" 1 "public/vendor/lib.js: a fixture or a vendored file"
reset_tree

echo "{ pkgs }" >"${TREE}/devenv.nix"
g add -A
g commit -q -m "build: devenv"
tweak scope t1
expect "scope: devenv.nix" 1 "devenv.nix: outside src/, tests/, public/ and README.md"
reset_tree

for n in 1 2 3 4 5 6 7 8 9; do echo "module M${n} exposing (m)" >"${TREE}/src/M${n}.elm"; done
g add -A
g commit -q -m "feat: nine files"
tweak scope t1
expect "scope: too large, 9 files" 1 "9 files changed, the limit is 8"
reset_tree

lines 301 >"${TREE}/src/Big.elm"
g add -A
g commit -q -m "feat: 301 lines"
tweak scope t1
expect "scope: too large, 301 lines" 1 "301 lines added and removed, the limit is 300"
reset_tree

lines 200 >"${TREE}/src/C1.elm"
lines 150 >"${TREE}/src/C2.elm"
lines 50 >"${TREE}/src/C3.elm"
g add -A
g commit -q -m "feat: 400 lines in three files"
tweak scope t1
expect "scope: 400 lines are refused at the default limit" 1 "400 lines added and removed, the limit is 300"
export STUDIO_TWEAK_MAX_LINES=500
tweak scope t1
expect "scope: a raised limit" 0 "is a tweak (3 files, 400 lines)"
export STUDIO_TWEAK_MAX_LINES=many
tweak scope t1
expect "scope: a limit that is not a positive integer is ignored" 1 "the limit is 300"
unset STUDIO_TWEAK_MAX_LINES

# --- what needs GitHub refuses without gh ------------------------------------------------------------------------
for action in pr gate merge; do
  tweak "${action}" t1
  expect "${action}: refused without gh" 2 "gh is not on PATH"
done
for action in pending release; do
  tweak "${action}"
  expect "${action}: refused without gh" 2 "gh is not on PATH"
done

# --- preview ----------------------------------------------------------------------------------------------------
tweak preview nope
expect "preview: no such tweak" 2 "no worktree exists for the tweak nope"

# --- cleanup -----------------------------------------------------------------------------------------------------
tweak cleanup t1
expect "cleanup: removes the worktree, the branch and the state" 0 "removed"
[[ ! -d "${TREE}" ]] || fail "cleanup removes the worktree"
[[ -z "$(git -C "${WORK}" branch --list 'tweak/t1')" ]] || fail "cleanup removes the local branch"
[[ ! -f "${STATE}" ]] || fail "cleanup removes the tweak state"
ok "cleanup: nothing of the tweak is left"
tweak cleanup t1
expect "cleanup: safe to run twice" 0
tweak prepare t2
expect "prepare: after a cleanup the next tweak passes the name and in-progress checks" 2 "gh is not on PATH"

# --- waiting for the checks of GitHub ----------------------------------------------------------------------------
# A stand-in `gh` answers `pr view --json statusCheckRollup --jq FILTER` from numbered files, one per call, so the
# states GitHub goes through after a push are replayed: none, then pending, then a conclusion.
GHBIN="${TMP}/ghbin"
GHDIR="${TMP}/gh"
mkdir -p "${GHBIN}"
cat >"${GHBIN}/gh" <<'EOF_GH'
#!/usr/bin/env bash
filter=""
while [[ $# -gt 0 ]]; do
  if [[ "$1" == "--jq" ]]; then filter="$2"; shift; fi
  shift
done
n="$(cat "${GH_STUB_DIR}/n" 2>/dev/null || echo 0)"
n=$((n + 1))
echo "${n}" >"${GH_STUB_DIR}/n"
file="${GH_STUB_DIR}/${n}.json"
[[ -f "${file}" ]] || file="${GH_STUB_DIR}/last.json"
jq -r "${filter}" "${file}"
EOF_GH
chmod +x "${GHBIN}/gh"
rollup() {
  case "$1" in
    none) echo '{"statusCheckRollup":[]}' ;;
    pending) echo '{"statusCheckRollup":[{"status":"IN_PROGRESS"}]}' ;;
    passed) echo '{"statusCheckRollup":[{"status":"COMPLETED","conclusion":"SUCCESS"}]}' ;;
    failed) echo '{"statusCheckRollup":[{"status":"COMPLETED","conclusion":"FAILURE"}]}' ;;
  esac
}
# checks STATE... : what `wait_checks` prints when GitHub answers these states in turn, the last one for ever.
checks() {
  local i=0 state
  rm -rf "${GHDIR}"
  mkdir -p "${GHDIR}"
  for state in "$@"; do
    i=$((i + 1))
    rollup "${state}" >"${GHDIR}/${i}.json"
    rollup "${state}" >"${GHDIR}/last.json"
  done
  OUT="$(cd "${WORK}" && GH_STUB_DIR="${GHDIR}" PATH="${GHBIN}:${BIN}" MNEMO_CI_POLL=1 MNEMO_CI_GRACE=3 MNEMO_CI_WAIT=4 \
    bash -c 'set -euo pipefail; SCRIPT_NAME=check; ROOT="$PWD"; source scripts/mnemo/lib.sh; wait_checks . 1' 2>&1)"
  CALLS="$(cat "${GHDIR}/n")"
}
checks none none passed
[[ "${OUT}" == "passed" && "${CALLS}" == 3 ]] || fail "wait_checks: no check yet after a push, then passed" "${OUT} after ${CALLS} calls"
ok "wait_checks: no check yet after a push is waited for, then passed"
checks none
[[ "${OUT}" == "none" && "${CALLS}" == 4 ]] || fail "wait_checks: a pull request with no check ends as none after the grace" "${OUT} after ${CALLS} calls"
ok "wait_checks: a pull request with no check ends as none after the grace"
checks pending pending failed
[[ "${OUT}" == "failed" ]] || fail "wait_checks: pending, then failed" "${OUT}"
ok "wait_checks: pending checks are waited for, then failed"
checks pending
[[ "${OUT}" == "pending" && "${CALLS}" == 5 ]] || fail "wait_checks: checks still pending at the limit" "${OUT} after ${CALLS} calls"
ok "wait_checks: checks still pending at the limit are reported pending"
checks passed
[[ "${OUT}" == "passed" && "${CALLS}" == 1 ]] || fail "wait_checks: passed at once" "${OUT} after ${CALLS} calls"
ok "wait_checks: passed checks are read once"

# --- the workflow definitions -------------------------------------------------------------------------------------
ids() {
  sed -n 's/^  - id: //p' "$1" | tr '\n' ' ' | sed 's/ $//'
}
TWEAK_YAML="${REPO}/.mnemo/workflows/studio-tweak.yaml"
RELEASE_YAML="${REPO}/.mnemo/workflows/studio-release.yaml"
[[ "$(ids "${TWEAK_YAML}")" == "context prepare worktree develop pr gate approve merge cleanup" ]] \
  || fail "studio-tweak holds its nine steps in order" "$(ids "${TWEAK_YAML}")"
ok "studio-tweak holds its nine steps in order"
[[ "$(grep -c '^    executor: human$' "${TWEAK_YAML}")" == 1 ]] || fail "studio-tweak has one human step"
ok "studio-tweak has one human step"
grep -q '^    target: studio-tweak-agent$' "${TWEAK_YAML}" || fail "studio-tweak develops with the target studio-tweak-agent"
ok "studio-tweak develops with the target studio-tweak-agent"
if grep -E '^    argv:' "${TWEAK_YAML}" | grep -qE 'openspec|archive|release|tag'; then
  fail "no command of studio-tweak writes an OpenSpec change, a tag or a release" "$(grep -E '^    argv:' "${TWEAK_YAML}" | grep -E 'openspec|archive|release|tag')"
fi
ok "no command of studio-tweak writes an OpenSpec change, a tag or a release"
[[ "$(ids "${RELEASE_YAML}")" == "pending approve release" ]] || fail "studio-release holds pending, approve, release" "$(ids "${RELEASE_YAML}")"
[[ "$(grep -c '^    executor: human$' "${RELEASE_YAML}")" == 1 ]] || fail "studio-release has one human step"
ok "studio-release holds pending, approve (human) and release"

# --- the delegate steps work in the run's worktree, without a wrapper (mnemo-agent-delegates) -------------------
RELEASE_FULL="${REPO}/.mnemo/workflows/openspec-release.yaml"
# step_field FILE STEP : the lines of one step of a workflow file (from its `- id:` to the next one).
step_block() {
  awk -v id="$2" '/^  - id: /{on = ($3 == id)} on' "$1"
}
# Every delegate step that depends on `worktree`, directly or through another step, works in it.
# `proposal` runs before the worktree exists and stays in the checkout.
for def in "${TWEAK_YAML}" "${RELEASE_FULL}"; do
  for step in $(ids "${def}"); do
    block="$(step_block "${def}" "${step}")"
    grep -q '^    executor: delegate$' <<<"${block}" || continue
    [[ "${step}" == proposal ]] && continue
    grep -qF 'cwd: "${worktree.worktree}"' <<<"${block}" \
      || fail "the delegate step ${step} of $(basename "${def}") works in the run's worktree" "no cwd: \"\${worktree.worktree}\""
    grep -qE '^      worktree: worktree$' <<<"${block}" \
      || fail "the delegate step ${step} of $(basename "${def}") has the worktree among its inputs" "no 'worktree: worktree' input"
  done
done
ok "every delegate step that works in a worktree has cwd and the worktree input"
[[ "$(grep -c 'cwd: "\${worktree.worktree}"' "${TWEAK_YAML}" "${RELEASE_FULL}" | tr '\n' ' ')" == "${TWEAK_YAML}:1 ${RELEASE_FULL}:2 " ]] \
  || fail "cwd is on develop of studio-tweak and on develop and review of openspec-release"
ok "cwd is on develop of studio-tweak and on develop and review of openspec-release"
! step_block "${RELEASE_FULL}" proposal | grep -q 'cwd:' || fail "the proposal step stays in the checkout" "it has a cwd"
ok "the proposal step stays in the checkout"
[[ ! -e "${REPO}/scripts/mnemo/agent.sh" ]] || fail "scripts/mnemo/agent.sh does not exist"
ok "scripts/mnemo/agent.sh does not exist"
if grep -rqF 'agent.sh' "${TWEAK_YAML}" "${RELEASE_FULL}" "${REPO}/README.md" "${REPO}/.mnemo/README.md"; then
  fail "no workflow or README names agent.sh" "$(grep -rnF 'agent.sh' "${TWEAK_YAML}" "${RELEASE_FULL}" "${REPO}/README.md" "${REPO}/.mnemo/README.md")"
fi
ok "no workflow or README names agent.sh"
for target in studio-agent studio-tweak-agent; do
  snippet="$(awk -v t="  ${target}:" '$0 == t {on = 1; print; next} on && /^  [^ ]/ {on = 0} on && /^```/ {on = 0} on' "${REPO}/README.md")"
  grep -qF 'argv: [opencode, run, --auto, --format, json, --model,' <<<"${snippet}" \
    || fail "the README delegate ${target} runs opencode with --format json" "${snippet}"
  grep -qF 'answer_from: assistant_text' <<<"${snippet}" \
    || fail "the README delegate ${target} reads the assistant text" "${snippet}"
done
ok "the README delegates run opencode --format json and read answer_from: assistant_text"

echo "OK: ${cases} cases of the tweak lane"
