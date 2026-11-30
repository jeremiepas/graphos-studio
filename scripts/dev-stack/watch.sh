#!/usr/bin/env bash
# Rebuild both bundles when an Elm source changes (`devenv shell -- studio-watch`).
#
#   public/studio.js        from src/Main.elm        the graph Studio
#   public/mnemo/mnemo.js   from src/Mnemo/Main.elm  the Mnemo page
#
# The builds are not optimized: they are for a browser refresh while editing.
# `devenv up`, CI and `studio-tweak.sh preview` each make their own optimized
# build. A build that fails prints the compiler's output and leaves the bundle
# of the last successful build in place (`elm make` writes only on success);
# the watcher goes on. It starts no server and stops none.
set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

cd "$REPO_ROOT"

build_one() {
  local entry="$1" output="$2"
  if elm make "$entry" --output="$output" >/dev/null; then
    note "$(date '+%H:%M:%S') built $output"
  else
    note "$(date '+%H:%M:%S') NOT built $output (the last good bundle stays)"
  fi
}

build_all() {
  build_one src/Main.elm public/studio.js
  build_one src/Mnemo/Main.elm public/mnemo/mnemo.js
}

if [[ "${1:-}" == "--once" ]]; then
  build_all
  exit 0
fi

command -v watchexec >/dev/null || die "watchexec is not on PATH (enter devenv shell)"

build_all
note "watching src/ and elm.json; Ctrl-C stops"
exec watchexec --watch src --watch elm.json --exts elm,json --debounce 300ms --postpone -- "$0" --once
