## Decisions

- **The recorded manifest, not a fetch.** `poc-graphos` is private: `raw.githubusercontent.com` answers 404
  and the workflow token cannot read it. The manifest is small, so it is recorded next to the pin and compared
  with `git show <pin>:mnemo/test/fixtures/console-api/manifest.json` whenever a checkout is at hand. A
  later change can fetch it with a token or from the release tarball.
- **Mapping by name.** A studio file `tests/Mnemo/fixtures/<dir>/<name>` is a copy of `console-api/<name>`,
  or of `console-orchestrators/<name>` under the studio's `console-orchestrators/`. A name the manifest does
  not list is studio-only. `run.json`, `runs.json`, `session.json` and `step-run.json` share a name with a
  published file but are answers written for the page tests (space `console`), so they are listed as studio-owned.
- **One version, two readers.** The manifest's `api_version` is the record; `expectedApiVersion` in Elm
  cannot read it, so the drift check compares them.
