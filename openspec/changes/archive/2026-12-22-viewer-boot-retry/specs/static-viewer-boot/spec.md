## ADDED Requirements

### Requirement: Retry a busy payload endpoint

When the payload request of a remote-mode boot is answered with HTTP 503, the viewer SHALL wait for the delay named by the answer's `Retry-After` header and request the payload again, at most 3 times.
- `Retry-After` SHALL be read as a number of seconds or as an HTTP date; when it is absent or unreadable the delay SHALL be 5 seconds, and any delay SHALL be capped at 30 seconds.
- While it waits, the page SHALL say that the server is building another payload and when it will retry.
- When the third retry is answered with 503 again, the page SHALL show the server's message as for any other refusal.
- No other answer (another HTTP status, an unreachable server, a body that is not a payload) SHALL be retried.

#### Scenario: Busy once, then served

- **WHEN** the payload request is answered 503 with `Retry-After: 1`, and the next request with the payload
- **THEN** the page says it is retrying in 1 s, requests the payload again after 1 second, and boots the graph

#### Scenario: Still busy after the retries

- **WHEN** the payload request is answered 503 four times in a row
- **THEN** the viewer makes four requests and then shows the server's error message in place of the graph

#### Scenario: Other refusals are final

- **WHEN** the payload request is answered 413, 404 or 500
- **THEN** the viewer makes no second request and shows the reason at once

### Requirement: Boot outcome independent of script order

`graphosViewer.ready()` SHALL return the same promise from the moment `viewer.js` has run, settled true once the pipeline graph has booted and false once the page shows why it cannot; it SHALL NOT settle before the boot has finished. The viewer SHALL start its boot when it runs after `DOMContentLoaded`. A view selector started before the viewer's API exists SHALL start once the viewer has run.

#### Scenario: Selector loaded before the viewer

- **WHEN** `view-selector.js` is loaded before `viewer.js` and asks `ready()` before the boot has started
- **THEN** once the pipeline graph has booted the selector reads the view catalog and shows itself

#### Scenario: Scripts injected after the page has loaded

- **WHEN** `view-selector.js` and then `viewer.js` run after `DOMContentLoaded`
- **THEN** the viewer boots without waiting for an event, and the selector becomes active once it has

#### Scenario: Failed boot

- **WHEN** the boot fails
- **THEN** `ready()` settles false and the selector stays inert
