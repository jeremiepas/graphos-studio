## Why

A community page is merged only when its `loaded_through` is strictly greater than the stored
one. Graphos' `communitySlice` can legitimately answer a resumed `:skip` cursor (a member whose
earlier-ranked internal edges exceed the 20,000-edge cap, split across pages) with no new member
and `loaded_through` equal to the stored value. The Studio refuses that page, clears its
in-flight mark, and "Load next page" asks for the same cursor again, forever (#33). The same
refusal drops the last piece of a split member when it is the community's last member, so the
community never reaches "complete". Rare at default limits, but it stalls a walk without any
message.

## What Changes

- A community page is accepted when it answers the cursor the walk asked for and moves the walk
  forward: its `next_cursor` differs from the requested cursor (or is absent), even if
  `loaded_through` did not grow. The requested cursor travels with the request, so the decision
  no longer infers progress from the member count alone.
- An answer to the walk's own cursor that does not advance it (`next_cursor` equal to the
  requested cursor) stops the walk for that community: the Studio shows that paging stopped and
  why, offers no "Load next page" for it, and does not re-request that cursor.
- The paging test that used a cursor shape the server cannot emit (`h1:499:7` after
  `loadedThrough` 500 with a page starting at 499 and carrying member 499 again) is rewritten
  with the sequence Graphos actually sends for a split member.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `studio-progressive-viewer`: adds a requirement on how community paging progresses (accepting
  a page that advances the cursor without loading a member, and stopping on a non-advancing
  answer). The capability is introduced by the in-flight `progressive-graph-interface` change;
  this delta is written as ADDED so it applies once that change is archived.

## Impact

- `src/Studio/Data/Residency.elm`: page acceptance takes the requested cursor; a stalled walk is
  recorded on the community's progress.
- `src/Studio/Data/Payload.elm`: no next-page request for a stalled walk.
- `src/Main.elm`: passes the ticket's cursor, reports a stalled walk, renders the stopped state.
- Tests: `tests/PagingOrderTest.elm` (server-realistic `:skip` sequence, stall), call sites of
  the acceptance function.
- No change to the Graphos API or to embedded mode.
