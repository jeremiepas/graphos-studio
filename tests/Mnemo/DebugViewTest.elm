module Mnemo.DebugViewTest exposing (suite)

{-| `mnemo-node-view`: the Debug view. The steps it draws and the ones it marks
as blocking, the way back to the run graph, and the dialog the step run had with
the model, read from the copied trace fixtures.
-}

import Expect
import Html.Attributes as A
import Json.Decode as D
import Json.Encode as E
import Mnemo.App as App
import Mnemo.Decode as Decode
import Mnemo.Fixtures as Fixtures
import Mnemo.State as State
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector as Selector


runKey : String
runKey =
    "run|poc|graph-1"


stepRunKey : String -> String
stepRunKey id =
    "steprun|poc|graph-1/" ++ id ++ "/-/1"


run : Decode.Run
run =
    { key = runKey
    , workflow = "w-graph"
    , status = "running"
    , started = "2026-11-22T00:00:00Z"
    , ended = Nothing
    , stepRuns = 6
    , waiting = 0
    , tokens = Nothing
    , params = Nothing
    , stoppedBy = Nothing
    , held = False
    }


graph : Decode.Graph
graph =
    D.decodeString Decode.graphDecoder Fixtures.runGraphJson
        |> Result.withDefault (Decode.Graph runKey "w-graph" [] [])


stepRun : String -> String -> Decode.StepRun
stepRun id status =
    { key = stepRunKey id
    , item = Nothing
    , attempt = 1
    , status = status
    , reason = Nothing
    , started = "2026-11-22T00:00:00Z"
    , ended = Nothing
    }


step : String -> String -> Decode.Step
step id status =
    { id = id
    , status = status
    , reason = Nothing
    , stepRuns = [ stepRun id status ]
    , gate = Nothing
    }


{-| The six steps of `run-graph.json`, every one passed unless the given list
names it.
-}
graphSteps : List ( String, String ) -> List Decode.Step
graphSteps changed =
    List.map
        (\id ->
            step id
                (List.filterMap
                    (\( changedId, status ) ->
                        if changedId == id then
                            Just status

                        else
                            Nothing
                    )
                    changed
                    |> List.head
                    |> Maybe.withDefault "passed"
                )
        )
        [ "plan", "left", "right", "join", "fan", "after" ]


{-| A chain `b → d` and `c → d`, the step `d` pending.
-}
blockingGraph : Decode.Graph
blockingGraph =
    { run = runKey
    , workflow = "w-graph"
    , nodes =
        [ { id = "b", executor = "command", foreach = False, layer = 0 }
        , { id = "c", executor = "command", foreach = False, layer = 0 }
        , { id = "d", executor = "command", foreach = False, layer = 1 }
        ]
    , edges =
        [ { from = "b", to = "d", implied = False }
        , { from = "c", to = "d", implied = False }
        ]
    }


blockingSteps : List Decode.Step
blockingSteps =
    [ step "b" "failed"
    , { id = "c", status = "passed", reason = Nothing, stepRuns = [], gate = Nothing }
    , { id = "d", status = "pending", reason = Nothing, stepRuns = [], gate = Nothing }
    ]


modelOn : Decode.Graph -> String -> List Decode.Step -> State.Model
modelOn aGraph target steps =
    let
        base =
            State.initialModel
    in
    { base
        | session = Just (Decode.Session "poc" [ "poc" ] 2 "csrf" Nothing)
        , selectedRun = Just runKey
        , runDetail = Just { run = run, steps = steps }
        , graph = Just aGraph
        , selectedStep = Just target
    }


opened : Decode.Graph -> String -> List Decode.Step -> State.Model
opened aGraph target steps =
    State.update (State.DebugSelect target) (modelOn aGraph target steps)
        |> Tuple.first


detailOf : String -> Bool -> Decode.StepRunDetail
detailOf id _ =
    { key = stepRunKey id
    , status = "passed"
    , attempt = 1
    , reason = Nothing
    , started = Just "2026-11-22T00:00:00Z"
    , ended = Just "2026-11-22T00:01:00Z"
    , cardTokens = 0
    , promptTokens = 0
    , output = Nothing
    , outputText = Nothing
    , page = Nothing
    , trace = Nothing
    , log = Nothing
    , traceId = Nothing
    , spanId = Nothing
    , grafanaUrl = Nothing
    , logPruned = False
    , evidenceChecks = []
    , changes = Nothing
    , grants = []
    }


trace : Decode.Trace
trace =
    D.decodeString Decode.traceDecoder Fixtures.stepRunTraceJson
        |> Result.withDefault (Decode.Trace "" Nothing Nothing [])


sizesTrace : Decode.Trace
sizesTrace =
    D.decodeString Decode.traceDecoder Fixtures.stepRunTraceSizesJson
        |> Result.withDefault (Decode.Trace "" Nothing Nothing [])


loaded : String -> Decode.Trace -> State.Model -> State.Model
loaded target value state =
    { state
        | stepRun = Just (detailOf target False)
        , trace = State.TraceLoaded (stepRunKey target) value
    }


debug : State.Model -> Query.Single State.Msg
debug state =
    App.view state
        |> Query.fromHtml
        |> Query.find [ Selector.class "mnemo-debug" ]


debugBody : State.Model -> Query.Single State.Msg
debugBody state =
    debug state
        |> Query.find [ Selector.class "mnemo-debug-body" ]


suite : Test
suite =
    describe "mnemo-node-view: the Debug view"
        [ describe "the dependencies it draws"
            [ test "draws the ancestors, the step and the descendants" <|
                \_ ->
                    let
                        state =
                            opened graph "join" (graphSteps [])
                    in
                    debugBody state
                        |> Expect.all
                            [ Query.has [ Selector.text "plan" ]
                            , Query.has [ Selector.text "left" ]
                            , Query.has [ Selector.text "right" ]
                            , Query.has [ Selector.text "join" ]
                            , Query.has [ Selector.text "fan" ]
                            , Query.has [ Selector.text "after" ]
                            , Query.hasNot [ Selector.text "another" ]
                            ]
            , test "draws an unrelated step neither before nor after" <|
                \_ ->
                    let
                        state =
                            opened graph "left" (graphSteps [])
                    in
                    debugBody state
                        |> Expect.all
                            [ Query.has [ Selector.text "plan" ]
                            , Query.has [ Selector.text "join" ]
                            , Query.has [ Selector.text "fan" ]
                            , Query.has [ Selector.text "after" ]
                            , Query.hasNot [ Selector.text "right" ]
                            ]
            , test "draws an implied edge in the implied style" <|
                \_ ->
                    let
                        state =
                            opened graph "join" (graphSteps [])
                    in
                    debugBody state
                        |> Query.has
                            [ Selector.attribute (A.attribute "stroke-dasharray" "5 4") ]
            , test "names the steps that block a pending node, and only those" <|
                \_ ->
                    let
                        state =
                            opened blockingGraph "d" blockingSteps
                    in
                    debug state
                        |> Expect.all
                            [ Query.has [ Selector.text "b (failed) blocks d." ]
                            , Query.hasNot [ Selector.text "c (passed) blocks d." ]
                            ]
            ]
        , describe "the way back"
            [ test "Back to the run graph closes Debug and keeps the viewport" <|
                \_ ->
                    let
                        viewport =
                            { scale = 2, x = 12, y = -4 }

                        state =
                            let
                                base =
                                    opened graph "join" (graphSteps [])
                            in
                            { base | graphViewport = Just viewport }

                        ( closed, _ ) =
                            State.update State.CloseDebug state
                    in
                    Expect.all
                        [ \_ -> Expect.equal closed.debugOf Nothing
                        , \_ -> Expect.equal closed.graphViewport (Just viewport)
                        , \_ ->
                            App.view closed
                                |> Query.fromHtml
                                |> Expect.all
                                    [ Query.has [ Selector.class "mnemo-graph-viewport" ]
                                    , Query.hasNot [ Selector.class "mnemo-debug" ]
                                    ]
                        ]
                        ()
            , test "Escape closes Debug" <|
                \_ ->
                    opened graph "join" (graphSteps [])
                        |> debug
                        |> Event.simulate (Event.custom "keydown" (E.object [ ( "key", E.string "Escape" ) ]))
                        |> Event.expect State.CloseDebug
            , test "keeps the node view beside the Debug view" <|
                \_ ->
                    opened graph "join" (graphSteps [])
                        |> App.view
                        |> Query.fromHtml
                        |> Query.has [ Selector.class "mnemo-graph-side", Selector.class "mnemo-rail" ]
            , test "no trace is requested before Debug" <|
                \_ ->
                    let
                        ( state, _ ) =
                            State.update (State.SelectNode "join") (modelOn graph "join" (graphSteps []))
                    in
                    Expect.all
                        [ \_ -> Expect.equal state.debugOf Nothing
                        , \_ -> Expect.equal state.trace State.TraceIdle
                        ]
                        ()
            ]
        , describe "the dialog with the model"
            [ test "shows two calls, numbered, with their messages, response, reasoning and tools" <|
                \_ ->
                    let
                        state =
                            loaded "join" trace (opened graph "join" (graphSteps []))
                    in
                    debug state
                        |> Expect.all
                            [ Query.has [ Selector.text "Call 1" ]
                            , Query.has [ Selector.text "Call 2" ]
                            , Query.has [ Selector.text "system" ]
                            , Query.has [ Selector.text "user" ]
                            , Query.has [ Selector.text "You answer in one line." ]
                            , Query.has [ Selector.text "Which file holds the rules?" ]
                            , Query.has [ Selector.text "tool read_file" ]
                            , Query.has [ Selector.text "ok" ]
                            , Query.has [ Selector.text "The tool returned the file." ]
                            ]
            , test "opens the last call and leaves the earlier one closed" <|
                \_ ->
                    let
                        state =
                            loaded "join" trace (opened graph "join" (graphSteps []))
                    in
                    debug state
                        |> Query.findAll [ Selector.tag "details" ]
                        |> Query.index 0
                        |> Query.hasNot [ Selector.attribute (A.attribute "open" "") ]
            , test "a mode without content says so and shows no call" <|
                \_ ->
                    let
                        state =
                            loaded "join" { sizesTrace | unavailable = Nothing } (opened graph "join" (graphSteps []))
                    in
                    debug state
                        |> Expect.all
                            [ Query.has [ Selector.text "The content of the calls was not recorded in mode sizes." ]
                            , Query.hasNot [ Selector.text "Call 1" ]
                            ]
            , test "an unavailable trace shows the console's reason" <|
                \_ ->
                    let
                        state =
                            loaded "join" sizesTrace (opened graph "join" (graphSteps []))
                    in
                    debug state
                        |> Query.has
                            [ Selector.text "trace content was not recorded: the mode was sizes, so only the metadata is kept" ]
            , test "a step run that made no call says so" <|
                \_ ->
                    let
                        state =
                            loaded "join" (Decode.Trace "" Nothing Nothing []) (opened graph "join" (graphSteps []))
                    in
                    debug state
                        |> Query.has [ Selector.text "This step run made no model call." ]
            , test "a step with no step run says so" <|
                \_ ->
                    let
                        state =
                            opened graph
                                "plan"
                                [ { id = "plan", status = "pending", reason = Nothing, stepRuns = [], gate = Nothing } ]
                    in
                    debug state
                        |> Query.has [ Selector.text "This step has no step run, so it has no dialog." ]
            , test "a console without the route says it does not serve the dialog" <|
                \_ ->
                    let
                        openedState =
                            opened graph "join" (graphSteps [])

                        state =
                            { openedState | trace = State.TraceMissing (stepRunKey "join") }
                    in
                    debug state
                        |> Expect.all
                            [ Query.has [ Selector.text "This console does not serve the dialog of the step run." ]
                            , Query.hasNot [ Selector.class "mnemo-notice-error" ]
                            ]
            , test "a failed read keeps the dependencies and the node view, with a retry" <|
                \_ ->
                    let
                        openedState =
                            opened graph "join" (graphSteps [])

                        state =
                            { openedState | trace = State.TraceFailed (stepRunKey "join") "the console did not answer" }
                    in
                    App.view state
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.text "the console did not answer" ]
                            , Query.has [ Selector.tag "button", Selector.text "Retry the dialog" ]
                            , Query.has [ Selector.class "mnemo-debug-body" ]
                            , Query.has [ Selector.class "mnemo-rail" ]
                            ]
            , test "markup in a response is shown as text, never as markup" <|
                \_ ->
                    let
                        hostile =
                            { trace
                                | calls =
                                    List.indexedMap
                                        (\index call ->
                                            if index == 0 then
                                                { call | response = Just "<script>alert(1)</script> [a](https://example.test)" }

                                            else
                                                call
                                        )
                                        trace.calls
                            }

                        state =
                            loaded "join" hostile (opened graph "join" (graphSteps []))
                    in
                    debug state
                        |> Expect.all
                            [ Query.has [ Selector.text "<script>alert(1)</script> [a](https://example.test)" ]
                            , Query.hasNot [ Selector.tag "script" ]
                            , Query.hasNot [ Selector.tag "a" ]
                            ]
            ]
        ]
