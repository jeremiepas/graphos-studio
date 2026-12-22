## ADDED Requirements

### Requirement: The Mnemo page SHALL offer a To approve view listing every pending approval

The Mnemo page SHALL offer a *To approve* entry beside *Runs*, *Deliveries* and *Configuration*, and its
label SHALL carry the number of pending approvals as soon as `GET /api/approvals` answered, whichever
view is open. The view SHALL show one card per item of the answer, in the order the console gives
(oldest first), and a space the answer reports as not read SHALL show its error without hiding the cards
of the other spaces. A console that answers `404` MUST be shown as not offering approvals yet, and the
view MUST NOT write anything while it only reads.

#### Scenario: The count in the nav

- **WHEN** the console answers two approvals while the Runs view is open
- **THEN** the nav entry reads `To approve (2)`

#### Scenario: A space that could not be read

- **WHEN** the answer holds `spaces[].error` for one space and approvals of another
- **THEN** the error of that space is shown and the cards of the other space stay

#### Scenario: A console without the route

- **WHEN** `GET /api/approvals` answers `404`
- **THEN** the view says the console does not offer approvals yet and offers a retry

### Requirement: A card SHALL show what is approved, every link and what is missing with its reason

Each card SHALL show the title, the space, the kind, since when the item waits, what approving does
(`effect.text` and the steps it lets go), the pull requests with their state, CI and mergeability, the plan
files as links at the pull request head, the evidence, and the open points (tasks, tasks left to a person,
checks). A fact the console did not read (`null`) MUST be shown muted with its `unavailable.<field>`
reason, and MUST NOT be shown as an empty list or as "none". A link SHALL be drawn only for an `http(s)`
URL or a path of the console; anything else SHALL be text. A generated `summary`, when present, SHALL be
marked as generated.

#### Scenario: A run step with a pull request

- **WHEN** a run step names pull request 87 with CI `failed` and plan files at the head `abc1234`
- **THEN** the card links the pull request with `open · CI failed · mergeable` and each plan file at
  `.../blob/abc1234/openspec/changes/<change>/<file>`

#### Scenario: A delivery gate with unknown facts

- **WHEN** a delivery gate has `since`, `plan_files` and `open_points.tasks` as `null`
- **THEN** each is shown muted with its reason and none is shown as empty

### Requirement: Approve SHALL perform exactly the approve descriptor and SHALL never show an approval before the console answered

The Approve control SHALL send the request the item's `approve` descriptor names: its method and path, the
`form` or `json` body with the person's name, `Accept: application/json` and the session's `X-CSRF-Token`.
When the descriptor carries `select_space`, the page SHALL send that write first and send the approval only
after it succeeded, and SHALL put the session's own space back afterwards. The control SHALL be disabled,
with the descriptor's `reason`, when `available` is false, and while the name is empty. A `2xx` SHALL be
followed by a new read, and the item SHALL leave the view only when that read no longer lists it. A `409`
SHALL close the control and name who gave it first; any other refusal SHALL be shown on the card with the
console's message. The page MUST NOT send the request when the descriptor's path is not a path of the
console.

#### Scenario: A form approval of a run step

- **WHEN** the person types `ana` and approves a run step whose `body_kind` is `form`
- **THEN** the page posts `by=ana` to the descriptor's path with the session's CSRF token, then reads the
  list again

#### Scenario: A delivery gate of another space

- **WHEN** a delivery gate carries `select_space`
- **THEN** the page posts the space selection first, then the JSON `{"by": "ana"}`, then restores the space

#### Scenario: Given first elsewhere

- **WHEN** the console answers `409` naming who approved first
- **THEN** the card says so and its Approve control stays closed

#### Scenario: Not available

- **WHEN** `approve.available` is false with a reason
- **THEN** the Approve control is disabled and the reason is shown

### Requirement: The view SHALL offer no refuse control while the console has no refuse route

The view SHALL NOT draw a Refuse control for an item whose `refuse` is `null`; it SHALL say that refusing is
not available and show the console's reason.

#### Scenario: Every gate today

- **WHEN** an item has `refuse: null` and `unavailable.refuse`
- **THEN** the card shows "Refusing is not available" with that reason and has no Refuse button
