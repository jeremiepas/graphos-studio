# Tasks

Each group writes its checks before its code. Every build and test runs through `devenv shell`;
no test reaches a console. Each group ends with `devenv tasks run studio:ci` green.

## 1. Decoders

- [x] 1.1 Copy the `console-delivery` fixtures (`deliveries.json`, `delivery.json`,
  `delivery-approve.json`, `delivery-approve-given.json`, `delivery-approve-unknown.json`) into
  `tests/Mnemo/fixtures/provisional/`; decoder tests first, then the decoders in `Decode.elm` and the
  three requests in `Api.elm`.

## 2. The list and the board

- [x] 2.1 Checks first: the scenarios of *The page lists the deliveries of the space* and *The page
  shows the board of one delivery*. Then `Mnemo.Deliveries` and its state; make them pass.

## 3. Approve

- [x] 3.1 Checks first: the three scenarios of *A person approves from the page*, the request's
  route, header and body, and *An approval of a delivery is refused*; add the write to `Api.writes`.
  Then the control; make them pass.

## 4. Documentation and the live check

- [ ] 4.1 The README: the view, what it writes and never writes.
- [ ] 4.2 When `console-delivery` is merged: move the fixtures out of `provisional/` byte for byte
  with `poc-graphos` origin/main.
- [ ] 4.3 Needs a person: with the solario console, open `SOL-2060`'s board and compare it with
  `mnemo delivery status SOL-2060`.
