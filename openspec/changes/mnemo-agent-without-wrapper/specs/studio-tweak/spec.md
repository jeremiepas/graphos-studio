## MODIFIED Requirements

### Requirement: A tweak has its own state and agent target

A tweak SHALL record its name, worktree and branch in `<git directory>/mnemo/studio-tweak.state`,
apart from the state of `openspec-release`, so that a tweak can run while a release run of the same
checkout is in progress. The tweak's `develop` step SHALL work in the tweak's worktree through
`cwd: "${worktree.worktree}"` (`mnemo-agent-delegates`), not through a wrapper that reads a state
file. The `develop` step SHALL use the delegate target `studio-tweak-agent`. A second tweak started
in a checkout whose tweak state names a worktree that still exists SHALL be refused by `prepare`,
naming the tweak in progress.

#### Scenario: A tweak beside a release run

- **WHEN** an `openspec-release` run of the checkout is in `develop` and a tweak is started
- **THEN** the tweak's agent works in the worktree of the tweak, and the release state is unchanged

#### Scenario: The release agent is unchanged

- **WHEN** a tweak state exists and an `openspec-release` run reaches `develop`
- **THEN** the release's agent works in the worktree its own `worktree` step answered

#### Scenario: Two tweaks in one checkout

- **WHEN** a tweak is started while another's worktree exists
- **THEN** `prepare` fails naming the tweak in progress, and creates nothing
