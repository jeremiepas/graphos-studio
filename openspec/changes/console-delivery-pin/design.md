## Context

The view, its decoders and its tests exist and pass against provisional fixtures written from the contract of
`console-delivery`. That contract was implemented unchanged apart from one text: the `404` of an undeclared
approval carries the command's own message ("the approval lc is not declared in the catalogue (declared: w3)")
instead of the provisional "the catalogue declares only w3". A comparison of the field paths of the five files
(2026-12-10) found no renamed or missing field; the only differences are values that are null or false in one
sample and set in the other.

## Goals / Non-Goals

**Goals:** the view works on the pinned console; no provisional delivery fixture remains.

**Non-Goals:** console code; view changes beyond decoder fixes; the orchestrator fixtures.

## Decisions

### 1. Pin the release commit after the three merges

`11a0709` is the release commit of 0.1.0.24 on `main`, after `console-delivery` (#68), `console-orchestrators`
slice 2 (#64) and the attention follow-up (#65). *Rejected: pinning `44d0d95`, the merge of #68 alone.* It is
not a release, and the next pin would move past it anyway.

### 2. Byte copies, checked like the others

The five files are copied byte for byte and listed in `.scripts/mnemo-fixture-check.sh` as `merged`, so a later
change of the console's encoder shows as drift when a `poc-graphos` checkout is given. *Rejected: keeping
hand-edited copies.* The provisional folder existed only until the console served the routes.

### 3. Differences are recorded, not hidden

Each difference between a provisional and an emitted file is listed in `verification.md` with the decoder or test
change it needed, if any.

## Risks / Trade-offs

- **[The Heartbeats view reads a real route earlier than its own pin change]** → recorded by the live check; the
  view's not-served and error states already cover a refused or unexpected answer.
- **[A test asserted the provisional 404 text]** → the test follows the emitted text; the view shows whatever text
  the console sends.

## Open Questions

None.
