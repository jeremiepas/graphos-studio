# Verification — mnemo-run-names

Measured on 2026-12-09 from the branch, read-only: every check below runs on the
fixtures and writes nothing.

## 1.1 The name and the optional parameters

`tests/Mnemo/FormatTest.elm` holds the four scenarios of *A run has a readable
name* on `Format.runName`: the release run (`openspec: mnemo-deliveries`), the
dev run of `poc-graphos` (`console-orchestrators`), the run with nothing to go
on (`mnemo-issues · bd66`), and the console that serves no parameters. The
fixture `tests/Mnemo/fixtures/provisional/runs-with-params.json` is a copy of
`runs.json` with one `params` on its `openspec-release` run; the other runs keep
no `params` and decode too. `tests/Mnemo/DecoderTest.elm` decodes the field as
optional: a run without `params` decodes, and a renamed field fails.

The provisional fixture is named by `.scripts/provisional-fixtures.sh` in
`devenv tasks run studio:ci`, so a hand-written shape is never taken for an
emitted one.

## 2.1 Where the name is shown

`Format.runName` is the one function every view calls. The list row, the graph
header, the conversation and its decisions show the name as the title and the
workflow with the short id beside it in secondary text; the full key stays the
tooltip and the copied value. The filter matches the name as well as the
workflow and the key, case-insensitively.

`tests/Mnemo/AppTest.elm` covers it:

- *The list*: the row of the `openspec-release` run reads `openspec:
  mnemo-deliveries` with `openspec-release · r3` beside it.
- *Filtering by name*: typing `deliveries` keeps exactly the run named
  `openspec: mnemo-deliveries`.
- The graph header of the selected run and the conversation (`plan`, with
  `dev-plan · waiting-1` beside it) show the same name, so a decision inside the
  conversation is read under its run's name.

## 2.2 The link to the pull request

`tests/Mnemo/AppTest.elm` covers both sides: the `draft-pr` step run that passed
with `{"number": 18, "url": "https://github.com/x/y/pull/18"}` shows `#18`
linking to that URL beside the name, and a run whose step runs name no pull
request shows no link. `Format.pullRequest` keeps the latest settled such step
run.

## 3.1 The README

`README.md` names the rules (`openspec: <change>`, `tweak: <name>`,
`<workflow>: <change>`, `<change>` for `dev-<change>`, otherwise
`<workflow> · <short id>`), says where the name is shown, and says that an
`openspec-release` run keeps its short form in the list until the console serves
`params`.

## 3.2 The live check — not done

The dev stack pins `jeremiepas/poc-graphos` at
`d5d7b6e3cb66e46b8cc52d854cdd00e083b36cbe` (`dev-stack/pins.json`), whose
`mnemo/src/Mnemo/Domain/Console.hs` and
`mnemo/src/Mnemo/Infrastructure/Console.hs` carry no `params` field: the pinned
console cannot serve the parameters the name rules read, and its runs would all
fall through to the short form. The live read of the list and of the selected
run therefore needs the console change that adds `params` and a person in front
of it; it is deferred to that pin move, like the live checks of the earlier
changes. The fixtures and the tests above are the contract until then.

## Validation

```bash
$ devenv tasks run studio:ci
$ devenv shell -- elm-test
Passed: 429
Failed: 0
```

`openspec validate mnemo-run-names --strict` is run before the archive.
