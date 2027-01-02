module Mnemo.RunControlTest exposing (suite)

{-| `mnemo-step-run-actions`: the step run's output and trace link (#21), the
step rerun (#25), the run requeue (#26) and the queued filter (#27). The
console answers are the fixtures copied from `poc-graphos`.
-}

import Expect
import Html.Attributes
import Json.Decode as D
import Json.Encode as E
import Mnemo.App as App
import Mnemo.Decode as Decode exposing (Run)
import Mnemo.Fixtures as Fixtures
import Mnemo.RunControl as RunControl
import Mnemo.RunList as RunList
import Mnemo.State as State
import Mnemo.Status as Status
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector


session : Decode.Session
session =
    { space = "poc", spaces = [ "poc" ], poll = 5, csrf = "csrf-token", apiVersion = Nothing }


{-| The run of the rerun fixture, its steps `a` to `d`, with the status given.
-}
detailWith : String -> Decode.RunDetail
detailWith status =
    case D.decodeString (D.map2 Decode.RunDetail (D.field "run" Decode.runDecoder) (D.field "steps" (D.list Decode.stepDecoder))) Fixtures.controlRerunJson of
        Ok detail ->
            let
                run =
                    detail.run
            in
            { detail | run = { run | status = status, stoppedBy = Nothing, held = False } }

        Err _ ->
            { run = runWith "run|poc|w-ctl" status Nothing, steps = [] }


withStepStatus : String -> String -> Decode.RunDetail -> Decode.RunDetail
withStepStatus id status detail =
    { detail
        | steps =
            List.map
                (\step ->
                    if step.id == id then
                        { step | status = status }

                    else
                        step
                )
                detail.steps
    }


graphed : State.Model -> State.Model
graphed model =
    { model | graph = Just (Decode.Graph "run|poc|w-ctl" "w" [] []) }


rerunAnswer : RunControl.Outcome
rerunAnswer =
    RunControl.outcomeFrom 200 Fixtures.controlRerunJson
        |> Result.withDefault (RunControl.Refused { status = 0, message = "the fixture did not decode" })


runWith : String -> String -> Maybe String -> Run
runWith key status stoppedBy =
    { key = key
    , workflow = "w"
    , status = status
    , started = "2026-11-22T00:00:00Z"
    , ended = Nothing
    , stepRuns = 1
    , waiting = 0
    , tokens = Nothing
    , params = Nothing
    , stoppedBy = stoppedBy
    , held = False
    }


stepRunWith : String -> String -> Decode.StepRunDetail
stepRunWith key status =
    { key = key
    , status = status
    , attempt = 1
    , reason = Nothing
    , started = Nothing
    , ended = Nothing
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


{-| A page with the session, the run `run|poc|w-ctl` selected with the status
given, and the step run of `b` open with the status given.
-}
modelWith : String -> String -> String -> State.Model
modelWith by runStatus stepStatus =
    let
        base =
            State.initialModel

        proposal =
            base.proposal
    in
    { base
        | session = Just session
        , selectedRun = Just "run|poc|w-ctl"
        , runDetail = Just (withStepStatus "b" stepStatus (detailWith runStatus))
        , selectedStep = Just "b"
        , stepRun = Just (stepRunWith "steprun|poc|w-ctl/b/-/1" stepStatus)
        , proposal = { proposal | by = by }
    }


decodeStepRun : String -> Result D.Error Decode.StepRunDetail
decodeStepRun =
    D.decodeString Decode.stepRunDetailDecoder


withOutput : String -> String
withOutput output =
    """{"key":"steprun|poc|r1/a/-/1","status":"passed","attempt":1,"reason":null,"output":""" ++ output ++ """,
"page":"/step-runs/steprun%7Cpoc%7Cr1%2Fa%2F-%2F1",
"trace":{"mode":"content","model_calls":2,"tool_calls":1,"content":true,"unavailable":null}}"""


suite : Test
suite =
    describe "mnemo-step-run-actions"
        [ describe "the step run's output and trace link (#21)"
            [ test "the emitted step-run answer decodes its page and a null trace" <|
                \_ ->
                    case decodeStepRun Fixtures.stepRunLinksJson of
                        Ok detail ->
                            Expect.equal
                                ( detail.page, detail.trace, detail.outputText )
                                ( Just "/step-runs/steprun%7Cpoc%7Cpassed-1%2Fa%2F-%2F1", Nothing, Nothing )

                        Err err ->
                            Expect.fail (D.errorToString err)
            , test "an object output is pretty-printed, and the trace summary decodes" <|
                \_ ->
                    case decodeStepRun (withOutput """{"number":18,"url":"https://x/pull/18"}""") of
                        Ok detail ->
                            Expect.equal
                                ( detail.outputText, Maybe.map .modelCalls detail.trace, Maybe.map .content detail.trace )
                                ( Just "{\n  \"number\": 18,\n  \"url\": \"https://x/pull/18\"\n}", Just 2, Just True )

                        Err err ->
                            Expect.fail (D.errorToString err)
            , test "a string output is its own text, and the thread's reading is unchanged" <|
                \_ ->
                    case decodeStepRun (withOutput "\"proposal.md: the body\"") of
                        Ok detail ->
                            Expect.equal ( detail.outputText, detail.output )
                                ( Just "proposal.md: the body", Just "proposal.md: the body" )

                        Err err ->
                            Expect.fail (D.errorToString err)
            , test "an older answer without page and trace still decodes" <|
                \_ ->
                    case decodeStepRun Fixtures.stepRunJson of
                        Ok detail ->
                            Expect.equal ( detail.page, detail.trace ) ( Nothing, Nothing )

                        Err err ->
                            Expect.fail (D.errorToString err)
            , test "the panel links the trace in a new tab with noopener noreferrer" <|
                \_ ->
                    let
                        model =
                            modelWith "" "failed" "failed"

                        detail =
                            decodeStepRun (withOutput "{\"a\":1}")
                                |> Result.toMaybe
                    in
                    App.view { model | stepRun = detail, graph = Just (Decode.Graph "run|poc|w-ctl" "w" [] []) }
                        |> Query.fromHtml
                        |> Query.find [ Selector.attribute (Html.Attributes.target "_blank") ]
                        |> Query.has
                            [ Selector.attribute (Html.Attributes.href "/step-runs/steprun%7Cpoc%7Cr1%2Fa%2F-%2F1")
                            , Selector.attribute (Html.Attributes.rel "noopener noreferrer")
                            ]
            , test "the panel shows the output, and says so when there is none" <|
                \_ ->
                    let
                        model =
                            modelWith "" "failed" "failed"

                        graph =
                            Just (Decode.Graph "run|poc|w-ctl" "w" [] [])
                    in
                    Expect.all
                        [ \_ ->
                            App.view { model | graph = graph }
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "This step run recorded no output." ]
                        , \_ ->
                            App.view { model | graph = graph }
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "Not available: this console does not link the step run's page." ]
                        , \_ ->
                            App.view { model | graph = graph, stepRun = decodeStepRun (withOutput "{\"a\":1}") |> Result.toMaybe }
                                |> Query.fromHtml
                                |> Query.find [ Selector.class "mnemo-step-output" ]
                                |> Query.has [ Selector.text "{\n  \"a\": 1\n}" ]
                        ]
                        ()
            ]
        , describe "Rerun step (#25)"
            [ test "a failed or passed step of a free run is offered" <|
                \_ ->
                    Expect.equal
                        (List.map
                            (\stepStatus -> RunControl.stepAvailability { runStatus = "failed", held = False, stepStatus = stepStatus, by = "ana" })
                            [ "failed", "passed" ]
                        )
                        [ RunControl.Offered, RunControl.Offered ]
            , test "a step that never ran, runs or waits offers nothing" <|
                \_ ->
                    Expect.equal
                        (List.map
                            (\stepStatus -> RunControl.stepAvailability { runStatus = "waiting", held = False, stepStatus = stepStatus, by = "ana" })
                            [ "pending", "skipped", "running", "waiting" ]
                        )
                        [ RunControl.Absent, RunControl.Absent, RunControl.Absent, RunControl.Absent ]
            , test "a cancelled run, a held run and a missing name disable it with the reason" <|
                \_ ->
                    Expect.equal
                        (List.map
                            (\given ->
                                case RunControl.stepAvailability given of
                                    RunControl.Disabled _ ->
                                        True

                                    _ ->
                                        False
                            )
                            [ { runStatus = "cancelled", held = False, stepStatus = "failed", by = "ana" }
                            , { runStatus = "stopped", held = True, stepStatus = "failed", by = "ana" }
                            , { runStatus = "running", held = False, stepStatus = "passed", by = "ana" }
                            , { runStatus = "failed", held = False, stepStatus = "failed", by = "  " }
                            ]
                        )
                        [ True, True, True, True ]
            , test "the request names the step and who reruns, with the CSRF header" <|
                \_ ->
                    let
                        request =
                            RunControl.rerunRequest "run|poc|r1" (RunControl.RerunStep "b") { csrf = "t", by = " ana ", note = "" }
                    in
                    Expect.equal
                        ( request.url, request.headers, E.encode 0 request.body )
                        ( "/api/runs/run%7Cpoc%7Cr1/rerun"
                        , [ ( "X-CSRF-Token", "t" ), ( "Accept", "application/json" ) ]
                        , "{\"by\":\"ana\",\"step\":\"b\"}"
                        )
            , test "pressing it sends once and marks the control as sending" <|
                \_ ->
                    let
                        sending =
                            App.update (State.RerunStep "b") (modelWith "ana" "failed" "failed") |> Tuple.first

                        again =
                            App.update (State.RerunStep "b") sending |> Tuple.first
                    in
                    Expect.equal
                        ( RunControl.isSending sending.runControl, sending.runControl.target, again.runControl == sending.runControl )
                        ( True, Just (RunControl.RerunStep "b"), True )
            , test "without a name nothing is sent" <|
                \_ ->
                    let
                        model =
                            modelWith "" "failed" "failed"
                    in
                    Expect.equal (App.update (State.RerunStep "b") model |> Tuple.first).runControl model.runControl
            , test "a waiting step offers no Rerun step in the panel" <|
                \_ ->
                    let
                        model =
                            modelWith "ana" "waiting" "waiting"
                    in
                    App.view { model | graph = Just (Decode.Graph "run|poc|w-ctl" "w" [] []) }
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.text "Rerun step" ]
            , test "a refusal is shown, keeps the selection and re-enables the control" <|
                \_ ->
                    let
                        sending =
                            App.update (State.RerunStep "b") (modelWith "ana" "failed" "failed") |> Tuple.first

                        refused =
                            App.update
                                (State.GotRerun "run|poc|w-ctl"
                                    (RunControl.RerunStep "b")
                                    (Ok (RunControl.Refused { status = 409, message = "the run w-ctl is being run by another process" }))
                                )
                                sending
                                |> Tuple.first
                    in
                    Expect.all
                        [ \m -> Expect.equal ( m.selectedRun, m.selectedStep ) ( Just "run|poc|w-ctl", Just "b" )
                        , \m -> Expect.equal (RunControl.isSending m.runControl) False
                        , \m -> Expect.equal (Maybe.map (.run >> .status) m.runDetail) (Just "failed")
                        , \m ->
                            App.view { m | graph = Just (Decode.Graph "run|poc|w-ctl" "w" [] []) }
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "The console refused the rerun (HTTP 409): the run w-ctl is being run by another process" ]
                        ]
                        refused
            ]
        , describe "Put back in queue (#26)"
            [ test "only a failed run offers it" <|
                \_ ->
                    Expect.equal
                        (List.map
                            (\status -> RunControl.requeueAvailability { runStatus = status, held = False, by = "ana" })
                            [ "failed", "passed", "cancelled", "running", "stopped" ]
                        )
                        [ RunControl.Offered, RunControl.Absent, RunControl.Absent, RunControl.Absent, RunControl.Absent ]
            , test "the request asks for the last failed step, with the note" <|
                \_ ->
                    Expect.equal
                        (E.encode 0 (RunControl.rerunRequest "run|poc|r2" RunControl.RerunLastFailed { csrf = "t", by = "ana", note = " flaky " }).body)
                        "{\"by\":\"ana\",\"last_failed\":true,\"note\":\"flaky\"}"
            , test "the header of a failed run offers it and says it launches at once" <|
                \_ ->
                    let
                        model =
                            modelWith "ana" "failed" "failed"
                    in
                    App.view { model | graph = Just (Decode.Graph "run|poc|w-ctl" "w" [] []) }
                        |> Query.fromHtml
                        |> Query.find [ Selector.class "mnemo-run-controls" ]
                        |> Query.has [ Selector.text "Put back in queue", Selector.text RunControl.requeueSemantics ]
            , test "a passed run offers no Put back in queue" <|
                \_ ->
                    let
                        model =
                            modelWith "ana" "passed" "passed"
                    in
                    App.view { model | graph = Just (Decode.Graph "run|poc|w-ctl" "w" [] []) }
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.text "Put back in queue" ]
            , test "the emitted 200 answer decodes the stored run and its launch" <|
                \_ ->
                    case RunControl.outcomeFrom 200 Fixtures.controlRerunJson of
                        Ok (RunControl.Accepted answer) ->
                            Expect.equal
                                ( answer.run.status, answer.run.stoppedBy, Maybe.map .pid answer.launch )
                                ( "stopped", Just "rerun", Just 4242 )

                        _ ->
                            Expect.fail "the rerun answer did not decode"
            , test "a refusal carries the console's error, or the body when it is not JSON" <|
                \_ ->
                    Expect.equal
                        [ RunControl.outcomeFrom 409 "{\"error\":\"the run r2 has no failed step run to rerun\"}"
                        , RunControl.outcomeFrom 403 "forbidden: a CSRF token bound to the session is required\n"
                        ]
                        [ Ok (RunControl.Refused { status = 409, message = "the run r2 has no failed step run to rerun" })
                        , Ok (RunControl.Refused { status = 403, message = "forbidden: a CSRF token bound to the session is required" })
                        ]
            , test "a success shows the launch and keeps the run to be read again" <|
                \_ ->
                    let
                        sending =
                            App.update State.RequeueRun (modelWith "ana" "failed" "failed") |> Tuple.first

                        answered =
                            case RunControl.outcomeFrom 200 Fixtures.controlRerunJson of
                                Ok outcome ->
                                    App.update (State.GotRerun "run|poc|w-ctl" RunControl.RerunLastFailed (Ok outcome)) sending |> Tuple.first

                                Err _ ->
                                    sending
                    in
                    App.view { answered | graph = Just (Decode.Graph "run|poc|w-ctl" "w" [] []) }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "The console reopened the run: it is stopped (stopped by rerun), launched as pid 4242, log /state/mnemo/orchestrator/poc/w-ctl.log." ]
            ]
        , describe "review follow-up"
            [ test "a step a rerun reopened is pending on the board and offers no rerun, whatever its old step run says" <|
                \_ ->
                    let
                        model =
                            modelWith "ana" "stopped" "passed"
                    in
                    Expect.equal
                        (State.rerunAvailability (RunControl.RerunStep "b")
                            { model | runDetail = Maybe.map (withStepStatus "b" "pending") model.runDetail }
                        )
                        RunControl.Absent
            , test "after a 200 the console's run replaces the stored one, so a second press sends nothing" <|
                \_ ->
                    let
                        sending =
                            App.update State.RequeueRun (modelWith "ana" "failed" "failed") |> Tuple.first

                        answered =
                            App.update (State.GotRerun "run|poc|w-ctl" RunControl.RerunLastFailed (Ok rerunAnswer)) sending |> Tuple.first

                        pressedAgain =
                            App.update State.RequeueRun answered |> Tuple.first

                        stepAgain =
                            App.update (State.RerunStep "b") answered |> Tuple.first
                    in
                    Expect.equal
                        ( Maybe.map (.run >> .status) answered.runDetail
                        , ( pressedAgain.runControl == answered.runControl, stepAgain.runControl == answered.runControl )
                        , RunControl.isSending answered.runControl
                        )
                        ( Just "stopped", ( True, True ), False )
            , test "selecting another run drops the note and the answer of the last one" <|
                \_ ->
                    let
                        noted =
                            App.update (State.SetRerunNote "flaky") (modelWith "ana" "failed" "failed") |> Tuple.first

                        sending =
                            App.update State.RequeueRun noted |> Tuple.first

                        other =
                            App.update (State.SelectRun "run|poc|other") sending |> Tuple.first
                    in
                    Expect.equal other.runControl RunControl.initial
            , test "a 404 refusal says that the console writes only its own space" <|
                \_ ->
                    let
                        refused =
                            App.update
                                (State.GotRerun "run|poc|w-ctl" RunControl.RerunLastFailed (Ok (RunControl.Refused { status = 404, message = "not found: run|other|r1" })))
                                (App.update State.RequeueRun (modelWith "ana" "failed" "failed") |> Tuple.first)
                                |> Tuple.first
                    in
                    App.view (graphed refused)
                        |> Query.fromHtml
                        |> Query.has [ Selector.text ("The console refused the rerun (HTTP 404): not found: run|other|r1 " ++ RunControl.writeSpaceHint) ]
            , test "one name and note pair is shown when both reruns are offered" <|
                \_ ->
                    App.view (graphed (modelWith "ana" "failed" "failed"))
                        |> Query.fromHtml
                        |> Query.findAll [ Selector.attribute (Html.Attributes.placeholder "who reruns") ]
                        |> Query.count (Expect.equal 1)
            , test "a page that is not a path of the console's origin is not linked" <|
                \_ ->
                    let
                        model =
                            modelWith "" "failed" "failed"

                        detail =
                            Maybe.map (\d -> { d | page = Just "https://elsewhere.example/x" }) model.stepRun
                    in
                    App.view (graphed { model | stepRun = detail })
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "Not available: this console does not link the step run's page." ]
            ]
        , describe "the queued filter (#27)"
            [ test "a run stopped by queued reads queued, with the warning tone" <|
                \_ ->
                    Expect.equal
                        ( Status.ofRun "stopped" (Just "queued"), Status.ofRun "stopped" (Just "rerun"), Status.tone "queued" )
                        ( "queued", "stopped", Status.Warning )
            , test "the filter counts and shows only the queued runs; all keeps every run" <|
                \_ ->
                    let
                        runs =
                            [ runWith "run|poc|q" "stopped" (Just "queued")
                            , runWith "run|poc|s" "stopped" (Just "pause")
                            , runWith "run|poc|f" "failed" Nothing
                            , runWith "run|poc|p" "passed" Nothing
                            ]
                    in
                    Expect.equal
                        ( RunList.countStatus "queued" runs, List.map .key (RunList.filterRuns "queued" runs), List.length (RunList.filterRuns "all" runs) )
                        ( 1, [ "run|poc|q" ], 4 )
            , test "the filter row offers queued (n)" <|
                \_ ->
                    let
                        base =
                            State.initialModel
                    in
                    App.view
                        { base
                            | session = Just session
                            , runsLoaded = True
                            , runs = [ runWith "run|poc|q" "stopped" (Just "queued"), runWith "run|poc|f" "failed" Nothing ]
                        }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "queued (1)" ]
            ]
        , describe "the controls of the whole run (mnemo-node-view)"
            [ test "Stop posts the cancel with the name and the reason" <|
                \_ ->
                    let
                        request =
                            RunControl.rerunRequest "run|poc|r1" RunControl.CancelRun { csrf = "t", by = " ana ", note = " wrong branch " }
                    in
                    Expect.equal
                        ( request.url, request.headers, E.encode 0 request.body )
                        ( "/api/runs/run%7Cpoc%7Cr1/cancel"
                        , [ ( "X-CSRF-Token", "t" ), ( "Accept", "application/json" ) ]
                        , "{\"by\":\"ana\",\"note\":\"wrong branch\"}"
                        )
            , test "Run posts only the name to resume" <|
                \_ ->
                    let
                        request =
                            RunControl.rerunRequest "run|poc|r1" RunControl.ResumeRun { csrf = "t", by = "ana", note = "ignored" }
                    in
                    Expect.equal
                        ( request.url, E.encode 0 request.body )
                        ( "/api/runs/run%7Cpoc%7Cr1/resume", "{\"by\":\"ana\"}" )
            , test "the controls of the run have their own keys, apart from the reruns" <|
                \_ ->
                    Expect.equal
                        [ RunControl.targetKey RunControl.CancelRun
                        , RunControl.targetKey RunControl.ResumeRun
                        , RunControl.targetKey (RunControl.RerunStep "b")
                        , RunControl.targetKey (RunControl.NegotiateStep "b")
                        ]
                        [ "cancel", "resume", "step:b", "negotiate:b" ]
            ]
        , describe "retry with a note (mnemo-retry-note)"
            [ test "the retry request is a JSON POST to the retry route with the CSRF header and the note" <|
                \_ ->
                    let
                        request =
                            RunControl.rerunRequest "run|poc|w-ctl" (RunControl.RetryStep "b") { csrf = "csrf-token", by = " ana ", note = " use the other file " }
                    in
                    Expect.all
                        [ \_ -> Expect.equal "/api/runs/run%7Cpoc%7Cw-ctl/retry" request.url
                        , \_ -> Expect.equal [ ( "X-CSRF-Token", "csrf-token" ), ( "Accept", "application/json" ) ] request.headers
                        , \_ -> Expect.equal """{"by":"ana","step":"b","note":"use the other file"}""" (E.encode 0 request.body)
                        ]
                        ()
            , test "without a note the body has no note field: a plain retry" <|
                \_ ->
                    Expect.equal """{"by":"ana","step":"b"}"""
                        (E.encode 0 (RunControl.rerunRequest "run|poc|w-ctl" (RunControl.RetryStep "b") { csrf = "t", by = "ana", note = "  " }).body)
            , test "the 200 answer is the run with its launch, still failed" <|
                \_ ->
                    case RunControl.outcomeFrom 200 Fixtures.controlRetryJson of
                        Ok (RunControl.Accepted answer) ->
                            Expect.equal "failed" answer.run.status

                        _ ->
                            Expect.fail "unexpected outcome"
            , test "the 409 answer is a refusal with the console's reason" <|
                \_ ->
                    case RunControl.outcomeFrom 409 Fixtures.controlRetryRefusedJson of
                        Ok (RunControl.Refused refusal) ->
                            Expect.all
                                [ \_ -> Expect.equal 409 refusal.status
                                , \_ -> Expect.equal True (String.contains "only a step whose last attempt failed" refusal.message)
                                ]
                                ()

                        _ ->
                            Expect.fail "unexpected outcome"
            , test "a 503 says the retry is recorded and the launch failed" <|
                \_ ->
                    case RunControl.outcomeFrom 503 """{"error":"cannot start"}""" |> Result.map RunControl.retryLaunchFailed of
                        Ok (RunControl.Refused refusal) ->
                            Expect.all
                                [ \_ -> Expect.equal True (String.startsWith "retry recorded, the launch failed: resume the run" refusal.message)
                                , \_ -> Expect.equal True (String.contains "cannot start" refusal.message)
                                ]
                                ()

                        _ ->
                            Expect.fail "unexpected outcome"
            , test "the retry is offered on a failed step of a failed run only" <|
                \_ ->
                    Expect.equal
                        [ RunControl.Offered
                        , RunControl.Absent
                        , RunControl.Absent
                        , RunControl.Disabled "A process still holds this run: wait for it to stop, then retry."
                        , RunControl.Disabled "Type your name to retry: every write names who made it."
                        ]
                        [ RunControl.retryAvailability { runStatus = "failed", held = False, stepStatus = "failed", by = "ana" }
                        , RunControl.retryAvailability { runStatus = "failed", held = False, stepStatus = "passed", by = "ana" }
                        , RunControl.retryAvailability { runStatus = "running", held = False, stepStatus = "failed", by = "ana" }
                        , RunControl.retryAvailability { runStatus = "failed", held = True, stepStatus = "failed", by = "ana" }
                        , RunControl.retryAvailability { runStatus = "failed", held = False, stepStatus = "failed", by = " " }
                        ]
            , test "a 409 refusal carries the console's reason, a 200 resume carries the run" <|
                \_ ->
                    Expect.equal
                        [ Ok (RunControl.Refused { status = 409, message = "run is not failed" })
                        , Ok (RunControl.Refused { status = 409, message = "" })
                        ]
                        [ RunControl.outcomeFrom 409 """{"error":"run is not failed"}"""
                        , RunControl.outcomeFrom 409 ""
                        ]
            , test "the target key tells the retry apart from the rerun" <|
                \_ ->
                    Expect.equal "retry:b" (RunControl.targetKey (RunControl.RetryStep "b"))
            ]
        , describe "an abandoned run (run-abandoned, console API v5)"
            [ test "the header names the interrupted attempts, the voided ones, and offers Resume with its command" <|
                \_ ->
                    abandonedView (abandonedModel False)
                        |> Expect.all
                            [ Query.has [ Selector.text "abandoned / interrupted: no process holds this run." ]
                            , Query.has [ Selector.text "interrupted: b attempt 2 (a resume starts them again without a retry)" ]
                            , Query.has [ Selector.text "not counted, their holder went away: b attempt 1" ]
                            , Query.has [ Selector.tag "button", Selector.disabled False, Selector.containing [ Selector.text "Resume" ] ]
                            , Query.has [ Selector.text "mnemo run --resume run|poc|w-ctl" ]
                            ]
            , test "a run a process still holds shows Resume disabled, with the reason" <|
                \_ ->
                    abandonedView (abandonedModel True)
                        |> Expect.all
                            [ Query.has [ Selector.tag "button", Selector.disabled True, Selector.containing [ Selector.text "Resume" ] ]
                            , Query.has [ Selector.text "A process holds this run: wait for it to stop, then resume." ]
                            ]
            , test "a run that is not abandoned shows no such block" <|
                \_ ->
                    App.view (graphed (modelWith "ana" "failed" "failed"))
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.id "run-abandoned" ]
            , test "Resume sends the resume of the run" <|
                \_ ->
                    App.update State.ResumeAbandoned (abandonedModel False)
                        |> Tuple.first
                        |> .runControl
                        |> RunControl.isSending
                        |> Expect.equal True
            ]
        ]


{-| The run `run|poc|w-ctl` abandoned: step `b` has a voided first attempt and
a second one its holder left running.
-}
abandonedModel : Bool -> State.Model
abandonedModel held =
    let
        model =
            modelWith "ana" "abandoned" "running"

        attempt n status reason =
            { key = "steprun|poc|w-ctl/b/-/" ++ String.fromInt n
            , item = Nothing
            , attempt = n
            , status = status
            , reason = reason
            , started = "2026-11-22T00:02:00Z"
            , ended = Nothing
            }

        abandon detail =
            let
                run =
                    detail.run
            in
            { detail
                | run = { run | held = held }
                , steps =
                    List.map
                        (\s ->
                            if s.id == "b" then
                                { s | stepRuns = [ attempt 1 "failed" (Just "interrupted"), attempt 2 "running" Nothing ] }

                            else
                                { s | stepRuns = List.filter (\r -> r.status /= "running") s.stepRuns }
                        )
                        detail.steps
            }
    in
    graphed { model | runDetail = Maybe.map abandon model.runDetail }


abandonedView : State.Model -> Query.Single State.Msg
abandonedView model =
    App.view model
        |> Query.fromHtml
        |> Query.find [ Selector.id "run-abandoned" ]
