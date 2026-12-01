# Verification — mnemo-deliveries

Measured on 2026-12-01 in the `solario` space, read-only. Every command below
prints and writes nothing.

## 1.1 Baseline: the deliveries and the wait at `w3`

```bash
MNEMO_CONFIG=$HOME/.config/mnemo/solario.yaml \
  mnemo delivery status --json --space solario \
  --credentials $HOME/.config/mnemo/solario.env
```

The answer holds **32 delivery workflows**: 20 not done, 12 done. Eight stand
at the human merge `s10` (`model` is `human`): `SOL-2061`, `SOL-2062`,
`SOL-2296`, `SOL-2299`, `SOL-2918`, `SOL-3298`, `SOL-3358`, `SOL-3375`. One
more waits for a person by the page's second clause: `SOL-2063` stands at `wt`
with `w3` not given (its blocker says "W.3. Approbation is not given"). The
page's rule therefore counts **9 deliveries waiting for a person** on that
day: 8 human steps + 1 pending approval that gates the current step.

```bash
MNEMO_CONFIG=$HOME/.config/mnemo/solario.yaml \
  mnemo delivery report log --space solario \
  --credentials $HOME/.config/mnemo/solario.env
```

The report prints the last 100 events, newest first. For the `w3` approvals it
contains, the time from the `s5` record (the step before `wt`) to the approval
event is:

| Issue | Reached `wt` after `s5` | `w3` given | Wait |
| --- | --- | --- | --- |
| `SOL-2060` | 2026-11-30T17:00:35Z | 2026-12-01T10:07:23Z | 17 h 06 m 48 s |
| `SOL-2061` | 2026-11-30T17:00:55Z | 2026-12-01T13:19:57Z | 20 h 19 m 02 s |
| `SOL-2062` | 2026-11-30T15:40:16Z | 2026-12-01T14:57:27Z | 23 h 17 m 10 s |

The other deliveries whose `w3` was given lie older than the 100 events the
report keeps and could not be timed without a second query; the command above
is the one the task names.

## 1.2 The contract and the pinned console

- `console-delivery` is **not merged** in `poc-graphos`: branch
  `console-delivery-s1` is not an ancestor of `main` (`cf93bec`), and `main`
  holds no `mnemo/test/fixtures/console-api/deliveries.json`,
  `delivery.json`, `delivery-approve*.json`.
- The dev stack pins `jeremiepas/poc-graphos` at
  `d5d7b6e3cb66e46b8cc52d854cdd00e083b36cbe` (`dev-stack/pins.json`). Its
  `mnemo/src/Mnemo/Infrastructure/Console.hs` has no `/api/deliveries` route,
  so the pinned console answers `404` to the three delivery routes.
- The five fixtures are therefore written by hand from the `console-delivery`
  spec under `tests/Mnemo/fixtures/provisional/`; task 5.1 replaces them with
  the emitted files when that change is merged.

## 1.3 The provisional fixtures

`tests/Mnemo/fixtures/provisional/deliveries.json` holds four deliveries: a
human `s10`, one at `wt` with `w3` pending, one never synced, and one done.
`delivery.json` is the board at `s10` with `w3` given; `delivery-approve.json`
is the `200` board at `wt` with `w3` given by `ana`; `delivery-approve-given.json`
and `delivery-approve-unknown.json` are the `409` and `404` refusals.

```bash
.scripts/provisional-fixtures.sh
```

After the commit that adds this branch's changes it prints the three provisional
files this branch touches under `tests/Mnemo/fixtures/provisional/`:
`deliveries.json`, `delivery.json` and `delivery-approve.json`.
`delivery-approve-given.json` and `delivery-approve-unknown.json` are unchanged
from `main`, so the script does not list them. `devenv tasks run studio:ci`
prints the same names through the same script; no provisional file is taken for
an emitted one.

## 5.2 Design system and keyboard

The view uses `Studio.DesignSystem.Components` (`segmented`, `btn`, `field`,
`textInput`, `badge`, `emptyState`) and the token stylesheet only. The switch,
the filter choices, the rows and the Approve control are `button` elements;
the name is a labelled `input`; the current step is marked with the text
"current", a waiting delivery with "waits for a person"; the Approve control is
disabled while the name is empty or the write is in flight. `elm-review` and
the colour-literal lint pass (see 5.4).

## 5.4 Validation

```bash
$ openspec validate mnemo-deliveries --strict
Change 'mnemo-deliveries' is valid
```

A first run answered `Ambiguous item 'mnemo-deliveries' matches both a change
and a spec.` The spec was `openspec/specs/mnemo-deliveries/spec.md`, emitted by
the already-merged change, archived as
`openspec/changes/archive/2026-12-01-mnemo-deliveries-superseded`. This change
replaces that capability: the old spec says a console that answers `404` hides
the view, while `mnemo-deliveries-view` says it shows "not served", and the new
list, board, switch and filter requirements supersede the three old ones. The
superseded spec is therefore retired in this change, so `mnemo-deliveries` names
the change alone and the plain command above is strict-valid; the `git diff`
shows the removal, and `mnemo-deliveries-view` is created when this change is
archived.

`openspec archive` names its destination `<date>-<change>`, and the superseded
change had the same name and was archived on the same day on `main`. Left as
`2026-12-01-mnemo-deliveries`, it made `openspec archive mnemo-deliveries` fail
with `Archive '2026-12-01-mnemo-deliveries' already exists.`, after the spec
updates had already been applied. The superseded archive is therefore renamed
with a `-superseded` suffix, which keeps its content and frees the name for this
change.

## 5.1 / 5.3 Not done

- **5.1** waits for `console-delivery` to be merged in `poc-graphos`; the
  contract is still proposed on `console-delivery-s1`.
- **5.3** needs a person and a console that serves `/api/deliveries`; the
  pinned console does not, so the live comparison and the timing of one read
  are deferred to the same merge. No approval was given for this check.
