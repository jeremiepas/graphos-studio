## Context

Approving a library proposal starts a dev workflow that works on a draft pull request of the dependent: it spends
agent time and writes to a repository. The studio is where a person decides, so the page must make an approval a
deliberate act and must never send one by itself.

## Decisions

1. **An approval is two clicks and a name.** *Approve…* only opens the form, which says which workflow it starts;
   the request is sent by **Approve and start**, enabled when a name is typed and no request is in flight. The
   page sends nothing on load, on poll or when the Backlog is read.
2. **The console's answer is the record.** A `200` proposal replaces what the page knew; a `409` carrying a
   `proposal` (decided elsewhere) does the same. The page never edits a status by itself. After a decision the
   approvals and the Backlog are read again.
3. **A failed start stays waiting.** A `502` carrying a proposal means the approval is recorded but the dev
   workflow did not start. The card stays in To approve with the console's words and offers **Retry the start…**,
   which sends the approval again; the console retries only the start. Refuse is not offered then: the proposal is
   already approved.
4. **Links are checked.** A release or pull request address is a link only when it starts with
   `https://github.com/`, has a path and no blank; otherwise it is text. Links open in a new tab with
   `rel="noopener noreferrer"`.
5. **Tolerant decoders.** `id`, `library`, `dependent` and `status` are needed; other fields default; a proposal,
   a candidate or a watched library that does not decode is left out of its list (one bad item must not hide the
   To approve page); an unknown status is shown as text and offered no control. A console older than API v6 has
   no `library_proposals` and no route: the blocks are absent.
6. **To approve keeps its count.** The proposals are a separate block under the approvals, as in the console's
   answer; the nav count and the empty state of the approvals are unchanged.
7. **One table style.** The candidates are a table (file, replaced by, risk, tests) with the same rules as the
   held-runs table, in a scrolling wrapper and with long paths allowed to wrap, so a narrow screen does not scroll
   the page sideways.
