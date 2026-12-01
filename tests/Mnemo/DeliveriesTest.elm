module Mnemo.DeliveriesTest exposing (suite)

{-| The Deliveries view: the deliveries of the selected space, the board of one,
and what a failed or unserved read leaves on the page. Every answer comes from
a fixture; no test reaches a console.
-}

import Expect
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.Decode as Decode exposing (Board, Deliveries, Session)
import Mnemo.Deliveries as Deliveries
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
    decode (Session "console" [] 2 "") Decode.sessionDecoder Fixtures.sessionJson


at : Time.Posix
at =
    Time.millisToPosix 0


listAnswer : Deliveries
listAnswer =
    decode { digest = Nothing, deliveries = [] } Decode.deliveriesDecoder Fixtures.deliveriesJson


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
    }


boardAnswer : Board
boardAnswer =
    decode emptyBoard Decode.boardDecoder Fixtures.deliveryJson


approveAnswer : Board
approveAnswer =
    decode emptyBoard Decode.boardDecoder Fixtures.deliveryApproveJson


loadedDeliveries : Deliveries.Model
loadedDeliveries =
    Deliveries.accept at listAnswer Deliveries.empty


boardModel : Deliveries.Model
boardModel =
    Deliveries.acceptBoard boardAnswer (Deliveries.startBoard "SOL-2060" loadedDeliveries)


{-| The same board at `wt`: `w3` gates the current step, is reached and is not
given, so it offers the Approve control.
-}
approvableBoard : Board
approvableBoard =
    { boardAnswer
        | current = Just "wt"
        , steps = List.map (\step -> { step | current = step.id == "wt" }) boardAnswer.steps
        , approvals = List.map (\approval -> { approval | given = Nothing, reached = True }) boardAnswer.approvals
    }


approvableModel : Deliveries.Model
approvableModel =
    Deliveries.acceptBoard approvableBoard (Deliveries.startBoard "SOL-2060" loadedDeliveries)


model : Deliveries.Model -> App.Model
model deliveries =
    let
        base =
            App.initialModel
    in
    { base | session = Just session, now = at, deliveries = deliveries }


boardData : Deliveries.Model -> Maybe Board
boardData deliveries =
    case Deliveries.board deliveries of
        Deliveries.BoardLoaded board ->
            Just board

        Deliveries.BoardStale stale ->
            stale.data

        _ ->
            Nothing


suite : Test
suite =
    describe "Mnemo.Deliveries"
        [ describe "the list"
            [ test "two deliveries: both rows show, the first says w3 given by ana" <|
                \_ ->
                    App.view (model loadedDeliveries)
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "SOL-1"
                            , Selector.text "SOL-2"
                            , Selector.text "w3 given by ana at 2026-12-01T10:07:23Z"
                            ]
            , test "a row shows the Linear state, the current step, the counts and the blockers" <|
                \_ ->
                    App.view (model loadedDeliveries)
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "In Progress"
                            , Selector.text "step wt · 1 of 4"
                            , Selector.text "Blockers: the pull request #14 has a failed check"
                            ]
            , test "a space with no delivery says so" <|
                \_ ->
                    let
                        empty =
                            Deliveries.accept at emptyListAnswer Deliveries.empty
                    in
                    App.view (model empty)
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "This space has no delivery." ]
            , test "a console that does not serve the route hides the view and says why" <|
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
                                        "This console does not serve deliveries (GET /api/deliveries)."
                                    ]
                        , \_ -> html |> Query.hasNot [ Selector.class "mnemo-delivery-row" ]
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
                        [ \_ -> html |> Query.has [ Selector.text "SOL-1" ]
                        , \_ ->
                            html
                                |> Query.has
                                    [ Selector.text
                                        "GET /api/deliveries is unreachable. The last deliveries stay."
                                    ]
                        ]
                        ()
            ]
        , describe "the board"
            [ test "w3 given by Jeremie at 10:07, and lc is the current step" <|
                \_ ->
                    let
                        html =
                            App.view (model boardModel) |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.text "w3 given by Jeremie at 2026-12-01T10:07:23Z"
                                    ]
                        , \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-delivery-step-current" ]
                                |> Query.index 0
                                |> Query.has [ Selector.text "lc" ]
                        , \_ -> html |> Query.has [ Selector.text "w3" ]
                        ]
                        ()
            , test "the board lists its steps in order with their state, gates and event" <|
                \_ ->
                    let
                        html =
                            App.view (model boardModel) |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "wt" ]
                        , \_ -> html |> Query.has [ Selector.text "Worktree" ]
                        , \_ -> html |> Query.has [ Selector.text "passed" ]
                        , \_ -> html |> Query.has [ Selector.text "w3" ]
                        , \_ -> html |> Query.has [ Selector.text "approve" ]
                        ]
                        ()
            , test "selecting a delivery reads its board" <|
                \_ ->
                    let
                        updated =
                            App.update (State.SelectDelivery "SOL-2060") (model loadedDeliveries)
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ ->
                            Expect.equal (Just "SOL-2060")
                                (Deliveries.selected updated.deliveries)
                        , \_ -> Expect.equal Nothing (boardData updated.deliveries)
                        ]
                        ()
            , test "the board's answer is kept when it is the selected delivery" <|
                \_ ->
                    let
                        selected =
                            App.update (State.SelectDelivery "SOL-2060") (model loadedDeliveries)
                                |> Tuple.first

                        updated =
                            App.update (State.GotDelivery "SOL-2060" (Ok boardAnswer)) selected
                                |> Tuple.first
                    in
                    Expect.equal (Just boardAnswer) (boardData updated.deliveries)
            , test "a board that fails keeps the last one and names the route" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotDelivery "SOL-2060" (Err (Api.BadStatus 500)))
                                (model boardModel)
                                |> Tuple.first
                    in
                    case Deliveries.board updated.deliveries of
                        Deliveries.BoardStale stale ->
                            Expect.all
                                [ \_ -> Expect.equal (Just boardAnswer) stale.data
                                , \_ ->
                                    Expect.equal True
                                        (String.contains "/api/deliveries/SOL-2060" stale.notice)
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
                                |> Event.expect (State.SetDeliveryBy "ana")
                        , \_ ->
                            html
                                |> Query.find [ Selector.class "mnemo-delivery-approve-control" ]
                                |> Query.find [ Selector.tag "button" ]
                                |> Event.simulate Event.click
                                |> Event.expect (State.ApproveDelivery "SOL-2060" "w3")
                        ]
                        ()
            , test "the request posts the by to the console route with the CSRF header" <|
                \_ ->
                    let
                        request =
                            Api.deliveryApproval "SOL-2060" "w3" { csrf = "csrf-token", by = "ana" }
                    in
                    Expect.all
                        [ \_ -> Expect.equal "POST" request.method
                        , \_ ->
                            Expect.equal "/api/deliveries/SOL-2060/approvals/w3"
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
                            App.update (State.SetDeliveryBy "ana") (model approvableModel)
                                |> Tuple.first

                        sending =
                            App.update (State.ApproveDelivery "SOL-2060" "w3") typed
                                |> Tuple.first

                        again =
                            App.update (State.ApproveDelivery "SOL-2060" "w3") sending
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ ->
                            Expect.equal True
                                (Deliveries.isSending "SOL-2060" "w3" sending.deliveries)
                        , \_ -> Expect.equal sending.deliveries again.deliveries
                        ]
                        ()
            , test "no name sends nothing" <|
                \_ ->
                    let
                        updated =
                            App.update (State.ApproveDelivery "SOL-2060" "w3") (model approvableModel)
                                |> Tuple.first
                    in
                    Expect.equal False
                        (Deliveries.isSending "SOL-2060" "w3" updated.deliveries)
            , test "a 200 shows w3 given by ana and removes the control" <|
                \_ ->
                    let
                        typed =
                            App.update (State.SetDeliveryBy "ana") (model approvableModel)
                                |> Tuple.first

                        sending =
                            App.update (State.ApproveDelivery "SOL-2060" "w3") typed
                                |> Tuple.first

                        approved =
                            App.update
                                (State.GotDeliveryApproval "SOL-2060" "w3" (Ok (Api.Approved approveAnswer)))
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
            , test "a 409 shows who gave it first and when, and offers no second approval" <|
                \_ ->
                    let
                        typed =
                            App.update (State.SetDeliveryBy "ana") (model approvableModel)
                                |> Tuple.first

                        sending =
                            App.update (State.ApproveDelivery "SOL-2060" "w3") typed
                                |> Tuple.first

                        refused =
                            App.update
                                (State.GotDeliveryApproval "SOL-2060" "w3"
                                    (Ok (Api.RefusedApproval (Decode.approvalRefusalFrom 409 Fixtures.deliveryApproveGivenJson)))
                                )
                                sending
                                |> Tuple.first

                        html =
                            App.view refused |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.text "w3 is already given by Jeremie at 2026-12-01T10:07:23Z."
                                    ]
                        , \_ -> html |> Query.hasNot [ Selector.text "Approve w3" ]
                        , \_ ->
                            Expect.equal
                                (Just { by = "Jeremie", at = "2026-12-01T10:07:23Z" })
                                (boardData refused.deliveries
                                    |> Maybe.andThen
                                        (\board ->
                                            board.approvals
                                                |> List.head
                                                |> Maybe.andThen .given
                                        )
                                )
                        ]
                        ()
            , test "a 404 keeps the board and names the declared approvals" <|
                \_ ->
                    let
                        typed =
                            App.update (State.SetDeliveryBy "ana") (model approvableModel)
                                |> Tuple.first

                        sending =
                            App.update (State.ApproveDelivery "SOL-2060" "w3") typed
                                |> Tuple.first

                        refused =
                            App.update
                                (State.GotDeliveryApproval "SOL-2060" "w3"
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
                        typed =
                            App.update (State.SetDeliveryBy "ana") (model approvableModel)
                                |> Tuple.first

                        sending =
                            App.update (State.ApproveDelivery "SOL-2060" "w3") typed
                                |> Tuple.first

                        expired =
                            App.update
                                (State.GotDeliveryApproval "SOL-2060" "w3" (Err Api.Unauthorized))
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
                            { boardAnswer
                                | current = Just "wt"
                                , approvals =
                                    List.map
                                        (\approval -> { approval | reached = False, given = Nothing })
                                        boardAnswer.approvals
                            }

                        waitingModel =
                            Deliveries.acceptBoard waiting (Deliveries.startBoard "SOL-2060" loadedDeliveries)

                        html =
                            App.view (model waitingModel) |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "w3 waiting" ]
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
