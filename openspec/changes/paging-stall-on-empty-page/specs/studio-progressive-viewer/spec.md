## ADDED Requirements

### Requirement: Community paging always progresses or stops

In remote mode, the Studio SHALL merge a community page only when it answers the cursor the
community's walk asked for (or is the first page of a community with no resident page) and
advances the walk: its `next_cursor` is absent or differs from the cursor that was requested.
A page that advances the cursor without loading a new member (a resumed `<offset>:<skip>` cursor
inside a member whose internal edges are split across pages) SHALL be merged: its edges are
added and the walk continues from its `next_cursor`, even when `loaded_through` is unchanged. An
answer to the walk's cursor whose `next_cursor` equals that cursor MUST NOT be merged and MUST
stop the walk for that community: the Studio SHALL say that paging stopped because the server
did not advance, SHALL NOT offer or issue a request for that cursor again, and SHALL keep the
members already loaded. A page answering any other cursor (a stale retry, a duplicate, a page of
an evicted walk) MUST NOT be merged and MUST NOT stop the walk.

#### Scenario: A split member's resumed page carries only edges

- **WHEN** a community's first page ends inside member 499 with `loaded_through` 500 and
  `next_cursor` `h1:499:20000`, and the page for that cursor carries no member, 20,000 edges,
  `loaded_through` 500 and `next_cursor` `h1:499:40000`
- **THEN** the page is merged, its edges are resident, "500 of 2,000 members loaded" is shown,
  and the next page requested is `h1:499:40000`

#### Scenario: The split member ends the community

- **WHEN** the split member is the community's last member and the page for its last cursor
  carries no member, its remaining edges, `loaded_through` equal to the stored value and no
  `next_cursor`
- **THEN** the page is merged and the community is shown complete

#### Scenario: The server answers without advancing

- **WHEN** the page requested with cursor `h1:499:20000` comes back with `next_cursor`
  `h1:499:20000`
- **THEN** the page is not merged, the community panel says paging stopped because the server
  did not advance, no "Load next page" control is offered, and no further request for that
  cursor is issued

#### Scenario: A stale answer neither merges nor stops

- **WHEN** a page answering an earlier cursor of the walk arrives after the walk moved on
- **THEN** it is not merged, the walk's cursor is unchanged, and "Load next page" is still
  offered
