# mnemo-run-names Specification

## Purpose

TBD - created by archiving change mnemo-run-names. Update Purpose after archive.

## Requirements

### Requirement: A run has a readable name

The page SHALL compute the name of a run with one pure function, from its workflow, its key and,
when the console serves them, its parameters: `openspec: <change>` for `openspec-release` with a
`change` parameter; `tweak: <name>` for `studio-tweak` with a `name` parameter; `<workflow>:
<change>` for another workflow with a `change` parameter; `<change>` for a workflow named
`dev-<change>`; otherwise `<workflow> · <short id>`. A parameter that is absent or empty SHALL let the
next rule apply. A run object without `params` SHALL decode.

#### Scenario: A release run

- **WHEN** a run of `openspec-release` has the parameter `change` `mnemo-deliveries`
- **THEN** its name is `openspec: mnemo-deliveries`

#### Scenario: A dev run of poc-graphos

- **WHEN** a run of `dev-console-orchestrators` has no parameter
- **THEN** its name is `console-orchestrators`

#### Scenario: Nothing to go on

- **WHEN** a run of `mnemo-issues` with the key `run|console|mnemo-issues-20261125T110149-bd66` has
  no parameter
- **THEN** its name is `mnemo-issues · bd66`

#### Scenario: A console that serves no parameters

- **WHEN** `/api/runs` answers run objects without `params`
- **THEN** the runs decode and the rules without a parameter apply

### Requirement: The name is shown wherever a run is named

The run list, the graph header of the selected run, the thread and the decisions SHALL show the
run's name as its title, with the workflow and the short id beside it in secondary text; the full key
SHALL stay the tooltip and the copied value. The run filter SHALL match the name as well as the
workflow and the key.

#### Scenario: The list

- **WHEN** the list shows the run of `openspec: mnemo-deliveries`
- **THEN** its row's title is `openspec: mnemo-deliveries`, with `openspec-release · fdba` beside it

#### Scenario: Filtering by name

- **WHEN** a person types `deliveries` in the run filter
- **THEN** the run named `openspec: mnemo-deliveries` stays listed

### Requirement: The run links to its pull request

The run's detail SHALL link to its pull request. When a settled step run of the selected run answered an output object with an integer `number` and a
string `url`, the run's detail SHALL show `#<number>` as a link to that url beside the name, from the
latest such step run. A run with none SHALL show no link.

#### Scenario: A release run with its draft pull request

- **WHEN** the step `draft-pr` of the run passed with `{"number": 18, "url": "https://github.com/x/y/pull/18"}`
- **THEN** the detail shows `#18` linking to that url
