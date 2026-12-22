module Mnemo.InspectorTest exposing (suite)

{-| The node inspector (`mnemo-node-inspector`, tasks 1 and 2): closing the
inspector and the run, Escape, a late answer, the Status and Progress sections
and the decoding of `started` and `ended`.
-}

import Dict
import Expect
import Html.Attributes
import Json.Decode as D
import Json.Encode as E
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.Decode as Decode
import Mnemo.Fixtures as Fixtures
import Mnemo.Format as Format
import Mnemo.NodeView as Inspector
import Mnemo.State as State
import Studio.DesignSystem.Tokens as Tokens
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time


runKey : String
runKey =
    "run|poc|w-ins"


stepRunKey : String -> String
stepRunKey step =
    "steprun|poc|w-ins/" ++ step ++ "/-/1"


stepOf : String -> String -> Decode.Step
stepOf id status =
    { id = id
    , status = status
    , reason = Nothing
    , stepRuns =
        [ { key = stepRunKey id
          , item = Nothing
          , attempt = 1
          , status = status
          , reason = Nothing
          , started = "2026-12-01T10:00:00Z"
          , ended = Nothing
          }
        ]
    , gate = Nothing
    }


{-| Nine steps: s1 to s3 passed, s4 failed, s5 running, s6 to s9 not started.
-}
board : List Decode.Step
board =
    List.indexedMap
        (\index id ->
            stepOf id
                (if index < 3 then
                    "passed"

                 else if index == 3 then
                    "failed"

                 else if index == 4 then
                    "running"

                 else
                    "pending"
                )
        )
        [ "s1", "s2", "s3", "s4", "s5", "s6", "s7", "s8", "s9" ]


run : Decode.Run
run =
    { key = runKey
    , workflow = "w"
    , status = "running"
    , started = "2026-12-01T10:00:00Z"
    , ended = Nothing
    , stepRuns = 5
    , waiting = 0
    , tokens = Nothing
    , params = Nothing
    , stoppedBy = Nothing
    , held = False
    }


detailOf : String -> String -> Maybe String -> Decode.StepRunDetail
detailOf step status ended =
    { key = stepRunKey step
    , status = status
    , attempt = 2
    , reason = Nothing
    , started = Just "2026-12-01T10:00:00Z"
    , ended = ended
    , cardTokens = 1200
    , promptTokens = 3400
    , output = Nothing
    , outputText = Nothing
    , page = Just "/step-runs/x"
    , log = Nothing
    , traceId = Nothing
    , spanId = Nothing
    , grafanaUrl = Nothing
    , logPruned = False
    , evidenceChecks = []
    , changes = Nothing
    , grants = []
    , trace = Just { mode = "content", modelCalls = 3, toolCalls = 5, content = True, unavailable = Nothing }
    }


{-| The page with the run selected, its graph, and the step `s4` open.
-}
opened : State.Model
opened =
    let
        base =
            State.initialModel
    in
    { base
        | selectedRun = Just runKey
        , runDetail = Just { run = run, steps = board }
        , graph = Just (Decode.Graph runKey "w" [] [])
        , graphViewport = Just { scale = 2, x = 10, y = 20 }
        , selectedStep = Just "s4"
        , stepRun = Just (detailOf "s4" "passed" (Just "2026-12-01T10:01:30Z"))
        , now = Time.millisToPosix 1796119290000
    }


closed : State.Model
closed =
    let
        ( model, _ ) =
            State.update State.CloseInspector opened
    in
    model


suite : Test
suite =
    describe "mnemo-node-inspector: close, Status and Progress"
        [ describe "decoding"
            [ test "started and ended come from the step-run fixture, a null ended is Nothing" <|
                \_ ->
                    case D.decodeString Decode.stepRunDetailDecoder Fixtures.stepRunJson of
                        Ok detail ->
                            Expect.equal ( detail.started, detail.ended ) ( Just "2026-11-26T09:04:20Z", Nothing )

                        Err err ->
                            Expect.fail (D.errorToString err)
            , test "a missing ended or started still decodes" <|
                \_ ->
                    case D.decodeString Decode.stepRunDetailDecoder """{"key":"k","status":"passed","attempt":1}""" of
                        Ok detail ->
                            Expect.equal ( detail.started, detail.ended ) ( Nothing, Nothing )

                        Err err ->
                            Expect.fail (D.errorToString err)
            , test "an ended time decodes" <|
                \_ ->
                    case D.decodeString Decode.stepRunDetailDecoder """{"key":"k","status":"passed","attempt":1,"started":"2026-12-01T10:00:00Z","ended":"2026-12-01T10:01:30Z"}""" of
                        Ok detail ->
                            Expect.equal detail.ended (Just "2026-12-01T10:01:30Z")

                        Err err ->
                            Expect.fail (D.errorToString err)
            ]
        , describe "progress"
            [ test "9 steps: 3 passed, 1 failed, 1 running, 4 not started, step 4 of 9" <|
                \_ ->
                    Expect.equal
                        (Inspector.progress board (Just "s4"))
                        { passed = 3, failed = 1, running = 1, waiting = 0, notStarted = 4, total = 9, position = Just 4 }
            , test "waiting and queued count as waiting, an unknown step has no position" <|
                \_ ->
                    let
                        p =
                            Inspector.progress [ stepOf "a" "waiting", stepOf "b" "queued", stepOf "c" "skipped" ] (Just "zzz")
                    in
                    Expect.equal ( p.waiting, p.notStarted, p.position ) ( 2, 1, Nothing )
            , test "no steps gives zeros" <|
                \_ ->
                    Expect.equal (Inspector.progress [] Nothing).total 0
            ]
        , describe "closing"
            [ test "CloseInspector clears the step run, its notice and its key and keeps the viewport" <|
                \_ ->
                    Expect.all
                        [ \m -> Expect.equal ( m.stepRun, m.selectedStep, m.stepRunNotice ) ( Nothing, Nothing, Nothing )
                        , \m -> Expect.equal m.graphViewport (Just { scale = 2, x = 10, y = 20 })
                        , \m -> Expect.equal m.selectedRun (Just runKey)
                        ]
                        closed
            , test "CloseRun clears the selected run and what selecting it set" <|
                \_ ->
                    let
                        ( model, _ ) =
                            State.update State.CloseRun opened
                    in
                    Expect.all
                        [ \m -> Expect.equal ( m.selectedRun, m.selectedStep, m.stepRun ) ( Nothing, Nothing, Nothing )
                        , \m -> Expect.equal ( m.runDetail, m.graph, m.graphViewport ) ( Nothing, Nothing, Nothing )
                        , \m -> Expect.equal (Dict.size m.thread.stepRuns) 0
                        ]
                        model
            , test "a late GotStepRun for a closed key is dropped" <|
                \_ ->
                    let
                        ( model, _ ) =
                            State.update (State.GotStepRun (Ok (detailOf "s4" "passed" Nothing))) closed
                    in
                    Expect.equal ( model.stepRun, model.selectedStep ) ( Nothing, Nothing )
            , test "a GotStepRun for another key than the open one is dropped" <|
                \_ ->
                    let
                        ( model, _ ) =
                            State.update (State.GotStepRun (Ok (detailOf "s1" "passed" Nothing)))
                                { opened | stepRun = Nothing }
                    in
                    Expect.equal model.stepRun Nothing
            , test "a late failed GotStepRun after closing shows no notice" <|
                \_ ->
                    let
                        ( model, _ ) =
                            State.update (State.GotStepRun (Err Api.Network)) closed
                    in
                    Expect.equal model.stepRunNotice Nothing
            , test "late GotRun and GotGraph for a closed run are dropped" <|
                \_ ->
                    let
                        ( afterClose, _ ) =
                            State.update State.CloseRun opened

                        ( a, _ ) =
                            State.update (State.GotRun (Ok { run = run, steps = board })) afterClose

                        ( b, _ ) =
                            State.update (State.GotGraph (Ok (Decode.Graph runKey "w" [] []))) a
                    in
                    Expect.equal ( b.runDetail, b.graph ) ( Nothing, Nothing )
            , test "Escape twice closes the inspector, then the run" <|
                \_ ->
                    let
                        ( first, _ ) =
                            State.update State.GraphEscape opened

                        ( second, _ ) =
                            State.update State.GraphEscape first
                    in
                    Expect.equal
                        ( ( first.selectedStep, first.selectedRun ), ( second.selectedStep, second.selectedRun ) )
                        ( ( Nothing, Just runKey ), ( Nothing, Nothing ) )
            , test "Escape inside the inspector sends CloseInspector" <|
                \_ ->
                    App.view opened
                        |> Query.fromHtml
                        |> Query.find [ Selector.id "mnemo-inspector" ]
                        |> Event.simulate (Event.custom "keydown" (E.object [ ( "key", E.string "Escape" ) ]))
                        |> Event.expect State.CloseInspector
            , test "Escape on the graph sends GraphEscape, another key sends nothing" <|
                \_ ->
                    let
                        graph =
                            App.view opened
                                |> Query.fromHtml
                                |> Query.find [ Selector.attribute (Html.Attributes.attribute "aria-label" "Graph of w") ]
                    in
                    Expect.all
                        [ \_ ->
                            graph
                                |> Event.simulate (Event.custom "keydown" (E.object [ ( "key", E.string "Escape" ) ]))
                                |> Event.expect State.GraphEscape
                        , \_ ->
                            graph
                                |> Event.simulate (Event.custom "keydown" (E.object [ ( "key", E.string "a" ) ]))
                                |> Event.toResult
                                |> Expect.err
                        ]
                        ()
            ]
        , describe "the page"
            [ test "no side column and no inspector with no node open, the run has a close control" <|
                \_ ->
                    let
                        html =
                            App.view closed |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Query.hasNot [ Selector.class "mnemo-graph-side" ] html
                        , \_ -> Query.hasNot [ Selector.id "mnemo-inspector" ] html
                        , \_ -> Query.has [ Selector.attribute (Html.Attributes.attribute "aria-label" "Close the run") ] html
                        ]
                        ()
            , test "an open node shows the side column, the close control and the split layout" <|
                \_ ->
                    let
                        html =
                            App.view opened |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Query.has [ Selector.class "mnemo-graph-side", Selector.id "mnemo-inspector" ] html
                        , \_ -> Query.has [ Selector.class "mnemo-graph-layout-split" ] html
                        , \_ -> Query.has [ Selector.attribute (Html.Attributes.attribute "aria-label" "Close the node view") ] html
                        ]
                        ()
            , test "a passed node: status, attempt, duration, tokens and call counts" <|
                \_ ->
                    App.view opened
                        |> Query.fromHtml
                        |> Query.find [ Selector.id "mnemo-inspector" ]
                        |> Expect.all
                            [ Query.has [ Selector.text "passed" ]
                            , Query.has [ Selector.text "1 min 30 s" ]
                            , Query.has [ Selector.text "3 model calls" ]
                            , Query.has [ Selector.text "5 tool calls" ]
                            , Query.has [ Selector.text "card 1.2k" ]
                            , Query.has [ Selector.text "Open the transcript ↗" ]
                            , Query.hasNot [ Selector.text "running for" ]
                            ]
            , test "a running node shows how long it has been running and no end" <|
                \_ ->
                    let
                        model =
                            { opened | stepRun = Just (detailOf "s4" "running" Nothing) }
                    in
                    App.view model
                        |> Query.fromHtml
                        |> Query.find [ Selector.id "mnemo-inspector" ]
                        |> Expect.all
                            [ Query.has [ Selector.text "running for" ]
                            , Query.hasNot [ Selector.text "ended" ]
                            ]
            , test "the progress section reads the figures and the position" <|
                \_ ->
                    App.view opened
                        |> Query.fromHtml
                        |> Query.find [ Selector.id "mnemo-inspector" ]
                        |> Expect.all
                            [ Query.has [ Selector.text "3 passed, 1 failed, 1 running, 0 waiting, 4 not started of 9" ]
                            , Query.has [ Selector.text "step 4 of 9" ]
                            ]
            , test "the selected node is marked as pressed" <|
                \_ ->
                    let
                        graph =
                            Decode.Graph runKey
                                "w"
                                [ { id = "s4", executor = "x", layer = 0, foreach = False } ]
                                []
                    in
                    App.view { opened | graph = Just graph }
                        |> Query.fromHtml
                        |> Query.find [ Selector.id "mnemo-node-s4" ]
                        |> Query.has [ Selector.attribute (Html.Attributes.attribute "aria-pressed" "true") ]
            ]
        , describe "long durations and waiting"
            [ test "a duration of more than a day reads in days and hours" <|
                \_ ->
                    Expect.equal
                        [ Format.duration (Time.millisToPosix 0) "2026-12-01T00:00:00Z" (Just "2026-12-21T09:02:00Z")
                        , Format.duration (Time.millisToPosix 0) "2026-12-01T00:00:00Z" (Just "2026-12-03T00:00:00Z")
                        , Format.duration (Time.millisToPosix 0) "2026-12-01T00:00:00Z" (Just "2026-12-01T23:01:00Z")
                        ]
                        [ "20 d 9 h", "2 d", "23 h 1 min" ]
            , test "a waiting step run with no end says waiting for" <|
                \_ ->
                    let
                        model =
                            { opened | stepRun = Just (detailOf "s4" "waiting" Nothing) }
                    in
                    App.view model
                        |> Query.fromHtml
                        |> Query.find [ Selector.id "mnemo-inspector" ]
                        |> Expect.all
                            [ Query.has [ Selector.text "waiting for" ]
                            , Query.hasNot [ Selector.text "running for" ]
                            ]
            ]
        , describe "node labels"
            [ test "an id of up to 18 characters is shown whole, a longer one is cut with the full id as the tooltip" <|
                \_ ->
                    let
                        longId =
                            "write-the-proposal-and-tasks"

                        graph =
                            Decode.Graph runKey
                                "w"
                                [ { id = "propose-change", executor = "x", layer = 0, foreach = False }
                                , { id = longId, executor = "x", layer = 1, foreach = False }
                                ]
                                []

                        html =
                            App.view { closed | graph = Just graph } |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Query.has [ Selector.text "propose-change" ] html
                        , \_ -> Query.has [ Selector.text longId ] html
                        , \_ -> Query.has [ Selector.text "write-the-proposa…" ] html
                        ]
                        ()
            ]
        , describe "focus mode and layout"
            [ test "while a run is selected the spaces and runs columns are hidden" <|
                \_ ->
                    let
                        html =
                            App.view closed |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Query.hasNot [ Selector.class "mnemo-spaces" ] html
                        , \_ -> Query.hasNot [ Selector.class "mnemo-runs" ] html
                        ]
                        ()
            , test "closing the run brings the columns back" <|
                \_ ->
                    let
                        ( afterClose, _ ) =
                            State.update State.CloseRun opened

                        html =
                            App.view afterClose |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Query.has [ Selector.class "mnemo-spaces" ] html
                        , \_ -> Query.has [ Selector.class "mnemo-runs" ] html
                        ]
                        ()
            , test "the graph layout is the one-column class with no inspector and the split class with one" <|
                \_ ->
                    Expect.all
                        [ \_ ->
                            App.view closed
                                |> Query.fromHtml
                                |> Query.find [ Selector.class "mnemo-graph-layout" ]
                                |> Query.hasNot [ Selector.class "mnemo-graph-layout-split" ]
                        , \_ ->
                            App.view opened
                                |> Query.fromHtml
                                |> Query.has [ Selector.class "mnemo-graph-layout", Selector.class "mnemo-graph-layout-split" ]
                        ]
                        ()
            , test "the styles give the split a fixed-width panel and the graph a floor" <|
                \_ ->
                    let
                        css =
                            Tokens.stylesheet Tokens.Light
                    in
                    Expect.all
                        [ \_ -> Expect.equal True (String.contains "minmax(480px,1fr) clamp(380px,32vw,520px)" css)
                        , \_ -> Expect.equal True (String.contains ".mnemo-detail-grid{display:grid;grid-template-columns:minmax(0,1fr)" css)
                        ]
                        ()
            ]
        ]
