module Mnemo.DeliveryLinksTest exposing (suite)

{-| The pull requests of a delivery as links (graphos-studio #22), the summary
of what a person approves (#23) and every space of the memory graph (#24). The
answers are the provisional copies of the files `console-delivery-links-spaces`
emits in `poc-graphos` (`Mnemo.Fixtures`); no test reaches a console.
-}

import Expect
import Html
import Html.Attributes as A
import Json.Decode as D
import Mnemo.App as App
import Mnemo.Decode as Decode exposing (Board, Deliveries, Session)
import Mnemo.Deliveries as Deliveries
import Mnemo.DeliveryScenarios as Scenarios
import Mnemo.Fixtures as Fixtures
import Mnemo.Spaces as Spaces
import Mnemo.Summary as Summary
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time


at : Time.Posix
at =
    Time.millisToPosix 0


session : Session
session =
    D.decodeString Decode.sessionDecoder Fixtures.sessionJson
        |> Result.withDefault (Session "console" [ "console", "graphos-studio" ] 2 "" Nothing)


linkedList : Deliveries
linkedList =
    D.decodeString Decode.deliveriesDecoder Fixtures.deliveriesJson
        |> Result.withDefault { digest = Nothing, deliveries = [] }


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


pendingBoard : Board
pendingBoard =
    D.decodeString Decode.boardDecoder Fixtures.deliveryPendingJson
        |> Result.withDefault emptyBoard


listed : Deliveries.Model
listed =
    Deliveries.accept at linkedList Deliveries.empty


withBoard : Board -> Deliveries.Model
withBoard board =
    Deliveries.acceptBoard board (Deliveries.startBoard board.workflow listed)


model : Deliveries.Model -> App.Model
model deliveriesState =
    let
        base =
            App.initialModel
    in
    { base | session = Just session, now = at, deliveries = deliveriesState, listView = "deliveries" }


named : App.Model -> App.Model
named app =
    let
        proposal =
            app.proposal
    in
    { app | proposal = { proposal | by = "ana" } }


prLink : List Selector.Selector
prLink =
    [ Selector.tag "a"
    , Selector.attribute (A.href "https://github.com/acme/repo/pull/7")
    , Selector.attribute (A.target "_blank")
    , Selector.attribute (A.rel "noopener noreferrer")
    , Selector.text "acme/repo#7"
    ]


pullRequest : Decode.PullRequest
pullRequest =
    { repo = "acme/repo", number = 9, title = "t", state = "OPEN", merged = False, url = Nothing }


event : String -> String -> Decode.DeliveryEvent
event step time =
    { step = step, kind = "record", summary = "recorded " ++ step, by = Just "walker", at = time, evidence = [ "checked" ], pr = Just 7 }


spaceList : Maybe Decode.SpaceList
spaceList =
    D.decodeString Decode.spaceListDecoder Fixtures.spacesJson |> Result.toMaybe


spacesModel : Spaces.State -> App.Model
spacesModel state =
    let
        base =
            App.initialModel
    in
    { base | session = Just session, spaces = state }


suite : Test
suite =
    describe "Mnemo delivery links, approval summary and spaces"
        [ describe "pull request links (#22)"
            [ test "the list decodes the linked pull request with the console's URL" <|
                \_ ->
                    List.map .pullRequests linkedList.deliveries
                        |> Expect.equal
                            [ []
                            , [ { repo = "acme/repo"
                                , number = 7
                                , title = "Worktree of the delivery"
                                , state = "OPEN"
                                , merged = False
                                , url = Just "https://github.com/acme/repo/pull/7"
                                }
                              ]
                            ]
            , test "a console without pull_requests decodes none, and the board no count" <|
                \_ ->
                    Expect.all
                        [ \_ ->
                            D.decodeString Decode.deliveriesDecoder Scenarios.deliveriesScenarioJson
                                |> Result.map (.deliveries >> List.all (.pullRequests >> List.isEmpty))
                                |> Expect.equal (Ok True)
                        , \_ ->
                            D.decodeString Decode.boardDecoder Scenarios.deliveryHumanStepJson
                                |> Result.map (\b -> ( b.done, b.pullRequests, b.changes ))
                                |> Expect.equal (Ok ( Nothing, [], [] ))
                        ]
                        ()
            , test "the row is a labelled group" <|
                \_ ->
                    App.view (model listed)
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.class "mnemo-delivery-row"
                            , Selector.attribute (A.attribute "role" "group")
                            , Selector.attribute (A.attribute "aria-label" "Delivery SOL-2")
                            ]
            , test "the counts error of the list is said once in the panel" <|
                \_ ->
                    App.view (spacesModel (Spaces.receive { spaces = [], error = Just "the instance is down", digest = Nothing } Spaces.initial))
                        |> Query.fromHtml
                        |> Query.findAll [ Selector.text "The counts are not available: the instance is down" ]
                        |> Query.count (Expect.equal 1)
            , test "the row links the pull request in a new tab, outside the select button" <|
                \_ ->
                    let
                        html =
                            App.view (model listed) |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has prLink
                        , \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-delivery-row-select" ]
                                |> Query.each (Query.hasNot [ Selector.tag "a" ])
                        , \_ -> html |> Query.has [ Selector.text "Pull requests: none" ]
                        ]
                        ()
            , test "the board of the selected delivery lists its pull request as a link" <|
                \_ ->
                    App.view (model (withBoard pendingBoard))
                        |> Query.fromHtml
                        |> Query.find [ Selector.class "mnemo-delivery-board" ]
                        |> Query.has prLink
            , test "a pull request without a URL is text, never a guessed link" <|
                \_ ->
                    Expect.all
                        [ \_ -> Summary.pullRequestLink pullRequest |> Expect.equal Nothing
                        , \_ -> Summary.pullRequestLink { pullRequest | url = Just "javascript:alert(1)" } |> Expect.equal Nothing
                        , \_ ->
                            Html.div [] (Summary.viewPullRequestsLine "Pull requests: " [ pullRequest ] [])
                                |> Query.fromHtml
                                |> Expect.all
                                    [ Query.hasNot [ Selector.tag "a" ]
                                    , Query.has [ Selector.text "acme/repo#9 OPEN" ]
                                    ]
                        ]
                        ()
            ]
        , describe "the summary of an approval (#23)"
            [ test "a pending approval the delivery reached shows its summary before the Approve control" <|
                \_ ->
                    let
                        control =
                            App.view (named (model (withBoard pendingBoard)))
                                |> Query.fromHtml
                                |> Query.find [ Selector.class "mnemo-delivery-approve-control" ]
                    in
                    Expect.all
                        [ \c -> c |> Query.has [ Selector.class "mnemo-approval-summary" ]
                        , \c -> c |> Query.has [ Selector.tag "button", Selector.text "Approve w3" ]
                        , \c -> c |> Query.has [ Selector.text "w3 · W.3. Approbation" ]
                        , \c -> c |> Query.has [ Selector.text "wt · 1. Worktree · current" ]
                        , \c -> c |> Query.has [ Selector.text "step wt · 1 of 4 done" ]
                        , \c -> c |> Query.has [ Selector.text "W.3. Approbation is not given" ]
                        , \c -> c |> Query.has prLink
                        , \c -> c |> Query.has [ Selector.text "No event of this gate is available." ]
                        , \c -> c |> Query.has [ Selector.text "not available" ]
                        ]
                        control
            , test "the summary comes first inside the control" <|
                \_ ->
                    App.view (named (model (withBoard pendingBoard)))
                        |> Query.fromHtml
                        |> Query.find [ Selector.class "mnemo-delivery-approve-control" ]
                        |> Query.children []
                        |> Query.first
                        |> Query.has [ Selector.class "mnemo-approval-summary" ]
            , test "an approval already given shows no summary and no Approve control" <|
                \_ ->
                    let
                        given =
                            { pendingBoard
                                | approvals =
                                    List.map (\a -> { a | given = Just { by = "ana", at = "t" } }) pendingBoard.approvals
                            }

                        html =
                            App.view (named (model (withBoard given))) |> Query.fromHtml
                    in
                    Expect.all
                        [ Query.hasNot [ Selector.class "mnemo-approval-summary" ]
                        , Query.hasNot [ Selector.text "Approve w3" ]
                        ]
                        html
            , test "the recent events of the gate are newest first, three shown and the rest under more" <|
                \_ ->
                    let
                        board =
                            { pendingBoard
                                | events =
                                    [ event "wt" "t5", event "wt" "t4", event "s0" "t3", event "wt" "t2", event "wt" "t1", event "wt" "t0" ]
                            }

                        summary =
                            List.head board.approvals
                                |> Maybe.map (Summary.deliveryApprovalSummary board Nothing)
                    in
                    case summary of
                        Nothing ->
                            Expect.fail "the board holds no approval"

                        Just found ->
                            Expect.all
                                [ \s -> List.length s.events |> Expect.equal 5
                                , \s ->
                                    Summary.viewSummary s
                                        |> Query.fromHtml
                                        |> Query.has [ Selector.text "more (2)" ]
                                , \s ->
                                    List.head s.events
                                        |> Maybe.map (String.startsWith "t5 · record · wt")
                                        |> Expect.equal (Just True)
                                , \s ->
                                    List.head s.events
                                        |> Maybe.map (String.contains "evidence: checked")
                                        |> Expect.equal (Just True)
                                ]
                                found
            , test "a gate of the run thread summarises the run and says what is not available" <|
                \_ ->
                    case
                        D.decodeString Decode.inboxDecoder Fixtures.inboxJson
                            |> Result.withDefault []
                            |> List.filter (\d -> d.kind == Decode.Approval)
                            |> List.head
                    of
                        Nothing ->
                            Expect.fail "the inbox fixture holds no approval"

                        Just decision ->
                            Summary.viewSummary (Summary.gateSummary decision Nothing Nothing)
                                |> Query.fromHtml
                                |> Expect.all
                                    [ Query.has [ Selector.text "steprun|poc|waiting-1/gate/-/1" ]
                                    , Query.has [ Selector.text "Sign the report." ]
                                    , Query.has [ Selector.text "state not available" ]
                                    , Query.has [ Selector.text "No other step run of this run is available." ]
                                    ]
            ]
        , describe "every space (#24)"
            [ test "the list decodes served, selected, counts and hint" <|
                \_ ->
                    spaceList
                        |> Maybe.map (.spaces >> List.map (\e -> ( e.space, e.served, Maybe.map .runs e.counts )))
                        |> Expect.equal
                            (Just
                                [ ( "console", True, Just 2 )
                                , ( "graphos-studio", True, Just 0 )
                                , ( "homelab", False, Just 1 )
                                ]
                            )
            , test "a served space is selectable with its counts; another is listed with the hint and no control" <|
                \_ ->
                    case spaceList of
                        Nothing ->
                            Expect.fail "the spaces fixture does not decode"

                        Just list ->
                            let
                                html =
                                    App.view (spacesModel (Spaces.receive list Spaces.initial))
                                        |> Query.fromHtml
                                        |> Query.find [ Selector.class "mnemo-spaces" ]
                            in
                            Expect.all
                                [ Query.has [ Selector.tag "button", Selector.text "console" ]
                                , Query.has [ Selector.text "2 runs · 1 waiting · 0 failed · 0 deliveries · last 2026-12-01T09:00:00Z" ]
                                , Query.has [ Selector.text "Not served by this console" ]
                                , \h ->
                                    h
                                        |> Query.find [ Selector.class "mnemo-space-unserved" ]
                                        |> Expect.all
                                            [ Query.has [ Selector.text "homelab" ]
                                            , Query.has [ Selector.text "console.spaces" ]
                                            , Query.hasNot [ Selector.tag "button" ]
                                            ]
                                , \h ->
                                    h
                                        |> Query.findAll [ Selector.tag "button" ]
                                        |> Query.count (Expect.equal 2)
                                ]
                                html
            , test "a console that does not serve the list keeps the served spaces as before, without counts" <|
                \_ ->
                    let
                        html =
                            App.view (spacesModel Spaces.notServed)
                                |> Query.fromHtml
                                |> Query.find [ Selector.class "mnemo-spaces" ]
                    in
                    Expect.all
                        [ \h -> h |> Query.findAll [ Selector.tag "button" ] |> Query.count (Expect.equal 2)
                        , Query.hasNot [ Selector.text "counts not available" ]
                        , Query.hasNot [ Selector.text "Not served by this console" ]
                        ]
                        html
            , test "a failed read says the counts are not available and keeps the served spaces" <|
                \_ ->
                    let
                        html =
                            App.view (spacesModel (Spaces.fail "HTTP 503" Spaces.initial))
                                |> Query.fromHtml
                                |> Query.find [ Selector.class "mnemo-spaces" ]
                    in
                    Expect.all
                        [ \h -> h |> Query.findAll [ Selector.tag "button" ] |> Query.count (Expect.equal 2)
                        , Query.has [ Selector.text "The list of every space is not available: HTTP 503" ]
                        ]
                        html
            , test "the session's served spaces stay selectable whatever the list says" <|
                \_ ->
                    Spaces.entries session (Spaces.receive { spaces = [], error = Just "down", digest = Nothing } Spaces.initial)
                        |> List.map (\e -> ( e.space, e.served, e.selected ))
                        |> Expect.equal [ ( "console", True, True ), ( "graphos-studio", True, False ) ]
            ]
        ]
