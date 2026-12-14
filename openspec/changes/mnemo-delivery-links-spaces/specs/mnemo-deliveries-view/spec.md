## ADDED Requirements

### Requirement: Pull requests are links in the row and on the board

The delivery row and the board of the selected delivery SHALL show each entry of the console's
`pull_requests` as a link to its `url`, labelled `<repo>#<number>` and followed by its state, opened
in a new tab with `rel="noopener noreferrer"` and reachable by keyboard. A link SHALL be drawn only for
an `http` or `https` `url`; a pull request with no `url` SHALL be text. The page MUST NOT build a URL
from a number or a repository. A delivery with no pull request SHALL say "none"; a console that
serves `prs` without `pull_requests` SHALL show `prs` as text. The row SHALL keep its select control
and SHALL NOT nest a link inside it.

#### Scenario: An open pull request

- **WHEN** the list holds `SOL-2` with `acme/repo#7`, `OPEN`, and `url`
  `https://github.com/acme/repo/pull/7`
- **THEN** its row and its board show a link `acme/repo#7` to that URL with `target="_blank"` and
  `rel="noopener noreferrer"`, and the row's select button holds no link

#### Scenario: No URL

- **WHEN** a pull request has no `url`
- **THEN** it is shown as `acme/repo#9 OPEN` text and no link is drawn

#### Scenario: No pull request

- **WHEN** a delivery has no pull request
- **THEN** its row says "Pull requests: none"

### Requirement: An approval shows what is approved before its control

For an approval the delivery reached and that is not given, the board SHALL draw a read-only summary
first, and only then the Approve control, in the same block. The summary SHALL name the delivery, the
approval id and label, the gated step with its title and state, the current step with the
done-of-total count, the blockers, the pull requests as links, the OpenSpec changes, and the recent
events of the gate (stored under the gated step or naming the approval), newest first, three shown
and the rest behind "more". Each event SHALL show its time, kind, step, summary, author, pull request
and evidence. A datum the console does not give SHALL read "not available", and no events SHALL read
"No event of this gate is available.". The Approve control MUST NOT be drawn without its summary, and
an approval given or not reached SHALL show neither.

#### Scenario: A pending approval

- **WHEN** the board of `SOL-2` is shown at `wt`, with `w3` pending and reached, and a name is typed
- **THEN** a summary names `w3 · W.3. Approbation`, `wt · 1. Worktree · current`,
  `step wt · 1 of 4 done`, the blocker, and the link to `acme/repo#7`, and the summary comes before
  the "Approve w3" button

#### Scenario: Many events

- **WHEN** the gate has five relevant events
- **THEN** the newest three are shown and "more (2)" holds the other two

#### Scenario: An approval already given

- **WHEN** `w3` is given
- **THEN** neither a summary nor an Approve control is shown for it
