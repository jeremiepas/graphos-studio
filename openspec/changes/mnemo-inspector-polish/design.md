## Decisions

- Attempt chip: one CSS rule, `.mnemo-attempt-shown .muted{color:inherit}`. The chip colours are the
  accent and accentText tokens, so the ratio is the token pair's: #ffffff on #2563eb is 5.17:1 and
  #0d1117 on #5b8def is 5.86:1 (WCAG 4.5:1 for small text).
- Human chat: the existing note stays in the chat section, reworded, and `Chat.Context` gains the
  pending question's prompt.
- Retry panel: a third child of the node layout grid with `grid-column:1 / -1`. This is the smallest
  change that keeps the other rail panels where they are; truncating the reason would hide the
  text the person needs to write the note.
