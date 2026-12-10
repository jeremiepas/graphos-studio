# Verification: console-delivery-pin

## 1.1 Preconditions

- `poc-graphos` `origin/main` is `11a0709cd8b527320f69c2214eda78433269a8eb` ("mnemo: release 0.1.0.24
  [skip release]"), fetched on 2026-12-10.
- `console-delivery` is merged as PR #68, `44d0d95` ("console-delivery: slice 1 (#68)");
  `git merge-base --is-ancestor 44d0d95 11a0709` succeeds.
- `11a0709` holds the five emitted files under `mnemo/test/fixtures/console-api/`: `deliveries.json`,
  `delivery.json`, `delivery-approve.json`, `delivery-approve-given.json`, `delivery-approve-unknown.json`.

## 2.1 Pin

`dev-stack/pins.json`: `mnemo.rev` `d5d7b6e3cb66e46b8cc52d854cdd00e083b36cbe` →
`11a0709cd8b527320f69c2214eda78433269a8eb`, `mnemo.version` `0.1.0.0` → `0.1.0.24`; the README line that names
the rev follows.

`devenv tasks run dev-stack:fetch` (in `devenv shell`, 2026-12-10) cloned the pinned rev with `gh`, ran
`cabal update`, and built the console:

```text
dev-stack: graphos v0.3.0 verified and cached at …/.devenv/dev-stack/artifacts/graphos/v0.3.0/graphos
dev-stack: building mnemo 0.1.0.24 from 11a0709cd8b527320f69c2214eda78433269a8eb with The Glorious Glasgow Haskell Compilation System, version 9.10.3
dev-stack: mnemo 0.1.0.24 built from 11a0709cd8b527320f69c2214eda78433269a8eb, SHA-256 1b17a8122cb24d8ffb774fa62976f3fed99873bdf08f9162d8bca0eaf573e44d, cached at …/.devenv/dev-stack/artifacts/mnemo/11a0709cd8b527320f69c2214eda78433269a8eb/mnemo
```

## 2.2 Fixtures

The five files are byte copies of `git show 11a0709:mnemo/test/fixtures/console-api/<f>.json` in
`tests/Mnemo/fixtures/`; the five under `tests/Mnemo/fixtures/provisional/` are deleted. They are listed as
`merged` in `.scripts/mnemo-fixture-check.sh` and mapped without `provisional/` in
`.scripts/fixture-drift-check.sh`. The embedded constants of `tests/Mnemo/Fixtures.elm` hold the emitted text;
the only edit is that the blocker's JSON escapes `<`/`>` are written `<`/`>`, because an Elm string
literal does not accept `<` (same string once decoded; the drift check compares parsed JSON).

`POC_GRAPHOS_DIR=<tree of 11a0709> .scripts/mnemo-fixture-check.sh` (the tree extracted with
`git archive 11a0709 mnemo/test/fixtures/console-api`, since the local `poc-graphos` checkout has another
branch checked out):

```text
copied deliveries.json (merged) sha256=6394bf148f01d519fe824b223bc9fc9348c3311a222689fd0ce01d4c9b24a145
  matches …/poc-11a0709/mnemo/test/fixtures/console-api/deliveries.json
copied delivery.json (merged) sha256=6c5edde05b5bc19e10b2288b93621ff0c2c8e17cd492e63b3e2c6a6685c9359a
  matches …/poc-11a0709/mnemo/test/fixtures/console-api/delivery.json
copied delivery-approve.json (merged) sha256=aec0445b435145aca3f1074a8f29b07c084a8c2c89b68b0926150ee193bec9da
  matches …/poc-11a0709/mnemo/test/fixtures/console-api/delivery-approve.json
copied delivery-approve-given.json (merged) sha256=110f2104e98bd02b4b585cef01bcfca3bef6fedba42032bad303f499c0cd1ed0
  matches …/poc-11a0709/mnemo/test/fixtures/console-api/delivery-approve-given.json
copied delivery-approve-unknown.json (merged) sha256=7f80e1ec42df8e60d760b99a0bead285aec3e039e75d79ed8793ee755695e382
  matches …/poc-11a0709/mnemo/test/fixtures/console-api/delivery-approve-unknown.json
```

(The eleven other files of the list also match; exit 0.)

### Scenario data kept for the view's rules

The emitted samples are smaller than the provisional ones: two deliveries (`SOL-1`, `SOL-2`), no human step, no
synced Linear state, no pull request, no done delivery. The tests of the waiting rule, the row order, the filter
counts, the "not synced" / "done" / "a person" texts and the board of a human step need those cases, so the
former four-delivery list and the `SOL-2062` human-step board are kept as hand-written scenario values in
`tests/Mnemo/DeliveryScenarios.elm` (`deliveriesScenarioJson`, `deliveryHumanStepJson`). They are documented as
scenario data, not contract fixtures: no file under `tests/Mnemo/fixtures/` holds them and neither check script
reads them. They keep the emitted field names, so the same decoders read them.

## 2.3 Differences between the provisional and the emitted files

A comparison of the field paths of the five pairs finds no renamed, added or missing field. All differences are
values, and the encoder's output form (keys sorted, one line, `<`/`>` escaped as `<`/`>`).

| File | Difference (field path: provisional → emitted) | Decoder / test change |
| --- | --- | --- |
| `deliveries.json` | `.deliveries`: 4 (`SOL-2062`, `SOL-2`, `SOL-4`, `SOL-3`) → 2 (`SOL-1`, `SOL-2`) | Decoder: none. The rule, order, filter and list tests read `deliveriesScenarioJson`; the decoder test of the emitted list is new and asserts its values. |
| | `.deliveries[].linear`: `"In Progress"`, `"Done"` or `null` → always `null` | none (`Maybe String`); the `Just` case is kept by the scenario decoder test |
| | `.deliveries[].model`: `"human"`, `"claude-sonnet-4"` or `null` → always `null` | none |
| | `.deliveries[].current`: a step or `null` (done) → always a step (`lc`, `wt`) | none; the done case stays in the scenario |
| | `.deliveries[].prs`: `["org/repo#98 OPEN"]`… → always `[]` | none |
| | `.deliveries[].blockers`: `"human only"`, `"the pull request #14 has a failed check"` → `[]` and `"W.3. Approbation is not given: from step wt on, a person approves first with `mnemo delivery approve SOL-2 w3 --by <name>`"` | none; the decoder test asserts the emitted text |
| | `.deliveries[].approvals[].given`: `Jeremie` 10:07:23 → `ana` 2026-12-01T10:00:02Z (SOL-1); `null` for SOL-2 in both | none |
| | `.digest`: `"d1e1f0a2"` → `"a7c3486d312d3d5a59e530d8081bec25"` | none |
| `delivery.json` | `.workflow` / `.current`: `SOL-2062` / `s10` → `SOL-1` / `lc` | Decoder: none. The human-step board tests read `deliveryHumanStepJson`; the decoder test and a view test of the emitted board are new. |
| | `.steps`: 14 rows, titles without numbers, no gate → 5 rows `s0 wt lc s6 g_x`, titles numbered (`"2. Linear comment"`), one gate row `g_x` (`gate: true`) | none |
| | `.steps[].state`: `done`, `waiting` (the current human step), `todo` → `done`, `current`, `todo`, `confirm` (the gate) | Decoder: none (`String`). See the note below on the badge tone. |
| | `.blockers`: `["human only"]` → `[]` | none |
| | `.approvals[0]`: gates `s10`, given `Jeremie` 10:07:23 → gates `wt`, given `ana` 10:00:02 (`reached: true` in both) | none |
| | `.events`: 1 (`approve` on `s10`) → 3, newest first: `record wt` by `walker`, `approve w3` by `ana`, `record s0` by `walker` | none |
| | `.digest`: `"b4a7c210"` → `"664dbc1a6dd9701acd82d474b8f4a93d"` | none |
| `delivery-approve.json` | `.steps`: 6 rows (`s0 s1 s2 wt lc s6`), `wt` `running` → 5 rows (`s0 wt lc s6 g_x`), `wt` `current`, gate `g_x` `confirm` | none; the approval tests read this copy unchanged (`SOL-2` at `wt`, `w3` given by `ana` at 10:12:00 in both) |
| | `.events`: 1 → 2 (adds `record s0` by `walker`) | none; the decoder test asserts the kinds |
| | `.digest`: `"c05be1f7"` → `"46ffe4b8341324a51b6c2c4b763e2caa"` | none |
| `delivery-approve-given.json` | `.by` / `.at`: `Jeremie` / `2026-12-01T10:07:23Z` → `ana` / `2026-12-01T10:00:02Z` | Decoder: none. `DeliveriesTest` 409 view text: "w3 is already given by Jeremie at 2026-12-01T10:07:23Z." → "w3 is already given by ana at 2026-12-01T10:00:02Z."; `DecoderTest` asserts the new `given`. |
| | `.error`: "the approval w3 is already given by Jeremie at 2026-12-01T10:07:23Z" → "the approval w3 is already given by ana at 2026-12-01T10:00:02Z; nothing was written" | none; `DecoderTest` keeps its "already given" check and now also asserts the whole emitted message |
| `delivery-approve-unknown.json` | `.error`: "the catalogue declares only w3" → "the approval lc is not declared in the catalogue (declared: w3)" | Decoder: none. No test asserted the provisional text (the view composes "the catalogue declares w3." from `.approvals`, unchanged); `DecoderTest` now asserts the emitted message. |
| | `.approvals`: `["w3"]` in both | none |

**Fixed here (a mapping to the console's words, not new behaviour):** the console's board states are `done`,
`current`, `waiting`, `todo`, `problem` (`Mnemo.Domain.Delivery.deliveryStateName`), plus the canvas states `confirm`,
`human`, `align` for gates. `RunList.deliveryStateTone` knew only `done`, `passed`, `running`, `waiting`, `failed`,
`problem`, so on the pinned console the current step lost its accent. It now maps `current` to `accent` and `confirm`
to `warning`. Check first: the emitted-board test of `DeliveriesTest` asserts the current step's badge is
`badge-accent` and the `g_x` gate's `confirm` badge is `badge-warning`; it failed before the change
(`✗ has class "badge-accent"`, 38 passed, 1 failed) and passes after (`elm-test` 433 passed, 0 failed;
`elm-review` "I found no errors!").

### Tests

- Before: 429 tests, all passed (`elm-test`, origin/main `fc463e1` with the new pin only).
- After: 433 tests, all passed. New: the emitted list decoder test, the emitted board decoder test, the emitted
  list's order/counts/header view test, the emitted board view test. Every former assertion is kept, on the
  scenario data or on the emitted copy with its emitted value.

## 4.1 Docs

`README.md`: the pin line names `11a0709cd8b527320f69c2214eda78433269a8eb` (mnemo 0.1.0.24); the Deliveries view
section no longer calls the fixtures provisional or the routes awaited, and names the copies and the scenario
data. `grep -n -i "provisional/deliver\|await" README.md` finds nothing.

## 4.2 CI

`devenv tasks run studio:ci` (in `devenv shell`) exits 0. Its steps, run one by one in `devenv shell` to see
their output:

```text
## elm make src/Main.elm            Success!
## elm make src/Mnemo/Main.elm      Success!
## elm-test                         Running 433 tests … TEST RUN PASSED  Passed: 433  Failed: 0
## elm-review                       I found no errors!
## fixture-drift-check              43 × OK, including
   OK: tests/Mnemo/fixtures/deliveries.json matches deliveriesJson
   OK: tests/Mnemo/fixtures/delivery.json matches deliveryJson
   OK: tests/Mnemo/fixtures/delivery-approve.json matches deliveryApproveJson
   OK: tests/Mnemo/fixtures/delivery-approve-given.json matches deliveryApproveGivenJson
   OK: tests/Mnemo/fixtures/delivery-approve-unknown.json matches deliveryApproveUnknownJson
## mnemo-fixture-check              the five delivery files listed as (merged); exit 0
## mnemo-entry-check                OK: public/mnemo/index.html starts Elm.Mnemo.Main on #app
## studio-tweak-check               all ok
## provisional-fixtures             No provisional Mnemo fixture is added by this branch.
## color literals                   none
## openspec validate console-delivery-pin --strict
   Change 'console-delivery-pin' is valid
```

`git ls-files tests/Mnemo/fixtures/provisional` lists no delivery file.

## 3.1 Live check

Not done: it needs a person and the real `solario` store.
