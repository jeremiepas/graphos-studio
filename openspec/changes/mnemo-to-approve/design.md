## Context

`GET /api/approvals` (poc-graphos `console-approvals`) answers `{approvals, count, spaces, digest}`; each
item carries its facts, `unavailable.<field>` reasons and an `approve` descriptor
`{method, path, body_kind, body, headers, select_space, available, reason}`. The studio's other write
views (Deliveries, Configuration) already follow the same rules: a failed read keeps the last answer
stale, a `404` means "not served", nothing is shown as written before the console answered.

## Decisions

1. **Send the descriptor, do not rebuild the write.** `ApprovalData.requestsFor` turns `approve` into
   requests: method and path as given, body by `body_kind` (`form` -> `by=<name>`, `json` -> `{"by": ...}`),
   `Accept: application/json`, and the session's CSRF token (the descriptor only names it). It builds
   nothing when `available` is false, the method is not `POST`, the body kind is unknown, or the path is
   not a path of this console (`//host`, `scheme://`), so the token never leaves the console.
2. **`select_space` then approve, then restore.** The console writes in the session's space, so the
   studio posts `select_space` first. Afterwards it posts the session's own space back (best effort, the
   answer is not needed) so the page the person is on does not change under them; the list is then read
   again. This is one extra write the descriptor does not name, and it is the one the person did not ask
   for; it is skipped when the descriptor has no `select_space`.
3. **The count is read on every poll.** The nav shows the number whatever view is open, so approvals are
   polled with the runs, not only while the view is open. A `404` stops the polling; *Retry* asks again.
4. **State in its own module.** `Mnemo.Approvals` holds the last answer (`Loading | NotServed | Loaded |
   Stale`) and one control per item (`Waiting | SelectingSpace | Sending | Sent | GivenElsewhere`) with a
   notice. A `digest` equal to the shown one redraws nothing. After a `2xx` the control is `Sent` until
   the next read, which drops the item if it is gone, and re-opens it if the console still lists it.
5. **Refusals are shown on the card.** The `409` body names who gave it first; other statuses show the
   console's message. The refusal decoder is the one the deliveries view uses (`approvalRefusalFrom`).
6. **No refuse, no summary generation.** `refuse` is `null` for every gate: the card shows "Refusing is
   not available" with the console's reason and builds no button. A non-null `summary` is shown under a
   *generated* badge.
7. **Links are http(s) or console paths only.** GitHub links are used only when they start with `http://`
   or `https://`; console links only when they start with one `/`. Anything else is text.

## Risks

- The restore of the session's space is a second write; if it fails the console keeps the other space
  selected until the next selection. The page's own session value is never changed by an approval.
- Another tab of the same session that selects a space between the select and the approve would make the
  approval land in that space; the descriptor has the same window.
