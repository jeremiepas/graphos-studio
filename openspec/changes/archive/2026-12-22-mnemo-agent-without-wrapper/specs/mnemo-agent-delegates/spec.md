## Purpose

How the delegate steps of the studio's mnemo workflows run their agent: the command line, the
directory it works in, how its answer is read, and the events that feed the node chat.

## ADDED Requirements

### Requirement: The agent works in the run's worktree without a wrapper

Each delegate step that works in a worktree SHALL set `cwd: "${worktree.worktree}"`: the `develop`
and `review` steps of `openspec-release` and the `develop` step of `studio-tweak`. That way their agent works in the worktree its own run created.
No delegate step of the studio's workflows SHALL depend on a wrapper script to choose its directory.
`scripts/mnemo/agent.sh` SHALL not exist. The `proposal` step SHALL keep running in the checkout.

#### Scenario: Develop in the run's worktree

- **WHEN** an `openspec-release` run reaches `develop` after its `worktree` step answered
  `/home/u/w/feat`
- **THEN** the agent's working directory is `/home/u/w/feat`, and the step run's answer on the
  console holds that `cwd`

#### Scenario: A tweak beside a release

- **WHEN** a tweak and a release run are both in `develop`
- **THEN** each agent works in its own run's worktree

#### Scenario: The checks

- **WHEN** `.scripts/studio-tweak-check.sh` runs
- **THEN** it fails if a delegate step that depends on `worktree` has no `cwd`, or if
  `scripts/mnemo/agent.sh` exists

### Requirement: The agent prints events and still answers

The documented space configuration SHALL define the delegates `studio-agent` and
`studio-tweak-agent` as `opencode run --auto --format json --model <model>`, with
`answer_from: assistant_text`. A delegate step's answer SHALL be read from the agent's assistant
text, and its standard output SHALL be the JSON events that the node chat shows as turns.

#### Scenario: A develop step answers

- **WHEN** the `develop` step of a tweak runs with the documented configuration on the dev stack
- **THEN** its answer holds `head` and `summary`, and its transcript holds opencode events

#### Scenario: The chat follows it

- **WHEN** the person opens that `develop` node while it runs
- **THEN** the chat shows its turns (messages, tool calls with their results) as they arrive

### Requirement: The raw log is shown without terminal codes

When the node chat falls back to a step run's log, it SHALL remove ANSI escape sequences (colour
and cursor codes) from the text it shows, and the copy action SHALL copy the cleaned text.

#### Scenario: opencode's coloured output

- **WHEN** a log line is `\u001b[0m→ \u001b[0mRead src/Mnemo`
- **THEN** the chat shows `→ Read src/Mnemo`
