module Mnemo.TraceLinksTest exposing (suite)

{-| `mnemo-trace-links`: the step-run detail with and without the trace ids,
the Grafana address checks, the Trace section of the node view, the trace health
answer and the Trace panel of the Configuration page, and the template rule of
the config editor. Every answer is a byte copy of poc-graphos `console-trace-links`
(#128) or a small inline body.
-}

import Expect
import Html.Attributes as A
import Json.Decode as D
import Json.Encode as E
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.Config as Config
import Mnemo.Decode as Decode
import Mnemo.Fixtures as Fixtures
import Mnemo.State as State
import Mnemo.TraceHealth as TraceHealth
import Mnemo.TraceLink as TraceLink
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time


decodeDetail : String -> Decode.StepRunDetail
decodeDetail raw =
    case D.decodeString Decode.stepRunDetailDecoder raw of
        Ok detail ->
            detail

        Err err ->
            Debug.todo (D.errorToString err)


decodeHealth : String -> Result D.Error TraceHealth.Health
decodeHealth =
    D.decodeString TraceHealth.decoder



-- THE NODE VIEW


runKey : String
runKey =
    "run|poc|r1"


run : Decode.Run
run =
    { key = runKey
    , workflow = "w"
    , status = "running"
    , started = "2026-12-01T10:00:00Z"
    , ended = Nothing
    , stepRuns = 1
    , waiting = 0
    , tokens = Nothing
    , params = Nothing
    , stoppedBy = Nothing
    , held = False
    }


board : List Decode.Step
board =
    [ { id = "think"
      , status = "passed"
      , reason = Nothing
      , stepRuns =
            [ { key = "steprun|poc|r1/think/-/1"
              , item = Nothing
              , attempt = 1
              , status = "passed"
              , reason = Nothing
              , started = "2026-12-22T00:00:00Z"
              , ended = Nothing
              }
            ]
      , gate = Nothing
      }
    ]


nodeWith : Decode.StepRunDetail -> State.Model
nodeWith detail =
    let
        base =
            State.initialModel
    in
    { base
        | selectedRun = Just runKey
        , runDetail = Just { run = run, steps = board }
        , graph = Just (Decode.Graph runKey "w" [] [])
        , selectedStep = Just "think"
        , stepRun = Just detail
        , now = Time.millisToPosix 1796119290000
    }


traceSection : Decode.StepRunDetail -> Query.Single State.Msg
traceSection detail =
    App.view (nodeWith detail)
        |> Query.fromHtml
        |> Query.find [ Selector.class "mnemo-step-trace" ]


withGrafana : Maybe String -> Decode.StepRunDetail
withGrafana url =
    let
        detail =
            decodeDetail Fixtures.consoleTraceStepRunGrafanaJson
    in
    { detail | grafanaUrl = url }



-- THE CONFIGURATION PAGE


traceConfigJson : String
traceConfigJson =
    """{"hash":"abc","read_only":false,"trace":{"mode":{"path":["trace","mode"],"path_text":"trace.mode","value":"sizes","default":"sizes","source":"file","type":"string","enum":["off","sizes","content"]},"dir":{"path":["trace","dir"],"path_text":"trace.dir","value":null,"default":null,"source":"default","type":"string","enum":[]},"grafana.url_template":{"path":["trace","grafana","url_template"],"path_text":"trace.grafana.url_template","value":null,"default":null,"source":"default","type":"string","enum":[]}}}"""


configContext : Config.Context
configContext =
    { csrf = Just "csrf", by = "ana" }


loadedConfig : Config.Model
loadedConfig =
    Config.update configContext (Config.GotView (Ok (D.decodeString D.value traceConfigJson |> Result.withDefault E.null))) Config.empty
        |> Tuple.first


configPage : TraceHealth.Load -> Query.Single State.Msg
configPage load =
    let
        session =
            D.decodeString Decode.sessionDecoder Fixtures.sessionJson
                |> Result.withDefault { space = "console", spaces = [], poll = 2, csrf = "", apiVersion = Nothing }

        base =
            State.initialModel
    in
    App.view { base | session = Just session, listView = "config", config = loadedConfig, traceHealth = load }
        |> Query.fromHtml


healthWith : String -> TraceHealth.Load
healthWith raw =
    case decodeHealth raw of
        Ok health ->
            TraceHealth.Loaded health

        Err err ->
            TraceHealth.Failed (D.errorToString err)


failedCollector : String
failedCollector =
    """{"mode":"content","dir":"/var/mnemo/traces","max_bytes_per_call":1000,"max_bytes_per_step":5000,"retain_days":3,"scope":"process","sinks":{"collector":{"configured":true,"last_success":"2026-12-22T09:00:00Z","last_failure":{"at":"2026-12-22T09:01:00Z","error":"the trace collector answered 503"}},"lens":{"configured":true,"last_failure":null,"last_success":null}},"grafana":{"configured":false},"digest":"d"}"""


suite : Test
suite =
    describe "mnemo-trace-links"
        [ describe "the step-run detail"
            [ test "ids from the console, no Grafana address without a template" <|
                \_ ->
                    let
                        detail =
                            decodeDetail Fixtures.consoleTraceStepRunJson
                    in
                    Expect.equal ( detail.traceId, detail.spanId, detail.grafanaUrl )
                        ( Just "8be981e8a9268ba0786bcaf6bb3cea2a", Just "1189308834b178ab", Nothing )
            , test "with a template the console answers the Grafana address" <|
                \_ ->
                    let
                        detail =
                            decodeDetail Fixtures.consoleTraceStepRunGrafanaJson
                    in
                    Expect.equal ( detail.traceId, detail.spanId, Maybe.map (String.startsWith "https://grafana.example/explore?") detail.grafanaUrl )
                        ( Just "73a8faca0f5c388700c8bfbead9a95bd", Just "d17dac5d59470d37", Just True )
            , test "a console older than the ids omits the three fields" <|
                \_ ->
                    let
                        detail =
                            decodeDetail Fixtures.stepRunLinksJson
                    in
                    Expect.equal ( detail.traceId, detail.spanId, detail.grafanaUrl ) ( Nothing, Nothing, Nothing )
            ]
        , describe "the address checks"
            [ test "a template naming the trace is accepted, with or without the span" <|
                \_ ->
                    Expect.equal
                        [ Ok "https://g.example/x?t={trace_id}", Ok "http://g/x?t={trace_id}&s={span_id}" ]
                        [ TraceLink.validateTemplate "https://g.example/x?t={trace_id}"
                        , TraceLink.validateTemplate "http://g/x?t={trace_id}&s={span_id}"
                        ]
            , test "a relative, other-scheme or trace-less template is refused with the rule" <|
                \_ ->
                    Expect.equal
                        [ Err "must start with http:// or https://"
                        , Err "must start with http:// or https://"
                        , Err "must contain {trace_id}"
                        , Err "names the unknown placeholder {tenant}; only {trace_id} and {span_id} are known"
                        ]
                        [ TraceLink.validateTemplate "/explore?t={trace_id}"
                        , TraceLink.validateTemplate "javascript:alert({trace_id})"
                        , TraceLink.validateTemplate "https://grafana.example/explore"
                        , TraceLink.validateTemplate "https://g/{tenant}/{trace_id}"
                        ]
            , test "the address of the console is a link only when absolute http(s) with a host" <|
                \_ ->
                    Expect.equal
                        [ True, False, False, False, False, False ]
                        (List.map (TraceLink.grafanaLink >> Result.toMaybe >> (/=) Nothing)
                            [ "https://grafana.example/explore?t=1"
                            , "/explore?t=1"
                            , "//grafana.example/x"
                            , "javascript:alert(1)"
                            , "https:///explore"
                            , "https://grafana.example/a b"
                            ]
                        )
            ]
        , describe "the Trace section of the node view"
            [ test "the id is shown and copyable, and Grafana opens in a new tab" <|
                \_ ->
                    let
                        section =
                            traceSection (decodeDetail Fixtures.consoleTraceStepRunGrafanaJson)
                    in
                    Expect.all
                        [ Query.has [ Selector.text "73a8faca0f5c388700c8bfbead9a95bd" ]
                        , Query.find [ Selector.id "trace-grafana" ]
                            >> Expect.all
                                [ Query.has [ Selector.text "Open in Grafana ↗" ]
                                , Query.has [ Selector.attribute (A.target "_blank"), Selector.attribute (A.rel "noopener noreferrer") ]
                                ]
                        , Query.find [ Selector.attribute (A.attribute "aria-label" "Copy the trace id") ]
                            >> Event.simulate Event.click
                            >> Event.expect (State.CopyDetail "73a8faca0f5c388700c8bfbead9a95bd")
                        , Query.has [ Selector.text "Open the transcript ↗" ]
                        ]
                        section
            , test "without a template the id stays and no Grafana link is offered" <|
                \_ ->
                    traceSection (decodeDetail Fixtures.consoleTraceStepRunJson)
                        |> Expect.all
                            [ Query.has [ Selector.text "8be981e8a9268ba0786bcaf6bb3cea2a" ]
                            , Query.has [ Selector.id "trace-grafana-none" ]
                            , Query.hasNot [ Selector.id "trace-grafana" ]
                            , Query.has [ Selector.text "Open the transcript ↗" ]
                            ]
            , test "a relative address is refused with its reason, and the transcript link stays" <|
                \_ ->
                    traceSection (withGrafana (Just "/explore?t=1"))
                        |> Expect.all
                            [ Query.hasNot [ Selector.id "trace-grafana" ]
                            , Query.has [ Selector.text "No Grafana link: the console's Grafana address is not an absolute http(s) URL." ]
                            , Query.has [ Selector.text "Open the transcript ↗" ]
                            ]
            , test "a javascript: address is never a link" <|
                \_ ->
                    traceSection (withGrafana (Just "javascript:alert(1)"))
                        |> Query.hasNot [ Selector.id "trace-grafana" ]
            , test "an older console: no id, no Grafana line, the transcript link as before" <|
                \_ ->
                    traceSection (decodeDetail Fixtures.stepRunLinksJson)
                        |> Expect.all
                            [ Query.hasNot [ Selector.id "trace-id" ]
                            , Query.hasNot [ Selector.id "trace-grafana" ]
                            , Query.hasNot [ Selector.id "trace-grafana-none" ]
                            , Query.has [ Selector.text "Open the transcript ↗" ]
                            ]
            ]
        , describe "the trace health answer"
            [ test "the real answer: settings, sinks in order, nothing pushed" <|
                \_ ->
                    case decodeHealth Fixtures.traceHealthJson of
                        Ok health ->
                            Expect.all
                                [ \h -> Expect.equal ( h.mode, h.dir ) ( "sizes", Nothing )
                                , \h -> Expect.equal ( h.retainDays, ( h.scope, h.grafanaConfigured ) ) ( Just 7, ( "process", True ) )
                                , \h ->
                                    Expect.equal
                                        (List.map (\sink -> ( sink.name, ( sink.configured, ( sink.lastSuccess, sink.lastFailure ) ) )) h.sinks)
                                        [ ( "lens", ( True, ( Nothing, Nothing ) ) ), ( "collector", ( False, ( Nothing, Nothing ) ) ) ]
                                ]
                                health

                        Err err ->
                            Expect.fail (D.errorToString err)
            , test "a failure carries its time and reason" <|
                \_ ->
                    case decodeHealth failedCollector of
                        Ok health ->
                            Expect.equal
                                (List.map (\sink -> sink.lastFailure |> Maybe.map (\f -> ( f.at, f.error ))) health.sinks)
                                [ Nothing, Just ( "2026-12-22T09:01:00Z", "the trace collector answered 503" ) ]

                        Err err ->
                            Expect.fail (D.errorToString err)
            ]
        , describe "the Trace panel of the Configuration page"
            [ test "an empty result is said to be unseen, never healthy" <|
                \_ ->
                    configPage (healthWith Fixtures.traceHealthJson)
                        |> Query.find [ Selector.id "trace-health" ]
                        |> Expect.all
                            [ Query.has [ Selector.id "trace-health-scope" ]
                            , Query.has [ Selector.text "does not mean the sink is healthy" ]
                            , Query.find [ Selector.id "trace-sink-lens" ] >> Query.has [ Selector.text "no push seen by this console" ]
                            , Query.find [ Selector.id "trace-sink-collector" ] >> Query.has [ Selector.text "not configured" ]
                            , Query.hasNot [ Selector.text "healthy:" ]
                            ]
            , test "a failure shows its time and error, a success its time, settings are listed" <|
                \_ ->
                    configPage (healthWith failedCollector)
                        |> Query.find [ Selector.id "trace-health" ]
                        |> Expect.all
                            [ Query.find [ Selector.id "trace-sink-collector" ]
                                >> Expect.all
                                    [ Query.has [ Selector.text "last success 2026-12-22T09:00:00Z" ]
                                    , Query.has [ Selector.text "2026-12-22T09:01:00Z: the trace collector answered 503" ]
                                    ]
                            , Query.has [ Selector.text "/var/mnemo/traces" ]
                            , Query.has [ Selector.text "1000 bytes" ]
                            , Query.has [ Selector.text "3 days" ]
                            ]
            , test "a 404 says the console does not report trace health yet" <|
                \_ ->
                    configPage TraceHealth.NotServed
                        |> Query.find [ Selector.id "trace-health-not-served" ]
                        |> Query.has [ Selector.text "This console does not report trace health yet" ]
            , test "a 404 is stored by the page, a decoded answer too" <|
                \_ ->
                    let
                        ( missing, _ ) =
                            State.update (State.GotTraceHealth (Err Api.NotFound)) State.initialModel

                        ( read, _ ) =
                            State.update (State.GotTraceHealth (decodeHealth Fixtures.traceHealthJson |> Result.mapError (D.errorToString >> Api.BadBody))) State.initialModel
                    in
                    Expect.equal
                        ( missing.traceHealth, isLoaded read.traceHealth )
                        ( TraceHealth.NotServed, True )
            , test "the trace.* leaves, with dir and the template, are in the editor" <|
                \_ ->
                    configPage TraceHealth.NotServed
                        |> Expect.all
                            [ Query.has [ Selector.id "config-leaf-trace.dir" ]
                            , Query.has [ Selector.id "config-leaf-trace.grafana.url_template" ]
                            ]
            ]
        , describe "the template rule of the editor"
            [ test "a good template is a draft, a relative one is an error that blocks Preview" <|
                \_ ->
                    let
                        edit path raw model =
                            Config.update configContext (Config.Edit path raw) model |> Tuple.first

                        good =
                            edit "trace.grafana.url_template" "https://g.example/x?t={trace_id}" loadedConfig

                        bad =
                            edit "trace.grafana.url_template" "/x?t={trace_id}" loadedConfig
                    in
                    Expect.equal
                        ( ( Config.draftErrors good, Config.canPreview good ), ( Config.draftErrors bad, Config.canPreview bad ) )
                        ( ( [], True ), ( [ ( "trace.grafana.url_template", "must start with http:// or https://" ) ], False ) )
            , test "the edit goes through the preview body like any leaf" <|
                \_ ->
                    let
                        ( edited, _ ) =
                            Config.update configContext (Config.Edit "trace.grafana.url_template" "https://g.example/x?t={trace_id}") loadedConfig
                    in
                    Expect.equal (Config.editCount edited) 1
            ]
        ]


isLoaded : TraceHealth.Load -> Bool
isLoaded load =
    case load of
        TraceHealth.Loaded _ ->
            True

        _ ->
            False
