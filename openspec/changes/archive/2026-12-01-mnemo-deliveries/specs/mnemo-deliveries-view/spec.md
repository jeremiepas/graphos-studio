## Purpose

Show, on the Mnemo page of the Studio, the delivery workflows of the selected space next to its
runs: the stage of every delivery, the board of one delivery, and a control to give a pending
approval, from the console's delivery routes.

## ADDED Requirements

### Requirement: The page switches between Runs and Deliveries

The Mnemo page SHALL offer two lists for the selected space, Runs and Deliveries, as one control
above the list column. Runs SHALL be selected when the page opens. The choice SHALL stay while the
page is open, SHALL be kept when the space changes, and MUST NOT be stored anywhere else. The Runs
list, its filter and the run graph MUST be unchanged by this capability. The header SHALL show the
number of deliveries that wait for a person once `/api/deliveries` has been read.

#### Scenario: The page opens

- **WHEN** the page opens with a session
- **THEN** the Runs list is shown and the Deliveries choice is offered beside it

#### Scenario: Switch to Deliveries

- **WHEN** the person selects Deliveries
- **THEN** the list column shows the deliveries of the selected space, and selecting Runs again
  shows the runs with the filter and the selected run they had

#### Scenario: Another space

- **WHEN** Deliveries is selected and the person selects another space
- **THEN** the Deliveries list of the new space is read and shown, and no delivery of the previous
  space stays selected

### Requirement: The Deliveries list shows the stage of every delivery

The view SHALL read `GET /api/deliveries` and show one row per element of `deliveries`: the issue
(`workflow`), its Linear state (`linear`, or "not synced" when it is null), its current step
(`current`, or "done" when it is null), who does that step ("a person" when `model` is `human`,
otherwise the `model` named), `done` over `total`, each entry of `prs` as served (the pull request
and its state), the count of `blockers`, and each approval of `approvals` as given (with `given.by`)
or pending. The current step is a human step when `model` is `human`. A delivery
SHALL wait for a person when its current step is a human step, or when one of its approvals is
pending and its `gates` is the current step. The rows SHALL be ordered: those that wait
for a person first, then the others not done, then the done ones, each by issue. A filter SHALL
offer all, waiting for a person, moving and done, each with the number of rows it would show; it
SHALL hide rows only. An empty `deliveries` SHALL say that the space holds no delivery. The view
SHALL read the list again when it is opened, when the space changes, after an approval, and on the
page's poll while the Deliveries list is shown.

#### Scenario: Two deliveries

- **WHEN** `/api/deliveries` answers `SOL-1` at `s10` with `model` `human`, 15 of 19 steps done
  and `prs` `["org/repo#98 OPEN"]`, and `SOL-2` with `current` null and 19 of 19
- **THEN** `SOL-1` is listed first as waiting for a person with `s10`, "a person", `15/19` and
  `org/repo#98 OPEN`, and `SOL-2` is listed as done

#### Scenario: A pending approval

- **WHEN** a delivery is at `wt` and its approval `w3`, gating `wt`, has `given` null
- **THEN** the row shows `w3` pending and the delivery counts as waiting for a person

#### Scenario: Never synced

- **WHEN** a delivery has `linear` null
- **THEN** its row says "not synced" for the Linear state, not an empty cell

#### Scenario: No delivery

- **WHEN** `/api/deliveries` answers an empty `deliveries`
- **THEN** the list says the space holds no delivery and shows no row

#### Scenario: Filter

- **WHEN** the person selects the filter "waiting for a person"
- **THEN** only those rows are shown, the counts of the other choices are unchanged, and no route
  is read again

### Requirement: The board of one delivery shows every step and its approvals

Selecting a delivery row SHALL read `GET /api/deliveries/<issue>` and show, in the detail column:
every element of `steps` in the order served, each with its `id`, `title`, its `state` as a word,
gates marked as gates, and the `current` one marked; the `blockers` of the current step; each
approval of `approvals` with the step it `gates`, given by `given.by` at `given.at`, or pending,
and whether the delivery has `reached` that step; and the `events`, newest first, each with its
step, kind, summary, author and time. Whether the current step is a human step SHALL be taken from
the `model` of that delivery's row of the list, which the board does not carry. When the current
step is a human step, the board SHALL show
the command a person runs to record it, `mnemo delivery backfill <issue> --through <step> --summary
"<what was delivered>"`, as copyable text, and no control that records it. A
selected delivery SHALL be read again on the page's poll while it is shown, and a `404` SHALL say
that the space no longer holds that delivery and clear the selection.

#### Scenario: A delivery at the human merge

- **WHEN** the board of `SOL-2062` answers `s0` to `s9` done, `s10` current and a human step,
  `pf`, `ld` and `cl` not started, and the blocker "human only"
- **THEN** ten steps show as done, `s10` as current with "human only", the three later ones as not
  started, and the command that records `s10` is shown as text with no record control

#### Scenario: An approval already given

- **WHEN** the board answers `w3` given by `Jeremie` at `2026-12-01T10:07:23Z`, gating `wt`
- **THEN** `w3` shows given by `Jeremie` with that time and offers no Approve control

#### Scenario: The delivery is gone

- **WHEN** the selected delivery's board answers `404`
- **THEN** the detail column says the space no longer holds that delivery and the row selection is
  cleared

### Requirement: A person gives a pending approval from the board

An approval whose `given` is null and whose `reached` is true SHALL offer an Approve control and
the field of the person's name used elsewhere on the page. Approve SHALL be enabled only with a
non-empty name, and SHALL post `POST /api/deliveries/<issue>/approvals/<approval>` with the JSON
body `{"by": "<name>"}` and the session's `X-CSRF-Token`, once: the control SHALL be disabled while
the request is sent. On `200` the view SHALL show the board the console answered and read the list
again. On a refusal it SHALL keep the board it showed and show the console's message: `409` with
who gave the approval and when, `404` with the approvals the catalogue declares, `400`, `401` with
the session-expired message, `403`. The view MUST NOT show an approval as given before the console
answered `200`. An approval whose delivery has not reached the step it gates SHALL show as pending
with no control. The view MUST NOT offer any other delivery write.

#### Scenario: Approve

- **WHEN** the person types `ana` and approves the pending `w3` of a delivery at `wt`
- **THEN** one `POST /api/deliveries/<issue>/approvals/w3` is sent with `{"by": "ana"}` and the
  CSRF header, and after `200` the board shows `w3` given by `ana`

#### Scenario: Another person approved first

- **WHEN** the post answers `409` naming `Jeremie` and a time
- **THEN** the board shows the console's message naming `Jeremie` and that time, and offers no
  second post

#### Scenario: No name

- **WHEN** the name field is empty
- **THEN** Approve is disabled and nothing is sent

#### Scenario: Not reached yet

- **WHEN** a delivery is at `s2` and `w3` gates `wt`, a later step
- **THEN** `w3` shows as pending, not yet reached, with no Approve control

### Requirement: The view stays usable when a delivery route fails

When `/api/deliveries` or `/api/deliveries/<issue>` fails, the view SHALL keep the last list or
board it showed, SHALL show a notice naming the route, and SHALL offer a retry. A `404` of
`/api/deliveries` SHALL say that the console does not serve deliveries ("not served") and SHALL
not be retried on the poll. A `401` SHALL show the session-expired message of the page. A failure
MUST NOT turn the list into an empty space, and MUST NOT change the Runs list.

#### Scenario: Not served

- **WHEN** the console answers `404` to `/api/deliveries`
- **THEN** the Deliveries list says "not served", the poll does not read the route again, and the
  Runs list works as before

#### Scenario: A poll fails

- **WHEN** a poll of `/api/deliveries` fails after a list was shown
- **THEN** the rows stay, a notice names `/api/deliveries`, and a retry is offered

### Requirement: The view follows the design system and is tested

The view SHALL use the token stylesheet and the components of `Studio.DesignSystem`, with no colour
literal outside `Studio.DesignSystem.Tokens.elm`. Every row, filter choice, step and control SHALL
be reachable and operable by keyboard, with a visible focus and a label, and every state SHALL have
a text so that status is not colour alone. The suite SHALL test: the decoders of
`GET /api/deliveries`, `GET /api/deliveries/<issue>` and each answer of the approval against
fixtures copied from `poc-graphos` `mnemo/test/fixtures/console-api` (`deliveries.json`,
`delivery.json`, `delivery-approve.json`, `delivery-approve-given.json`,
`delivery-approve-unknown.json`); the rule that says a delivery waits for a person; the row order
and the filter counts; the board of a human step; the approval's enabled, sending, given and
refused states; and the not-served, stale and session-expired states. `elm-review` and the CI
build of the Mnemo entry SHALL pass.

#### Scenario: A changed shape

- **WHEN** a field of a delivery fixture is renamed and the decoder is not changed
- **THEN** the decoder test fails

#### Scenario: Keyboard

- **WHEN** the view is driven by keyboard only
- **THEN** Deliveries can be selected, a delivery opened, and a pending approval given

#### Scenario: A colour literal

- **WHEN** a module of the view holds a colour literal
- **THEN** the token lint fails
