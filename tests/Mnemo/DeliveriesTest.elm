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


loadedDeliveries : Deliveries.Model
loadedDeliveries =
    Deliveries.accept at listAnswer Deliveries.empty


boardModel : Deliveries.Model
boardModel =
    Deliveries.acceptBoard boardAnswer (Deliveries.startBoard "SOL-2060" loadedDeliveries)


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
        ]
