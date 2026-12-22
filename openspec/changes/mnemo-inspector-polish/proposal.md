## Why

Three flaws in the node inspector: the shown attempt chip prints its status in the muted colour on
the accent background (contrast about 1.2:1), a `human` node's chat gives no hint of the pending
question, and the Retry with a note panel sits in the 11rem rail column where its failure reason
wraps into a tall strip.

## What Changes

- The status text of the shown attempt chip inherits the chip's text colour (5.17:1 in the light
  theme, 5.86:1 in the dark one).
- The chat of a `human` node says "No agent runs this step: a person decides it" and shows the
  pending question when the inbox has one.
- The retry panel is rendered under the content and the rail, across the node view, not in the rail.
- Retry with a note calls `POST /api/runs/<run>/retry` (poc-graphos #121) once: the console records the
  grant and launches the resume. The form route plus separate resume, which the console refused on a
  failed run, is gone. 503 reads "retry recorded, the launch failed: resume the run". Task 3.2 of
  `mnemo-retry-note` is ticked. Fixes #51.

## Impact

`Mnemo.NodeView`, `Mnemo.Chat`, `Mnemo.GraphView`, `Studio.DesignSystem.Tokens`. No API change.
