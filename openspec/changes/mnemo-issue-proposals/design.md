## Context

The console's write routes create a GitHub issue, which is outward-facing and not idempotent. The studio is the
only place a person decides, so the page must make a creation a deliberate act and must not be able to send one by
itself.

## Decisions

1. **A creation is two clicks and a name.** *Create…* only opens the form and reads the similar issues; the request
   is sent by the form's own button, enabled when the name is typed and the similar read has settled. The page
   sends nothing on load, on poll or on a step-run read.
2. **`acknowledge_similar` only after the person saw the similar issues, or could not.** The body carries it when
   the form shows at least one similar issue, or when the similar read failed (the console refuses a creation whose
   search failed until a person says so). The button then says "Create anyway". A `409` with `similar` (they
   appeared after the read) replaces the list and moves the form to that state. A form with no similar issue sends
   `{"by"}` alone.
3. **The console's answer is the record.** A `200` proposal (created or discarded) replaces what the page knew, a
   `409` carrying a `proposal` (decided elsewhere) does the same and shows its words; the page never edits a
   status by itself. After a decision the approvals are read again.
4. **Links are checked.** An issue address is a link only when it starts with `https://github.com/` and has a path
   and no blank; otherwise it is text. Links open in a new tab with `rel="noopener noreferrer"`.
5. **Tolerant decoders.** `id`, `repo`, `title` and `status` are needed; other fields default; a proposal that does
   not decode is left out of its list (one bad item must not hide the To approve page); an unknown status is shown
   as text and offered no control. A console older than API v3 has no `issue_proposals` and no route: the section is
   absent, or says the console does not serve it.
6. **To approve keeps its count.** The proposals are a separate block under the approvals, as in the console's
   answer; the nav count and the empty state of the approvals are unchanged.
7. **No new styles.** The cards reuse the approval card and inspector classes, so the design-token tests are
   untouched.
