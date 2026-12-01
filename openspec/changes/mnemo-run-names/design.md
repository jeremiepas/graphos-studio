## Context

`/api/runs` serves `key`, `workflow`, `status`, times, counts and tokens; not the parameters. The
step runs of a run, with their outputs, are read for the selected run (`/api/runs/<run>`,
`/api/step-runs/<step-run>`). `Format.shortRunId` gives the last segment of a key.

## Goals / Non-Goals

**Goals:** one readable name per run, the same everywhere; the pull request at hand.
**Non-Goals:** a name stored on the run; renaming; a name a person types.

## Decisions

### 1. One pure function, `Format.runName`

Every view calls it, so a rule changes in one place and is tested on its own.
*Rejected: a name per view.* They would drift.

### 2. The rules follow the pull request titles

`openspec: <change>` is the title `openspec-release.sh` gives the draft pull request; `<change>` is
the prefix of the dev pull requests of `poc-graphos` (`<change>: slice N`). A person sees the same
words in GitHub and on the page.

### 3. The parameters come from the console, later

Until the console serves `params` on a run, the `change` of an `openspec-release` run is unknown to
the list, and such a run keeps `openspec-release · <short id>`. The change that adds `params` to the
run object of `/api/runs` and `/api/runs/<run>` belongs to `poc-graphos` (a small, read-only
addition); this change decodes the field as optional so it works before and after.
*Rejected: reading each run's `context` step output for the list.* One request per run per poll.
For the selected run the detail is already read, so the name there uses the `context` step output
(`{change, idea}`) when `params` is absent.

## Risks / Trade-offs

- **Two names for one run until the console serves `params`** → the list keeps the short form for
  `openspec-release` runs, the detail shows the full name; both carry the short id.

## Open Questions

None.
