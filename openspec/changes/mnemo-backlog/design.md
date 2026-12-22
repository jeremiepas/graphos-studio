## Context

`GET /api/workflows/backlog` (poc-graphos `console-workflow-backlog`) answers `{counts, workflows, digest}`.
Each entry carries `workflow`, `description`, `available`, `params`, `reason`, `source` (`{path}` or
`null`), `change`, `created`, `runs` (counts by status and `total`), `last_run`, `never_started`,
`all_cancelled`, `requires` (each with `passed` and `last_status`), `blocked` and `queued_by`. The console
does not sort and `counts` ignores its own filters. The studio's other views already follow the same rules:
a failed read keeps the last answer stale, a `404` means "not served", nothing is shown as written before
the console answered.

## Decisions

1. **One unfiltered read, filtered in the page.** The console can filter (`?never_started=1`,
   `?all_cancelled=1`), but the nav count and the toggle both need the whole answer, and a filter change
   would otherwise show an empty or stale list until a second read. The page reads the route without a
   query and `Data.visible` keeps the rows: never started, never started or all cancelled, or all.
2. **The order is the page's.** `Data.sorted` puts unblocked before blocked, then the oldest `created`
   (ISO-8601 strings compare as times), a workflow with no found date after the dated ones, and keeps the
   console's configuration order for ties (`List.sortWith` is stable).
3. **Start and Queue are the New proposal write.** Both send `POST /api/runs` with `X-CSRF-Token`, the
   `by` of the shared name field and the parameters in declared order; `Api.queueBody` is the start body
   plus `"queue": true`. Only the answer differs: a queued `202` has `"launch": null`, so the backlog
   decodes `{run.key, run.status, launch?}` (`Data.startedDecoder`) and leaves `NewProposal`'s
   `StartAnswer`, whose `launch` is required, unchanged. A start from the backlog does not take over the
   thread: it shows the run on the card with an *Open the run* button.
4. **Disabled with a reason, never hidden.** `Backlog.actionBlocked` gives the first reason in this order:
   the console's `available: false` with its `reason`; a prerequisite that has not passed (the console
   allows starting a blocked workflow, the page does not offer it, as the issue asks); a write in flight;
   an empty name; a blank parameter. The rows are not refused by the page for any other reason: the
   console decides.
5. **Blocked text from `requires`.** `blocked by hlib-build-c (last run cancelled)` or `(never run)` is
   built from the entries with `passed: false`. `queued_by` is shown as information and never blocks.
6. **The last run links into the Runs view.** `OpenBacklogRun` switches to *Runs* and selects the run, as
   a click in the list does; if leaving the current view is refused (unsaved configuration edits) nothing
   is selected.
7. **State in its own module.** `Mnemo.Backlog` holds the last answer (`Loading | NotServed | Loaded |
   Stale`), the filter (kept across space changes, the rest is dropped), the typed parameters per row and
   the last outcome per row (`Working | Done | Refusal | Unreached`). A `digest` equal to the shown one
   redraws nothing. After a `202` or a refusal the list is read again; the row leaves the never-started
   list when the console no longer reports it so.
8. **The count is read on every poll.** A `404` stops the polling; *Retry* asks again. The route reads
   every run of the space, so the cost is the run list's, and it shares its cadence.

## Risks

- A workflow can leave the backlog between the read and the click; the console then answers on the
  state it has (for example `409` for a live run) and the card shows it.
- `source` and `created` are found by name on the console and may be `null`; the card says so instead of
  hiding the line.
