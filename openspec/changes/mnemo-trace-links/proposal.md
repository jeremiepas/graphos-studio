## Why

The Trace section of the node view links the console's `/step-runs/<key>` page, which shows the recorded
transcript, not the distributed trace. The trace exists in Grafana and Tempo (`LensTracer` sends one OTLP
trace per run), but a person cannot open it from the page, nor copy its id, and nothing says whether the trace
sinks work. jeremiepas/graphos-studio#64 asks for the link, #65 for a trace panel with the sink health.

The backend is merged: poc-graphos #128 (`console-trace-links`) adds `trace_id`, `span_id` and `grafana_url` to
`GET /api/step-runs/<key>`, serves `GET /api/trace/health`, and lists `trace.dir` and
`trace.grafana.url_template` among the `trace.*` leaves of `GET /api/config`. This change is the studio side.

## What Changes

- **The Trace section shows the trace id**, copyable, and **Open in Grafana** (new tab,
  `rel="noopener noreferrer"`) when `grafana_url` is an absolute `http(s)` URL. A malformed or relative address
  is refused with a visible reason and never becomes a link. The console's step-run page stays, renamed
  **Open the transcript**. A console older than `console-trace-links` omits the three fields and the section
  looks as before.
- **A Trace health panel in the Configuration page**, above the `trace` section: mode, directory, byte caps,
  retention, each sink (Lens, collector) configured or not with its last success and last failure and the
  console's reason, and whether Grafana is configured. It says in words that the results are those of the
  answering process and that "no push seen by this console" is not "healthy". A `404` shows "This console does
  not report trace health yet".
- **The `trace.*` leaves are edited by the existing editor** (preview, then apply), now including `trace.dir`
  and `trace.grafana.url_template`. The page checks the template rule before Preview, matching the console's.
- **Fixtures from mnemo**: `step-run.json`, `step-run-grafana.json` and `trace-health.json` are byte copies in
  `tests/Mnemo/fixtures/console-trace/`, checked by `.scripts/fixture-drift-check.sh`.

Not in this change: probing Grafana or Tempo from the page; a health history; building the Grafana address in
the page (the console builds it from the template and the two derived ids); choosing the homelab's real
template, which is a configuration decision, not code.

## Capabilities

### New Capabilities

- `mnemo-trace-links`: the trace id and Grafana link of a step run, the trace health panel and the template rule.

### Modified Capabilities

None.

## Impact

- New: `src/Mnemo/TraceLink.elm` (address checks), `src/Mnemo/TraceHealth.elm` (decoder), 
  `src/Mnemo/TraceHealthView.elm`, `tests/Mnemo/TraceLinksTest.elm`, the `console-trace` fixtures.
- Changed: `Mnemo.Decode` (`StepRunDetail` gains `traceId`, `spanId`, `grafanaUrl`), `Mnemo.Api`
  (`getTraceHealth`), `Mnemo.State`, `Mnemo.NodeView`, `Mnemo.ConfigView`, `Mnemo.Config` (template rule),
  README, and the scripts `fixture-drift-check.sh` and `mnemo-fixture-check.sh`.
- No new Elm package. No credential: the page reads no key, address of a sink or token; the console sends none.
