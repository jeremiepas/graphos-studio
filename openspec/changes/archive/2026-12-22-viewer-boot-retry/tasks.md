## 1. Busy payload retry

- [x] 1.1 `retryAfterSeconds(response)`: delta-seconds or HTTP date, 5 s default, 30 s cap; verify with the `Retry-After` parsing test in `tests/viewer/boot-retry.test.mjs`
- [x] 1.2 `requestPayload(url, retries)`: on 503 with fewer than 3 retries, show the waiting message, wait, retry; otherwise the existing messages; verify with the 503-then-200, 503×4, retry-then-unreachable and not-retried tests

## 2. Boot outcome independent of script order

- [x] 2.1 Create `bootPromise` as a deferred at script load, settled once by `startBoot()`; `ready()` returns it; verify with the `ready()` before `DOMContentLoaded` test
- [x] 2.2 Start the boot at once when `document.readyState` is not `loading`; verify with the injected-scripts test
- [x] 2.3 `view-selector.js` queues its `init` on `window.graphosViewerQueue` when `graphosViewer` is missing, and `viewer.js` drains the queue at its end; verify with the selector-before-viewer tests (active after a boot, inert after a failed one)

## 3. Harness and checks

- [x] 3.1 Harness options: `setTimeout`, `scriptsBefore`, `readyState`, `domContentLoaded` / `fireDomContentLoaded()`, and `createElement` / `appendChild` for the selector's options; verify the existing viewer suites still pass
- [x] 3.2 Run `.scripts/viewer-check.sh` and the other studio CI steps and verify they pass
