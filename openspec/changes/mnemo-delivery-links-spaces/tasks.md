## 1. Decoders and fixtures

- [x] 1.1 `PullRequest`, `SpaceList`, and the new board and event fields, decoded as optional
- [x] 1.2 Provisional copies of `deliveries.json`, `delivery-pending.json` and `spaces.json` from poc-graphos #70, embedded in `Mnemo.Fixtures`, checked by the drift and fixture scripts

## 2. Pull request links (#22)

- [x] 2.1 `Summary.viewPullRequestsLine` and `pullRequestLink` (`http(s)` only, new tab, `noopener noreferrer`)
- [x] 2.2 The row becomes a group with a select button; the board shows its pull requests

## 3. Approval summary (#23)

- [x] 3.1 `Summary.deliveryApprovalSummary` and `viewSummary`, drawn before the delivery's Approve control
- [x] 3.2 `Summary.gateSummary`, drawn before the thread's Approve control

## 4. Every space (#24)

- [x] 4.1 `Api.getSpaces`, `Mnemo.Spaces`, one model field and one message
- [x] 4.2 The Spaces panel: served and selectable with counts, the others with the hint and no control

## 5. Tests and docs

- [x] 5.1 `tests/Mnemo/DeliveryLinksTest.elm`, the thread summary in `AppTest`
- [x] 5.2 README: the Deliveries view and the Spaces panel

## 6. After poc-graphos #70 merged

- [x] 6.1 Promote the copied fixtures to merged (`deliveries.json`, `delivery.json`, `delivery-approve.json`, `delivery-pending.json`, `spaces.json`), byte-checked against poc-graphos `7b100d4`
- [x] 6.2 Move the Mnemo pin in `dev-stack/pins.json` to `7b100d40aa1fa829de4226e1098fc4d33c2a285b` and the README lines that name it
