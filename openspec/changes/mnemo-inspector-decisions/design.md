## Context

`GraphView.elm` held `viewDecision`, `viewWriteState`, `viewDecisionForm`, `recordedText` and
`wonText` until bac21a1 removed them with the thread. The state side stayed: `Approve`, `Answer`,
`SetAnswer`, `GotApprove`, `GotAnswer`, `Thread.decisionFor`, `Thread.writeFor`, `Thread.setWrite`
and `model.thread.inbox`.

## Decisions

1. **Placement.** `Inspector.view` already takes the `Model` and imports `Mnemo.State`, so the
   section lives in `Inspector.elm` (no new module, no cycle). It comes first after the header
   because a person who opened a waiting node came to decide it. The step run key of the open node
   (`model.stepRunKey`) is the key of the decision (`Thread.decisionFor`); a node that is not
   loaded yet or has a notice instead of a detail shows no section.
2. **Restored code.** The view code is the removed code, moved as is and wrapped in `sectionOf
   "Decision"`. The approval summary is `Summary.gateSummary` with the open run's detail and
   proposal.
3. **The name.** The write uses `model.proposal.by`, the one "Your name" of the page. The section
   shows its own "Your name" field bound to `SetBy` (as the rerun form of the graph header does)
   so a person need not look for it elsewhere; it edits the same value.
4. **After a 200.** `GotApprove`/`GotAnswer` re-read the run, its graph, the inbox and the open step
   run, so the board and the inspector follow. A failure keeps the state as is.
5. **Graph hint.** A waiting node already has the waiting colour; nothing changes there.

## Risks

The write routes are unchanged and tested through `Mnemo.Api` already; the risk is a second place
that sends a write. The section is the only one now (the thread is gone).
