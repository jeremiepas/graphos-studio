#!/usr/bin/env bash
# `mnemo-workbench` 2.1: the Mnemo entry is a second Elm program, and the page
# it ships starts `Elm.Mnemo.Main` on the `app` node. A missing or renamed entry
# fails this check before the console serves a blank page.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR/.."

test -f src/Mnemo/Main.elm || { echo "missing src/Mnemo/Main.elm" >&2; exit 1; }
test -f public/mnemo/index.html || { echo "missing public/mnemo/index.html" >&2; exit 1; }
test -f public/mnemo/boot.js || { echo "missing public/mnemo/boot.js" >&2; exit 1; }

grep -q 'src="mnemo.js"' public/mnemo/index.html \
  || { echo "public/mnemo/index.html does not load mnemo.js" >&2; exit 1; }
grep -q 'src="boot.js"' public/mnemo/index.html \
  || { echo "public/mnemo/index.html does not load boot.js" >&2; exit 1; }
grep -q 'Elm.Mnemo.Main.init' public/mnemo/boot.js \
  || { echo "public/mnemo/boot.js does not start Elm.Mnemo.Main" >&2; exit 1; }
grep -q 'getElementById("app")' public/mnemo/boot.js \
  || { echo "public/mnemo/boot.js does not mount on #app" >&2; exit 1; }

# `mnemo-space-chat`: the chat reads its Server-Sent Events through
# chat-stream.js, which boot.js hands the request to.
test -f public/mnemo/chat-stream.js || { echo "missing public/mnemo/chat-stream.js" >&2; exit 1; }
grep -q 'src="chat-stream.js"' public/mnemo/index.html \
  || { echo "public/mnemo/index.html does not load chat-stream.js" >&2; exit 1; }
grep -q 'MnemoChatStream' public/mnemo/boot.js \
  || { echo "public/mnemo/boot.js does not use MnemoChatStream" >&2; exit 1; }
# No eval, no innerHTML: a frame is data.
if grep -nE 'eval\(|new Function|innerHTML|outerHTML|document\.write' public/mnemo/chat-stream.js public/mnemo/boot.js; then
  echo "chat-stream.js / boot.js must not use eval or innerHTML" >&2
  exit 1
fi

echo "OK: public/mnemo/index.html starts Elm.Mnemo.Main on #app"
