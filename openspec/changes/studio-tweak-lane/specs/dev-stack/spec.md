## ADDED Requirements

### Requirement: The bundles rebuild on save

`devenv shell -- studio-watch` SHALL build `public/studio.js` from `src/Main.elm` and
`public/mnemo/mnemo.js` from `src/Mnemo/Main.elm` once when it starts, and again each time a file
under `src/` or `elm.json` changes, without `--optimize`, until it is interrupted. After each build
it SHALL print one line per bundle saying whether it was built, with the time of day. A build that
fails SHALL print the compiler's output, leave the bundle of the last successful build in place, and
keep watching. `studio-watch` MUST NOT start or stop a server, and `devenv up` SHALL NOT start it:
the studio process keeps building once, optimized, before it serves.

#### Scenario: An edit is built

- **WHEN** `studio-watch` runs and `src/Mnemo/RunList.elm` is saved with a valid change
- **THEN** `public/mnemo/mnemo.js` is rebuilt within the time of one `elm make`, and a line says so

#### Scenario: A compile error keeps the last bundle

- **WHEN** `studio-watch` runs and a source is saved with a compile error
- **THEN** the compiler's output is printed, the bundles are those of the last successful build, and
  the next valid save builds again

#### Scenario: Not part of the stack

- **WHEN** `devenv up` is started
- **THEN** no watcher runs, and the studio process serves the optimized bundle it built
