## 1. The Decision section

- [x] 1.1 Restore the decision tests (200, 409, 422, approval, approval summary, question form,
      labels) in `tests/Mnemo/InspectorTest.elm`, opening the node first, and add "no pending
      decision shows no section". Verify: `elm-test` fails on them.
- [x] 1.2 Restore the view code in `Mnemo.Inspector` as the "Decision" section under the header.
      Verify: 1.1 passes.
- [x] 1.3 Re-read the run, graph, inbox and step run after a `200` write in `Mnemo.State`. Verify:
      a test on the commands of `GotApprove`.

## 2. Finish

- [x] 2.1 `elm-test`, `elm-review`, `elm make src/Mnemo/Main.elm`; open the PR.
