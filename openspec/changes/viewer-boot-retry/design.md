## Context

See proposal.md for the motivation. `loadRemotePayload()` (viewer-remote-boot) makes one request and turns every non-2xx answer into a message. `bootPromise` was assigned in a `DOMContentLoaded` listener, and `graphosViewer.ready()` returned `bootPromise || Promise.resolve(false)`. The view selector waits on `ready()` before it reads the catalog or a pending `v=` view.

## Goals / Non-Goals

**Goals:**

- A busy server costs the reader a short wait, not a reload.
- `ready()` reports the boot outcome whatever the order of the two scripts and of their `DOMContentLoaded` listeners.

**Non-Goals:**

- Retrying anything but 503: a 413 or 404 will not change by waiting, and an unreachable server is a configuration problem the message already names.
- Unbounded polling, or a retry after the page has shown its final message (a reload still works).

## Decisions

### D1 — Retry only 503, at most 3 times, after `Retry-After`

The one transient refusal of `/api/payload` is the build slot (503 + `Retry-After: 5`). The viewer retries it after the delay the server asks for, read as delta-seconds or an HTTP date (a value with a day and month name; `Date.parse` alone also accepts `-3`). Absent or unreadable falls back to 5 s, graphos serve's own value; any value is capped at 30 s so a misconfigured header cannot leave the page waiting for minutes. Three retries cover two or three tabs restored together (each build is a few seconds) and bound the wait to 90 s at worst.

*Alternatives:* exponential backoff without `Retry-After` (ignores what the server says); retry every non-2xx (a 413 would wait for nothing).

### D2 — A deferred `bootPromise` created at script load

`bootPromise` is a promise created when `viewer.js` is evaluated, with its resolver kept; `startBoot()` runs `bootViewer()` once and settles it with the outcome (a throw settles it `false` through `bootFailed`). `ready()` returns that promise, so it is the same object before and after the boot starts. `browser-smoke.mjs` keeps awaiting `bootPromise`.

*Alternative:* the selector polls `ready()` until it stops returning the fallback; that keeps the race and adds a timer.

### D3 — Boot when the script runs late, and a start queue for the selector

`DOMContentLoaded` fires once: a `viewer.js` injected after it would never boot, and the deferred promise would never settle. The viewer therefore starts at once when `document.readyState` is no longer `loading`. A `view-selector.js` that runs before `graphosViewer` exists (it is the later script that defines it) pushes its `init` onto `window.graphosViewerQueue`; `viewer.js` drains the queue at its end, once the API and `bootPromise` exist. Graphos emits `viewer.js` first, so the queue is empty in the documents it writes today.

*Alternative:* a custom DOM event; it needs `dispatchEvent` support in every harness and adds nothing a plain array does not.

## Risks / Trade-offs

- [A page waits up to 90 s before it shows a busy server's message] → the message during the wait says what is happening and when it retries; the reader can reload at any time.
- [Several tabs retrying on the same `Retry-After` collide again] → each build releases the slot when its answer is sent, so the tabs are served one per round; three rounds cover the realistic case (tabs restored together), and the last one still shows the server's message.
