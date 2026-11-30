#!/usr/bin/env bash
#
# The delegate targets of the graphos-studio space.
#
#   agent.sh                 `studio-agent`: the steps of `openspec-release`
#   agent.sh studio-tweak    `studio-tweak-agent`: the development of a tweak
#
# mnemo gives the card on standard input. The proposal step of a release runs in
# the main checkout; the development and review steps must run in the worktree
# its workflow recorded, so this wrapper enters it when it exists. The argument
# names the state file to read (`<git dir>/mnemo/<name>.state`, a line
# `worktree=<path>`): a tweak has its own, so it never enters the worktree of a
# release in progress, nor a release that of a tweak.
# The model is the one the space config names.

set -euo pipefail

NAME="${1:-openspec-release}"
case "${NAME}" in
  openspec-release | studio-tweak) ;;
  *)
    echo "agent.sh: unknown state '${NAME}' (openspec-release or studio-tweak)" >&2
    exit 2
    ;;
esac

STATE="$(git rev-parse --absolute-git-dir)/mnemo/${NAME}.state"

if [[ -f "${STATE}" ]]; then
  TREE="$(sed -n 's/^worktree=//p' "${STATE}" | head -1)"
  if [[ -n "${TREE}" && -d "${TREE}" ]]; then
    cd "${TREE}"
  fi
fi

exec opencode run --auto --model "${MNEMO_STUDIO_MODEL:-litellm/ollama-cloud/deepseek-v4.1-flash}"
