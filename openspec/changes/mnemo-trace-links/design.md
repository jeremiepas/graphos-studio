## Context

`GET /api/step-runs/<key>` now answers `trace_id` (32 hex), `span_id` (16 hex) and `grafana_url` (a string, or
`null`), and `GET /api/trace/health` answers the settings and the last push of each sink (poc-graphos #128). The
step-run `page` is unchanged and still shows the transcript.

## Decisions

1. **The page never builds the address.** It uses `grafana_url` as the console built it from
   `trace.grafana.url_template` and the two derived ids. It still checks the string before making a link:
   absolute `http://` or `https://`, a host, no blank. Anything else (a relative path, `//host`, `javascript:`)
   is refused with a reason shown in the section, and the transcript link stays. Issue #64 said the link falls
   back to the console page; the transcript link is always shown, so the fallback is that link, not a swap.
2. **Two links, two names.** "Open the trace" meant the transcript page; with Grafana it would be ambiguous.
   They become "Open in Grafana" and "Open the transcript".
3. **The id is shown whenever the console sends it**, with the copy port the page already uses, so a person
   can paste it into Grafana when no template is set. Without a template the section says why there is no link.
4. **Older consoles keep working.** The three fields decode as optional; with none of them the section shows no id
   and no Grafana line.
5. **Health belongs to the configuration page.** The panel is rendered above the `trace` section, so it exists
   where the settings are edited, and reads `GET /api/trace/health` whenever the page opens (and on Refresh).
   It is separate state (`TraceHealth.Load`) from the config editor, so a `404` there never hides the editor.
6. **`null` is not healthy.** `last_success` and `last_failure` are `null` until this console process pushed.
   The panel says "no push seen by this console" and states the process scope in a notice; it has no green state
   for a sink, only "configured" and the console's own results. Unknown sinks the console may add later are
   listed after `lens` and `collector`.
7. **The template rule runs twice.** `Config.setDraft` applies `TraceLink.validateTemplate` to
   `trace.grafana.url_template`, the rule of `Domain/TraceLink.hs` (absolute http(s), `{trace_id}` present, no
   placeholder besides `{trace_id}` and `{span_id}`), so an invalid value blocks Preview with the reason; the
   console validates again in preview and apply, and stays the authority. An empty value is refused too: to
   remove the key use Reset to default.
8. **No restart claim.** The console reads `trace.*` at start, so the panel says an applied value shows after a
   restart; the editor's own restart scope text is unchanged.
