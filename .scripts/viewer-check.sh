#!/usr/bin/env bash
# Checks of the static HTML viewer (assets/viewer/): the script parses, and the
# node test suite in tests/viewer/ passes. The suite runs viewer.js in a node
# `vm` against a fake DOM, history and vis-network stub (no browser, no
# network): hash codec, restore precedence, history push/replace, breadcrumb,
# keyboard map, shortest path, CSS class coverage, and the view selector with
# the viewer's payload replacement (json-graph-web-view), and the boot retry
# and script-order independence (viewer-boot-retry); and the Mnemo chat stream
# reader (public/mnemo/chat-stream.js, mnemo-space-chat).
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
cd "${REPO}"

node --check assets/viewer/viewer.js
node --check assets/viewer/view-selector.js
node --check public/mnemo/chat-stream.js
node --check public/mnemo/boot.js
node --test tests/viewer/*.test.mjs
