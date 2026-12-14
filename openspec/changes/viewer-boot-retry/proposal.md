## Why

`graphos serve` builds one `/api/payload` at a time and answers a request that arrives meanwhile with 503 and `Retry-After`. Two remote-mode tabs restored at browser start then leave one page on "another graph payload is being built; retry shortly" until a manual reload. Separately, `graphosViewer.ready()` answers `false` when it is asked before `viewer.js` has started its boot (view-selector.js loaded first, or injected while viewer.js is pending), so the view selector stays inert for good. Both were review nits of graphos-studio#44 / Graphos#407 (issue #45).

## What Changes

- A remote boot that gets 503 from the payload endpoint waits for the answer's `Retry-After` (seconds or an HTTP date; 5 s when absent or unreadable, capped at 30 s) and retries, up to 3 times. While it waits the page says the server is building another payload and when it retries. After the third retry it shows the server's message, as today.
- Other refusals (404, 413, other statuses), an unreachable server and malformed answers are not retried; their messages are unchanged.
- `graphosViewer.ready()` returns one promise created when `viewer.js` loads and settled by the boot, so a caller that asks before the boot has started still gets the real outcome.
- `viewer.js` boots at once when it runs after `DOMContentLoaded` (injected script), instead of waiting for an event that will not come.
- `view-selector.js` that runs before `graphosViewer` exists queues its start; `viewer.js` runs it once its API is defined.
- Node tests cover 503 then 200, 503 four times, `Retry-After` parsing, `ready()` before the boot, and the selector loaded before the viewer.

## Capabilities

### New Capabilities

- none

### Modified Capabilities

- `static-viewer-boot`: (introduced by the in-flight change `viewer-remote-boot`) gains a bounded retry of a busy payload and a boot outcome that does not depend on script order.

## Impact

- **Code**: `assets/viewer/viewer.js` (payload request, boot promise, boot start), `assets/viewer/view-selector.js` (start before the viewer exists).
- **Tests**: `tests/viewer/harness.mjs` gains a timer option, scripts run before `viewer.js`, `document.readyState` and a deferred `DOMContentLoaded`; `tests/viewer/boot-retry.test.mjs` is new.
- **Depends on**: the 503 + `Retry-After` of Graphos `viewer-remote-payload` (Graphos#407). An older server never answers 503, so nothing changes against it.
