## Why

The Mnemo page names a run by its key: `openspec-release-20261201T101301-fdba`, or its short form
`fdba` with the workflow name beside it (`Format.shortRunId`, `RunList.elm:924`). A person who wants
"the run of the deliveries view" has to know its timestamp and suffix; the pull request of the same
work reads `openspec: mnemo-deliveries`, and the dev runs of `poc-graphos` open pull requests named
`console-orchestrators: slice 1`.

On 2026-12-01 the page listed five `openspec-release-2026112…` runs side by side, told apart only by
their suffixes (`a40a`, `0d53`, `2a7f`, `27b7`, `c4c9`); each had a pull request with a readable
title.

**The hypothesis, not a result:** a run named like its pull request is found and recognised at a
glance, in the list, in the graph and in the inbox.

## What Changes

- **A run name**, computed by the page from the run, the same in every view:
  - `openspec-release` with a `change` parameter: `openspec: <change>`, the title its draft pull
    request takes (`scripts/mnemo/openspec-release.sh`, `draft-pr`);
  - `studio-tweak` with a `name` parameter: `tweak: <name>`;
  - another workflow with a `change` parameter: `<workflow>: <change>`;
  - a workflow named `dev-<change>` (the dev runs of `poc-graphos`): `<change>`, the prefix of their
    pull requests (`<change>: slice N`);
  - otherwise: `<workflow> · <short id>`, as today.
- **The name is the run's title** in the run list, the graph header, the thread and the decisions;
  the workflow and the short id stay beside it in smaller text, and the full key stays the tooltip
  and the copied value. The run filter matches the name too.
- **The pull request of a run**, when one of its settled step runs answered a `number` and a `url`
  (`draft-pr`, `pr-sN`), is shown as a `#<number>` link beside the name in the run's detail.
- The parameters are read from the run object when the console serves them (`params`, decoded as
  optional); until then the rules that need a parameter fall through to the next one.

Not in this change: the console serving `params` in `/api/runs` (a `poc-graphos` change named in
design.md, decision 3); renaming runs in the store; a name typed by a person.

## Capabilities

### New Capabilities

- `mnemo-run-names`: the name of a run, where it is shown, and the link to its pull request.

### Modified Capabilities

None.

## Impact

- `src/Mnemo/Format.elm` (`runName`), `Decode.elm` (optional `params`), `RunList.elm`,
  `GraphView.elm`, the thread and decisions views, `tests/Mnemo/`, `README.md`.
- No new route; no write.
