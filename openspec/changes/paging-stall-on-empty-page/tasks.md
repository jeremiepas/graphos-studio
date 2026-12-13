## 1. Acceptance by requested cursor

- [x] 1.1 Add `stalled` to `Residency.Progress` and `addCommunityPageFor` returning `Merged | Stalled | Refused` from the requested cursor; keep `addCommunityPage` as the ticketless form; verify with `elm-test tests/PagingOrderTest.elm`
- [x] 1.2 Make `Payload.nextPage` and `Payload.stillNeeded` return nothing for a stalled walk; verify with a `PayloadTest`/`PagingOrderTest` case

## 2. Studio wiring

- [x] 2.1 Pass the ticket's cursor from `gotCommunityPage`, raise an error toast without Retry on `Stalled`, and render "paging stopped" without the "Load next page" button; verify with `elm make src/Main.elm`

## 3. Tests

- [x] 3.1 Replace the "page split inside a member" test with the server-realistic `:skip` sequence (edge-only resumed page, split member ending the community) and add the stall and stale-answer cases; verify `elm-test` passes
- [x] 3.2 Run the full `studio:ci` commands (both Elm entries, `elm-test`, `elm-review`) and verify they pass
