## Purpose

Open a step run's trace in Grafana from the node view, and show the health of the trace sinks beside the trace
settings of the Configuration page.

## ADDED Requirements

### Requirement: The Trace section SHALL show the trace id and a Grafana link

The Trace section of the node view SHALL show the `trace_id` of the step run with a copy action whenever the
console answers one, and SHALL show "Open in Grafana", opening in a new tab with `rel="noopener noreferrer"`,
when `grafana_url` is an absolute `http://` or `https://` URL with a host and no blank. The section MUST NOT
build the address itself and MUST NOT make a link of any other value. The console's step-run page SHALL stay as
"Open the transcript".

#### Scenario: A configured template

- **WHEN** the console answers a `trace_id` and an absolute `https` `grafana_url`
- **THEN** the section shows the id with a copy action and an "Open in Grafana" link to that URL in a new tab

#### Scenario: No template

- **WHEN** the console answers a `trace_id` and a `null` `grafana_url`
- **THEN** the section shows the id, says there is no Grafana link and why, and offers no Grafana link

#### Scenario: A malformed or relative address

- **WHEN** `grafana_url` is `/explore?t=1` or `javascript:alert(1)`
- **THEN** the section shows no Grafana link, states the reason, and still shows "Open the transcript"

#### Scenario: An older console

- **WHEN** the answer has no `trace_id`, `span_id` or `grafana_url`
- **THEN** the section shows no id and no Grafana line, and keeps the transcript link

### Requirement: The Configuration page SHALL show the health of the trace sinks

The Configuration page SHALL show, above the `trace` section, the answer of `GET /api/trace/health`: the mode,
directory, byte caps and retention, whether each sink and Grafana is configured, and for each configured sink the
time of its last success and the time and reason of its last failure. It MUST say in words that the results are
those of the console process that answered, and MUST show a `null` result as "no push seen by this console", never
as healthy. A `404` SHALL show "This console does not report trace health yet" without hiding the editor.

#### Scenario: Nothing was pushed

- **WHEN** a sink is configured and its `last_success` and `last_failure` are `null`
- **THEN** the panel says "no push seen by this console" for it and states that this is not a healthy result

#### Scenario: A failed push

- **WHEN** the collector's `last_failure` is `{at, error}`
- **THEN** the panel shows the time and the console's reason for the collector, and its last success when there is one

#### Scenario: An older console

- **WHEN** `GET /api/trace/health` answers `404`
- **THEN** the panel says the console does not report trace health yet and the configuration editor is unchanged

### Requirement: The editor SHALL check the Grafana template before Preview

The configuration editor SHALL refuse a `trace.grafana.url_template` draft that is not an absolute `http://` or
`https://` URL containing `{trace_id}`, or that names a placeholder other than `{trace_id}` and `{span_id}`,
SHALL show the reason on the leaf, and MUST NOT enable Preview while the draft is refused. `trace.dir` and the
other `trace.*` leaves SHALL be edited through the same preview and apply flow as every leaf.

#### Scenario: A relative template

- **WHEN** a person types `/explore?t={trace_id}` in `trace.grafana.url_template`
- **THEN** the leaf shows "must start with http:// or https://" and Preview is disabled

#### Scenario: A good template

- **WHEN** a person types `https://grafana.example/explore?t={trace_id}&s={span_id}`
- **THEN** the draft is accepted and Preview is enabled
