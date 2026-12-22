## Context

`Mnemo.RunControl` holds the pure rules and request values of the controls; `Mnemo.State` sends one
control at a time and `gotRerun` refreshes the run, graph, list and step run on a `200`.
The console's retry is `["runs", seg, "retry"]` (form fields `by`, `step`, `note`; `409` on a
refusal, a JSON `{"error"}` when `Accept` asks for JSON, `{"recorded":"grant",...}` on success). It
grants one attempt but launches nothing.

## Decisions

1. **A new `RetryStep` target of `RunControl`, answered through `GotRerun`.** The panel reuses the
   one-pending-control rule, the phase display and the refresh. The note is the shared `runControl.note`.
2. **Two requests, one answer.** `Api.retryWithNote` chains the retry and the resume as one `Task`;
   a refused retry ends there (the console wrote nothing); the answer is the resume's run object and
   launch, so the existing success handling applies. *Rejected:* two messages, which would let the
   person see a granted-but-not-resumed state with no way to tell it from a stuck one.
3. **The form route, for now.** The console has no `/api/runs/<run>/retry` (poc-graphos #93). The
   studio uses the route that exists and will switch when #93 lands.
4. **Offered on a failed step of a failed run only**, the console's own rule; a held run or a missing
   name disables it with the reason.
5. **Context shown above the note**: the step run's `reason` and the last 12 lines of its standard
   error (standard output when the error is empty), from data the page already holds.

## Risks

A retry recorded, then a resume refused (a process took the run): the page says the retry is
recorded and the resume was refused; *Run* in the rail resumes it.
