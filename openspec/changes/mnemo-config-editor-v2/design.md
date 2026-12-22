## Context

poc-graphos #122 answers `GET /api/config` with `hash`, `read_only` and, per leaf, `path` (array), `path_text`,
`type` and `enum`. Preview and apply take `fields` as `{path: [..], value}` / `{path: [..], remove: true}` and
`hash`; they answer `409 {error, hash}` for a stale hash and `422 {error, errors, in_place: false}` for an edit
that cannot be placed without rewriting the file.

## Decisions

1. **A leaf is its segments.** `Leaf.segments` is the address sent; `Leaf.path` is `path_text`, the key the page
   uses for drafts and element ids. Records group by the second segment, so a dotted name is one record.
   *Rejected:* escaping dots in a string path (the contract rejected it too).
2. **The read stays tolerant, the write does not.** A string `path` is split on dots, and a missing `type`, `enum`,
   `hash` or `read_only` falls back to the previous inference. The write always uses the list form of `fields`,
   which an older console does not accept, so an older console is read-only in effect. *Rejected:* a second
   body shape for older consoles: the console and the studio ship together.
3. **No re-read.** The hash replaces it: it is sent with preview and apply, and the console checks it twice (before
   planning and before the rename). A body without a hash is only sent to a console that sent none.
4. **Reset is a removal.** For a leaf the file sets (`source` `file`) with a non-null default the draft is
   `remove: true` and shows the default; a leaf that already shows its default just goes back to it.
5. **Records are staged, not written.** *Add* stages `{path: [section, name], value: {leaf: value, ..}}` (a source
   takes the next index); *Remove* stages `{path: [section, name], remove: true}`. Both ride the same preview and
   apply as leaf edits, in the order edits, additions, removals, with removals from the highest index down so one
   removal never moves the item another names. The leaves an *Add* form asks for are a small table of the studio
   (`profiles`: url, model, request_size, reserved_output, card_cap; `delegates`: argv; `sources`: name, url)
   because the console's leaf table does not say which are required; the preview shows what validation still
   misses. *Rejected:* deriving them from an existing record (a leaf with no default is not always required).
6. **Not in place is its own phase.** `422` with `in_place: false` is `NotInPlace reason`, not `Refused`: Apply is
   not offered and the page says to edit the file by hand.

## Risks

- The *Add* table can drift from the console's validation; the preview is the safety net, and the table is one
  function (`Config.addFields`).
- Adding a source while removing another one in the same apply is applied in the console's order; the page sends
  additions before removals, and removals from the highest index down.
