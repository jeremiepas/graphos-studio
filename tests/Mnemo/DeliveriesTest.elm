module Mnemo.DeliveriesTest exposing (suite)

{-| The Deliveries view: the list of the selected space, the board of one, the
approval of a reached approval, and what a failed or unserved read leaves on the
page. No test reaches a console. The approval's answers are the contract
fixtures copied from `poc-graphos` (`Mnemo.Fixtures`); the list and the board of
a human step are the scenario data of `Mnemo.DeliveryScenarios`, because the
copied samples hold no human step, no synced or done delivery.
-}

import Expect
import Html.Attributes as A
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.Decode as Decode exposing (Board, Deliveries, Delivery, Session)
import Mnemo.Deliveries as Deliveries
import Mnemo.DeliveryScenarios as Scenarios
import Mnemo.Fixtures as Fixtures
import Mnemo.State as State
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time


decode : a -> D.Decoder a -> String -> a
decode fallback decoder raw =
    D.decodeString decoder raw |> Result.withDefault fallback


session : Session
session =
    decode (Session "console" [] 2 "" Nothing) Decode.sessionDecoder Fixtures.sessionJson


at : Time.Posix
at =
    Time.millisToPosix 0


listAnswer : Deliveries
listAnswer =
    decode { digest = Nothing, deliveries = [] } Decode.deliveriesDecoder Scenarios.deliveriesScenarioJson


{-| The list the pinned console emits (`Fixtures.deliveriesJson`): `SOL-1`
moving at `lc`, `SOL-2` waiting at `wt` for `w3`.
-}
emittedListAnswer : Deliveries
emittedListAnswer =
    decode { digest = Nothing, deliveries = [] } Decode.deliveriesDecoder Fixtures.deliveriesJson


deliveries : List Delivery
deliveries =
    listAnswer.deliveries


emptyListAnswer : Deliveries
emptyListAnswer =
    { digest = Just "empty", deliveries = [] }


emptyBoard : Board
emptyBoard =
    { workflow = ""
    , current = Nothing
    , blockers = []
    , steps = []
    , approvals = []
    , events = []
    , digest = Nothing
    , done = Nothing
    , total = Nothing
    , pullRequests = []
    , changes = []
    }


boardAnswer : Board
boardAnswer =
    decode emptyBoard Decode.boardDecoder Scenarios.deliveryHumanStepJson


{-| The board the pinned console emits (`Fixtures.deliveryJson`): `SOL-1` at
`lc`, five rows with the `g_x` gate.
-}
emittedBoardAnswer : Board
emittedBoardAnswer =
    decode emptyBoard Decode.boardDecoder Fixtures.deliveryJson


approveAnswer : Board
approveAnswer =
    decode emptyBoard Decode.boardDecoder Fixtures.deliveryApproveJson


loadedDeliveries : Deliveries.Model
loadedDeliveries =
    Deliveries.accept at listAnswer Deliveries.empty


boardModel : Deliveries.Model
boardModel =
    Deliveries.acceptBoard boardAnswer (Deliveries.startBoard "SOL-2062" loadedDeliveries)


{-| The board of `SOL-2` at `wt`: `w3` gates the current step, the delivery has
reached it, and it is not given, so it offers the Approve control.
-}
approvableBoard : Board
approvableBoard =
    { approveAnswer
        | approvals =
            List.map
                (\approval -> { approval | given = Nothing, reached = True })
                approveAnswer.approvals
    }


approvableModel : Deliveries.Model
approvableModel =
    Deliveries.acceptBoard approvableBoard (Deliveries.startBoard "SOL-2" loadedDeliveries)


model : Deliveries.Model -> App.Model
model deliveriesState =
    let
        base =
            App.initialModel
    in
    { base | session = Just session, now = at, deliveries = deliveriesState, listView = "deliveries" }


withName : String -> App.Model -> App.Model
withName name app =
    let
        proposal =
            app.proposal
    in
    { app | proposal = { proposal | by = name } }


boardData : Deliveries.Model -> Maybe Board
boardData deliveriesState =
    case Deliveries.board deliveriesState of
        Deliveries.BoardLoaded board ->
            Just board

        Deliveries.BoardStale stale ->
            stale.data

        _ ->
            Nothing


suite : Test
suite =
    describe "Mnemo.Deliveries"
        [ describe "the rule and the order"
            [ test "the delivery waits for a person on a human step" <|
                \_ ->
                    Expect.equal True (Deliveries.waitsForPerson (deliveryNamed "SOL-2062"))
            , test "a pending approval that gates the current step waits for a person" <|
                \_ ->
                    Expect.equal True (Deliveries.waitsForPerson (deliveryNamed "SOL-2"))
            , test "a pending approval that gates a later step does not wait" <|
                \_ ->
                    Expect.equal False (Deliveries.waitsForPerson (deliveryNamed "SOL-4"))
            , test "a done delivery does not wait and is moving neither" <|
                \_ ->
                    let
                        done =
                            deliveryNamed "SOL-3"
                    in
                    Expect.all
                        [ \_ -> Expect.equal False (Deliveries.waitsForPerson done)
                        , \_ -> Expect.equal True (Deliveries.isDone done)
                        , \_ -> Expect.equal False (Deliveries.isMoving done)
                        ]
                        ()
            , test "the rows are waiting, then moving, then done, each by issue" <|
                \_ ->
                    Expect.equal
                        [ "SOL-2", "SOL-2062", "SOL-4", "SOL-3" ]
                        (List.map .workflow (Deliveries.ordered deliveries))
            , test "the filter counts every choice and hides rows only" <|
                \_ ->
                    let
                        counts =
                            Deliveries.counts deliveries
                    in
                    Expect.all
                        [ \_ -> Expect.equal 4 counts.all
                        , \_ -> Expect.equal 2 counts.waiting
                        , \_ -> Expect.equal 1 counts.moving
                        , \_ -> Expect.equal 1 counts.done
                        , \_ -> Expect.equal [ "SOL-2062", "SOL-2" ] (List.map .workflow (Deliveries.filtered "waiting" deliveries))
                        , \_ -> Expect.equal [ "SOL-4" ] (List.map .workflow (Deliveries.filtered "moving" deliveries))
                        , \_ -> Expect.equal [ "SOL-3" ] (List.map .workflow (Deliveries.filtered "done" deliveries))
                        , \_ -> Expect.equal 4 (List.length (Deliveries.filtered "all" deliveries))
                        ]
                        ()
            , test "the texts say not synced, done and who does the step" <|
                \_ ->
                    Expect.all
                        [ \_ -> Expect.equal "not synced" (Deliveries.linearText (deliveryNamed "SOL-4"))
                        , \_ -> Expect.equal "done" (Deliveries.stepText (deliveryNamed "SOL-3"))
                        , \_ -> Expect.equal "a person" (Deliveries.who (deliveryNamed "SOL-2062"))
                        , \_ -> Expect.equal "claude-sonnet-4" (Deliveries.who (deliveryNamed "SOL-2"))
                        ]
                        ()
            , test "the header counts the deliveries that wait for a person" <|
                \_ ->
                    App.view (model loadedDeliveries)
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "2 waiting for a person" ]
            , test "the emitted list: SOL-2 waits for w3 at wt, SOL-1 moves, first the waiting one" <|
                \_ ->
                    let
                        emitted =
                            emittedListAnswer.deliveries

                        counts =
                            Deliveries.counts emitted
                    in
                    Expect.all
                        [ \_ -> Expect.equal [ "SOL-2", "SOL-1" ] (List.map .workflow (Deliveries.ordered emitted))
                        , \_ -> Expect.equal { all = 2, waiting = 1, moving = 1, done = 0 } counts
                        , \_ ->
                            App.view (model (Deliveries.accept at emittedListAnswer Deliveries.empty))
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "1 waiting for a person" ]
                        ]
                        ()
            ]
        , describe "the list"
            [ test "the rows show the issue, the stage, who, the counts and the pull requests" <|
                \_ ->
                    let
                        html =
                            App.view (model loadedDeliveries) |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "SOL-2062" ]
                        , \_ -> html |> Query.has [ Selector.text "step s10 · a person · 10 of 14" ]
                        , \_ -> html |> Query.has [ Selector.text "Pull requests: org/repo#98 OPEN" ]
                        , \_ -> html |> Query.has [ Selector.text "Blockers: 1" ]
                        , \_ -> html |> Query.has [ Selector.text "w3 given by Jeremie" ]
                        , \_ -> html |> Query.has [ Selector.text "w3 pending" ]
                        ]
                        ()
            , test "the rows are in the served order of decision 2" <|
                \_ ->
                    let
                        html =
                            App.view (model loadedDeliveries) |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-delivery-row" ]
                                |> Query.index 0
                                |> Query.has [ Selector.text "SOL-2" ]
                        , \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-delivery-row" ]
                                |> Query.index 3
                                |> Query.has [ Selector.text "SOL-3" ]
                        ]
                        ()
            , test "the waiting filter hides the moving and done rows and keeps the counts" <|
                \_ ->
                    let
                        base =
                            model loadedDeliveries

                        filtered =
                            { base | deliveryFilter = "waiting" }

                        html =
                            App.view filtered |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "all (4)" ]
                        , \_ -> html |> Query.has [ Selector.text "waiting for a person (2)" ]
                        , \_ -> html |> Query.has [ Selector.text "moving (1)" ]
                        , \_ -> html |> Query.has [ Selector.text "done (1)" ]
                        , \_ -> html |> Query.has [ Selector.text "SOL-2062" ]
                        , \_ -> html |> Query.has [ Selector.text "SOL-2" ]
                        , \_ -> html |> Query.hasNot [ Selector.text "SOL-4" ]
                        , \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-delivery-row" ]
                                |> Query.count (\count -> Expect.equal 2 count)
                        ]
                        ()
            , test "a never synced delivery says not synced" <|
                \_ ->
                    App.view (model loadedDeliveries)
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "not synced" ]
            , test "a space with no delivery says so" <|
                \_ ->
                    let
                        empty =
                            Deliveries.accept at emptyListAnswer Deliveries.empty
                    in
                    App.view (model empty)
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "This space has no delivery." ]
            , test "a console that does not serve the route says not served" <|
                \_ ->
                    let
                        html =
                            App.view (model (Deliveries.notServed loadedDeliveries))
                                |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.text
                                        "This console does not serve deliveries (GET /api/deliveries): not served."
                                    ]
                        , \_ -> html |> Query.hasNot [ Selector.class "mnemo-delivery-row" ]
                        , \_ ->
                            html
                                |> Query.find [ Selector.class "mnemo-notice" ]
                                |> Query.has [ Selector.text "Retry" ]
                        ]
                        ()
            , test "a failed poll keeps the last rows and names the route" <|
                \_ ->
                    let
                        stale =
                            Deliveries.fail at "GET /api/deliveries is unreachable. The last deliveries stay." loadedDeliveries

                        html =
                            App.view (model stale) |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "SOL-2062" ]
                        , \_ ->
                            html
                                |> Query.has
                                    [ Selector.text
                                        "GET /api/deliveries is unreachable. The last deliveries stay."
                                    ]
                        ]
                        ()
            , test "a 401 of the list keeps the last rows and shows the session expired" <|
                \_ ->
                    let
                        expired =
                            App.update (State.GotDeliveries at (Err Api.Unauthorized))
                                (model loadedDeliveries)
                                |> Tuple.first

                        html =
                            App.view expired |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Expect.equal True expired.sessionExpired
                        , \_ -> html |> Query.has [ Selector.text "SOL-2062" ]
                        , \_ -> html |> Query.has [ Selector.text "The session expired" ]
                        ]
                        ()
            ]
        , describe "the board"
            [ test "the human merge board shows every step, the current one marked" <|
                \_ ->
                    let
                        html =
                            App.view (model boardModel) |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-delivery-step" ]
                                |> Query.count (\count -> Expect.equal 14 count)
                        , \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-delivery-step-current" ]
                                |> Query.index 0
                                |> Query.has [ Selector.text "s10" ]
                        , \_ -> html |> Query.has [ Selector.text "human only" ]
                        ]
                        ()
            , test "a human step shows the backfill command as text and no record control" <|
                \_ ->
                    let
                        html =
                            App.view (model boardModel) |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.text
                                        "mnemo delivery backfill SOL-2062 --through s10 --summary \"<what was delivered>\""
                                    ]
                        , \_ -> html |> Query.hasNot [ Selector.text "Record s10" ]
                        ]
                        ()
            , test "an approval already given shows who and when and offers no control" <|
                \_ ->
                    let
                        html =
                            App.view (model boardModel) |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.text "w3 given by Jeremie at 2026-12-01T10:07:23Z" ]
                        , \_ -> html |> Query.has [ Selector.text " · gates s10" ]
                        , \_ -> html |> Query.hasNot [ Selector.text "Approve w3" ]
                        ]
                        ()
            , test "the board lists its events newest first with step, kind, summary, author and time" <|
                \_ ->
                    App.view (model boardModel)
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text
                                "2026-12-01T10:07:23Z · approve · s10 · w3 · Jeremie"
                            ]
            , test "every step is reachable by keyboard with a label" <|
                \_ ->
                    App.view (model boardModel)
                        |> Query.fromHtml
                        |> Query.findAll
                            [ Selector.class "mnemo-delivery-step"
                            , Selector.attribute (A.tabindex 0)
                            , Selector.attribute (A.attribute "role" "group")
                            ]
                        |> Query.count (\count -> Expect.equal 14 count)
            , test "the emitted board shows its five rows, lc current and the g_x gate" <|
                \_ ->
                    let
                        html =
                            App.view
                                (model
                                    (Deliveries.acceptBoard emittedBoardAnswer
                                        (Deliveries.startBoard "SOL-1"
                                            (Deliveries.accept at emittedListAnswer Deliveries.empty)
                                        )
                                    )
                                )
                                |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-delivery-step" ]
                                |> Query.count (\count -> Expect.equal 5 count)
                        , \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-delivery-step-current" ]
                                |> Query.index 0
                                |> Query.has [ Selector.text "lc" ]
                        , \_ -> html |> Query.has [ Selector.text "w3 given by ana at 2026-12-01T10:00:02Z" ]
                        , \_ -> html |> Query.hasNot [ Selector.text "Approve w3" ]
                        , \_ ->
                            -- The console names the current step `current` and a gate to confirm `confirm`;
                            -- both keep a tone, so the current step stays highlighted on the real console.
                            html
                                |> Query.findAll [ Selector.class "mnemo-delivery-step-current" ]
                                |> Query.index 0
                                |> Query.has [ Selector.class "badge-accent", Selector.text "current" ]
                        , \_ ->
                            html
                                |> Query.findAll [ Selector.class "badge-warning", Selector.text "confirm" ]
                                |> Query.count (Expect.equal 1)
                        ]
                        ()
            , test "an approval already given at wt shows Jeremie and offers no control" <|
                \_ ->
                    let
                        givenAtWt =
                            { approveAnswer
                                | approvals =
                                    List.map
                                        (\approval ->
                                            { approval
                                                | given = Just { by = "Jeremie", at = "2026-12-01T10:07:23Z" }
                                                , gates = "wt"
                                                , reached = True
                                            }
                                        )
                                        approveAnswer.approvals
                            }

                        givenModel =
                            Deliveries.acceptBoard givenAtWt (Deliveries.startBoard "SOL-2" loadedDeliveries)

                        html =
                            App.view (model givenModel) |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.text "w3 given by Jeremie at 2026-12-01T10:07:23Z" ]
                        , \_ -> html |> Query.has [ Selector.text " · gates wt" ]
                        , \_ -> html |> Query.hasNot [ Selector.text "Approve w3" ]
                        ]
                        ()
            , test "selecting a delivery reads its board" <|
                \_ ->
                    let
                        updated =
                            App.update (State.SelectDelivery "SOL-2062") (model loadedDeliveries)
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ ->
                            Expect.equal (Just "SOL-2062")
                                (Deliveries.selected updated.deliveries)
                        , \_ -> Expect.equal Nothing (boardData updated.deliveries)
                        ]
                        ()
            , test "the board's answer is kept when it is the selected delivery" <|
                \_ ->
                    let
                        selected =
                            App.update (State.SelectDelivery "SOL-2062") (model loadedDeliveries)
                                |> Tuple.first

                        updated =
                            App.update (State.GotDelivery "SOL-2062" (Ok boardAnswer)) selected
                                |> Tuple.first
                    in
                    Expect.equal (Just boardAnswer) (boardData updated.deliveries)
            , test "a board that is gone clears the selection and says so" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotDelivery "SOL-2062" (Err Api.NotFound))
                                (model boardModel)
                                |> Tuple.first

                        html =
                            App.view updated |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Expect.equal Nothing (Deliveries.selected updated.deliveries)
                        , \_ -> html |> Query.has [ Selector.text "The space no longer holds SOL-2062." ]
                        ]
                        ()
            , test "a board that fails keeps the last one and names the route" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotDelivery "SOL-2062" (Err (Api.BadStatus 500)))
                                (model boardModel)
                                |> Tuple.first
                    in
                    case Deliveries.board updated.deliveries of
                        Deliveries.BoardStale stale ->
                            Expect.all
                                [ \_ -> Expect.equal (Just boardAnswer) stale.data
                                , \_ ->
                                    Expect.equal True
                                        (String.contains "/api/deliveries/SOL-2062" stale.notice)
                                ]
                                ()

                        _ ->
                            Expect.fail "a failed board read did not mark the board stale"
            ]
        , describe "the approval"
            [ test "typing a name then clicking Approve w3 sends one write" <|
                \_ ->
                    let
                        html =
                            App.view (model approvableModel) |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.find [ Selector.class "mnemo-delivery-board" ]
                                |> Query.find [ Selector.tag "input" ]
                                |> Event.simulate (Event.input "ana")
                                |> Event.expect (State.SetBy "ana")
                        , \_ ->
                            html
                                |> Query.find [ Selector.class "mnemo-delivery-approve-control" ]
                                |> Query.find [ Selector.tag "button" ]
                                |> Event.simulate Event.click
                                |> Event.expect (State.ApproveDelivery "SOL-2" "w3")
                        ]
                        ()
            , test "the request posts the by to the console route with the CSRF header" <|
                \_ ->
                    let
                        request =
                            Api.deliveryApproval "SOL-2" "w3" { csrf = "csrf-token", by = "ana" }
                    in
                    Expect.all
                        [ \_ -> Expect.equal "POST" request.method
                        , \_ ->
                            Expect.equal "/api/deliveries/SOL-2/approvals/w3"
                                request.url
                        , \_ ->
                            Expect.equal
                                [ ( "X-CSRF-Token", "csrf-token" ), ( "Accept", "application/json" ) ]
                                request.headers
                        , \_ ->
                            Expect.equal
                                (Ok [ ( "by", "ana" ) ])
                                (D.decodeValue (D.keyValuePairs D.string) request.body
                                    |> Result.mapError D.errorToString
                                )
                        ]
                        ()
            , test "the write is listed among the page's writes" <|
                \_ ->
                    Expect.equal True
                        (List.member "POST /api/deliveries/<issue>/approvals/<approval>" Api.writes)
            , test "the control is disabled while it is posted and sends no second write" <|
                \_ ->
                    let
                        typed =
                            App.update (State.SetBy "ana") (withName "ana" (model approvableModel))
                                |> Tuple.first

                        sending =
                            App.update (State.ApproveDelivery "SOL-2" "w3") typed
                                |> Tuple.first

                        again =
                            App.update (State.ApproveDelivery "SOL-2" "w3") sending
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ ->
                            Expect.equal True
                                (Deliveries.isSending "SOL-2" "w3" sending.deliveries)
                        , \_ -> Expect.equal sending.deliveries again.deliveries
                        , \_ ->
                            Expect.equal
                                (Just approvableBoard)
                                (boardData sending.deliveries)
                        ]
                        ()
            , test "no name sends nothing" <|
                \_ ->
                    let
                        updated =
                            App.update (State.ApproveDelivery "SOL-2" "w3") (model approvableModel)
                                |> Tuple.first
                    in
                    Expect.equal False
                        (Deliveries.isSending "SOL-2" "w3" updated.deliveries)
            , test "a 200 shows w3 given by ana and removes the control" <|
                \_ ->
                    let
                        sending =
                            App.update (State.ApproveDelivery "SOL-2" "w3")
                                (withName "ana" (model approvableModel))
                                |> Tuple.first

                        approved =
                            App.update
                                (State.GotDeliveryApproval "SOL-2" "w3" (Ok (Api.Approved approveAnswer)))
                                sending
                                |> Tuple.first

                        html =
                            App.view approved |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.text "w3 given by ana at 2026-12-01T10:12:00Z"
                                    ]
                        , \_ -> html |> Query.hasNot [ Selector.text "Approve w3" ]
                        , \_ ->
                            Expect.equal (Just approveAnswer) (boardData approved.deliveries)
                        ]
                        ()
            , test "a 409 shows who gave it first and when, keeps the board pending and offers no second approval" <|
                \_ ->
                    let
                        sending =
                            App.update (State.ApproveDelivery "SOL-2" "w3")
                                (withName "ana" (model approvableModel))
                                |> Tuple.first

                        refused =
                            App.update
                                (State.GotDeliveryApproval "SOL-2"
                                    "w3"
                                    (Ok (Api.RefusedApproval (Decode.approvalRefusalFrom 409 Fixtures.deliveryApproveGivenJson)))
                                )
                                sending
                                |> Tuple.first

                        again =
                            App.update (State.ApproveDelivery "SOL-2" "w3") refused
                                |> Tuple.first

                        html =
                            App.view refused |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.text "w3 is already given by ana at 2026-12-01T10:00:02Z."
                                    ]
                        , \_ -> html |> Query.hasNot [ Selector.text "Approve w3" ]
                        , \_ ->
                            Expect.equal
                                Nothing
                                (boardData refused.deliveries
                                    |> Maybe.andThen
                                        (\board ->
                                            board.approvals
                                                |> List.head
                                                |> Maybe.andThen .given
                                        )
                                )
                        , \_ -> Expect.equal (Just approvableBoard) (boardData refused.deliveries)
                        , \_ -> Expect.equal True (Deliveries.isClosed "SOL-2" "w3" refused.deliveries)
                        , \_ -> Expect.equal refused.deliveries again.deliveries
                        ]
                        ()
            , test "a 404 keeps the board and names the declared approvals" <|
                \_ ->
                    let
                        sending =
                            App.update (State.ApproveDelivery "SOL-2" "w3")
                                (withName "ana" (model approvableModel))
                                |> Tuple.first

                        refused =
                            App.update
                                (State.GotDeliveryApproval "SOL-2"
                                    "w3"
                                    (Ok (Api.RefusedApproval (Decode.approvalRefusalFrom 404 Fixtures.deliveryApproveUnknownJson)))
                                )
                                sending
                                |> Tuple.first

                        html =
                            App.view refused |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just approvableBoard) (boardData refused.deliveries)
                        , \_ ->
                            html
                                |> Query.has
                                    [ Selector.text
                                        "The console refused the approval (HTTP 404): the catalogue declares w3."
                                    ]
                        , \_ -> Expect.equal False refused.sessionExpired
                        ]
                        ()
            , test "a 401 shows the session-expired message and keeps the board" <|
                \_ ->
                    let
                        sending =
                            App.update (State.ApproveDelivery "SOL-2" "w3")
                                (withName "ana" (model approvableModel))
                                |> Tuple.first

                        expired =
                            App.update
                                (State.GotDeliveryApproval "SOL-2" "w3" (Err Api.Unauthorized))
                                sending
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal True expired.sessionExpired
                        , \_ -> Expect.equal (Just approvableBoard) (boardData expired.deliveries)
                        ]
                        ()
            , test "an approval not reached waits without an Approve control" <|
                \_ ->
                    let
                        waiting =
                            { approveAnswer
                                | approvals =
                                    List.map
                                        (\approval -> { approval | reached = False, given = Nothing })
                                        approveAnswer.approvals
                            }

                        waitingModel =
                            Deliveries.acceptBoard waiting (Deliveries.startBoard "SOL-2" loadedDeliveries)

                        html =
                            App.view (model waitingModel) |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "w3 waiting" ]
                        , \_ -> html |> Query.has [ Selector.text " · not reached" ]
                        , \_ -> html |> Query.hasNot [ Selector.text "Approve w3" ]
                        ]
                        ()
            , test "an approval already given offers no control" <|
                \_ ->
                    App.view (model boardModel)
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.text "Approve w3" ]
            ]
        ]


deliveryNamed : String -> Delivery
deliveryNamed issue =
    deliveries
        |> List.filter (\delivery -> delivery.workflow == issue)
        |> List.head
        |> Maybe.withDefault
            { workflow = issue
            , linear = Nothing
            , current = Nothing
            , model = Nothing
            , done = 0
            , total = 0
            , prs = []
            , blockers = []
            , approvals = []
            , pullRequests = []
            }
