## Context

See proposal.md for the problem. The Graphos side (`communitySlice`,
`src/Graphos/UseCase/Query/Slice.hs` in Graphos) pages a community member by member under a
20,000-edge cap. A member whose own earlier-ranked edges exceed the cap is split: the page that
reaches it carries it, and `next_cursor` is `<hash prefix>:<rank>:<edges sent>`. A request with
that cursor resumes the same member (`offset = rank`), sends no node for it, and reports
`loaded_through = offset + |new members| + 1`. So a resumed page that is still inside the member,
or that finishes it with nothing after it, reports exactly the `loaded_through` already stored.
The cursor is the only field that is guaranteed to move.

The Studio already gives every slice request a token (`Residency.markInFlight`), and
`withCurrentStore` drops any answer that is not the latest request for its slice, or that was
issued under another graph hash. `Payload.stillNeeded` drops a retry whose cursor is no longer
the walk's.

## Goals / Non-Goals

**Goals:**

- Progress is decided by the cursor, the field the server guarantees to move.
- A non-advancing answer ends that community's walk visibly instead of looping.

**Non-Goals:**

- No change to the Graphos API or the cursor format.
- No automatic retry after a stall: the server is deterministic, the same cursor would stall
  again. Navigating away and back after an eviction, or a graph change, starts a fresh walk.

## Decisions

### The requested cursor is part of the acceptance decision

`Residency.addCommunityPageFor : Maybe String -> CommunityPage -> Store -> ( Store, PageOutcome )`
takes the cursor the request was sent with (the ticket's `Payload.FetchCommunity` cursor). The
outcome is:

- `Merged` — a first page (`requested = Nothing`, no entry, `offset = 0`), or a page whose
  requested cursor equals the walk's `nextCursor`, whose `offset` is that cursor's offset, whose
  `loaded_through` is not below the stored one, and whose `next_cursor` differs from the
  requested cursor.
- `Stalled` — the requested cursor is the walk's cursor and the offset matches, but the answer's
  `next_cursor` is that same cursor. The walk's progress is marked `stalled`; the page is not
  merged.
- `Refused` — anything else (stale, duplicate, evicted walk, rewind). Only the in-flight mark is
  cleared, as before.

Alternative considered: relax `>` to `>=` and require that `next_cursor` changed, without the
requested cursor. Rejected: a late answer to an earlier cursor of the same member also has an
equal `loaded_through` and a `next_cursor` different from the stored one, so it would be
accepted and rewind the walk. Tokens already stop most of those, but acceptance should not
depend on a check in another module.

`addCommunityPage` keeps its signature for callers without a ticket (tests, fixtures): it treats
the page as an answer to the cursor the walk currently expects, which is what a current request
is.

### A stalled walk is a property of the community's progress

`Progress` gains `stalled : Bool`. `Payload.nextPage` returns no request for a stalled walk and
`stillNeeded` drops a retry of it, so neither the button nor a toast's Retry can re-issue the
cursor. `communityState` still reports `Partial` (members are missing); the panel renders the
stopped state from the flag. Evicting the community drops the flag with the entry, so a later
visit starts a fresh walk from offset 0.

Alternative considered: a new `CommunityState` constructor `Stalled`. Rejected: every consumer of
`Partial` (load line, overview residency marks, budget) would need a new branch for what is still
a partial community.

## Risks / Trade-offs

- [A server bug that returns a different but non-advancing cursor (e.g. a lower skip)] → the
  page is merged (edges are keyed by id, so a repeat is idempotent) and the walk follows the
  server's cursor; the token and `loaded_through` floor still bound it. A true loop needs the
  server to cycle cursors, which `communitySlice` cannot do (skip strictly grows within a
  member).
- [A stall hides members the server could serve] → the panel says paging stopped and why; the
  user can leave and return after eviction, or reload, to retry from scratch.
