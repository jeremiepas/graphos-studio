## Context

The view and its decoders exist and pass against hand-written fixtures. Only the pin and the fixtures lag
the console. The pin is in `dev-stack/pins.json`; `scripts/dev-stack/fetch-mnemo.sh` builds from it.

## Goals / Non-Goals

**Goals:** the view works on the pinned console; no provisional orchestrator fixture remains.
**Non-Goals:** console code; view changes beyond decoder fixes.

## Decisions

### 1. A separate change, started only after the console merges

| Alternative | Why not |
|---|---|
| Reopen the archived change | It is archived and released; a new change keeps its history. |
| Move the pin to an unmerged branch | The pin would name a rev that may be rewritten; a measured shape must come from a merged one. |

### 2. Differences are recorded, not hidden

Each difference between a provisional and an emitted fixture is listed in `verification.md` with the decoder
change it needed, so the hand-written contract is shown to have held or not.

## Risks / Trade-offs

- **[The emitted shape differs]** → decoder and tests change here; the view's behaviour does not.
- **[The console is not merged for a long time]** → this change stays open and costs nothing.

## Open Questions

None.
