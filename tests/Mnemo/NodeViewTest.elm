module Mnemo.NodeViewTest exposing (suite)

{-| `mnemo-node-view`: the node view and its rail. The attempts a node lists,
the actions the rail shows for its state, the control each action sends, and the
decision the rail records.
-}

import Expect
import Html.Attributes as A
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.Decode as Decode
import Mnemo.Fixtures as Fixtures
import Mnemo.NodeActions as NodeActions
import Mnemo.RunControl as RunControl
import Mnemo.State as State
import Mnemo.Thread as Thread
import Set
import Studio.DesignSystem.Tokens as Tokens
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector


runKey : String
runKey =
    "run|poc|graph-1"


graph : Decode.Graph
graph =
    D.decodeString Decode.graphDecoder Fixtures.runGraphJson
        |> Result.withDefault (Decode.Graph runKey "w-graph" [] [])


stepRunKey : String -> String
stepRunKey id =
    "steprun|poc|graph-1/" ++ id ++ "/-/1"


runWith : String -> Bool -> Decode.Run
runWith status held =
    { key = runKey
    , workflow = "w-graph"
    , status = status
    , started = "2026-11-22T00:00:00Z"
    , ended = Nothing
    , stepRuns = 1
    , waiting = 0
    , tokens = Nothing
    , params = Nothing
    , stoppedBy = Nothing
    , held = held
    }


stepRunWith : String -> String -> Decode.StepRun
stepRunWith id status =
    { key = stepRunKey id
    , item = Nothing
    , attempt = 1
    , status = status
    , reason = Nothing
    , started = "2026-11-22T00:00:00Z"
    , ended = Nothing
    }


secondAttempt : String -> String -> Decode.StepRun
secondAttempt id status =
    let
        base =
            stepRunWith id status
    in
    { base | attempt = 2 }


stepWith : String -> String -> List Decode.StepRun -> Decode.Step
stepWith id status stepRuns =
    { id = id
    , status = status
    , reason = Nothing
    , stepRuns = stepRuns
    , gate = Nothing
    }


{-| The graph's six steps, the target one with the given status and attempts,
the others pending.
-}
stepsWith : String -> String -> List Decode.StepRun -> List Decode.Step
stepsWith target status stepRuns =
    let
        ids =
            [ "plan", "left", "right", "join", "fan", "after" ]
    in
    List.map
        (\id ->
            if id == target then
                stepWith id status stepRuns

            else
                stepWith id "pending" []
        )
        (if List.member target ids then
            ids

         else
            ids ++ [ target ]
        )


inbox : List Decode.Decision
inbox =
    D.decodeString Decode.inboxDecoder Fixtures.inboxJson
        |> Result.withDefault []


decisionFor : String -> List Decode.Decision
decisionFor step =
    List.map
        (\item -> { item | step = step, stepRun = stepRunKey step, run = runKey })
        (List.take 1 (List.filter (\item -> item.kind == Decode.Approval) inbox))


model : Decode.Run -> List Decode.Step -> List Decode.Decision -> State.Model
model run steps decisions =
    let
        base =
            State.initialModel

        proposal =
            base.proposal

        thread =
            base.thread
    in
    { base
        | session = Just (Decode.Session "poc" [ "poc" ] 2 "csrf" Nothing)
        , selectedRun = Just runKey
        , runDetail = Just { run = run, steps = steps }
        , graph = Just graph
        , selectedStep = Just (Maybe.map .id (List.head (List.filter (\s -> s.id /= "plan") steps)) |> Maybe.withDefault "join")
        , proposal = { proposal | by = "ana" }
        , thread = { thread | inbox = decisions }
    }


modelOn : String -> Decode.Run -> String -> List Decode.StepRun -> List Decode.Decision -> State.Model
modelOn target run stepStatus stepRuns decisions =
    let
        base =
            model run (stepsWith target stepStatus stepRuns) decisions
    in
    { base | selectedStep = Just target }


runOf : String -> Bool -> Decode.Run
runOf status held =
    runWith status held


detailWith : List Decode.Grant -> Decode.StepRunDetail
detailWith grants =
    { key = stepRunKey "join"
    , status = "passed"
    , attempt = 2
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
    , grants = grants
    , evidenceChecks = []
    , changes = Nothing
    }


suite : Test
suite =
    describe "mnemo-node-view: the node view"
        [ describe "a step with no step run"
            [ test "says it has not run, requests no step run, and shows its rail" <|
                \_ ->
                    let
                        state =
                            modelOn "join" (runOf "stopped" False) "pending" [] []
                    in
                    App.view state
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.text "This step has not run." ]
                            , Query.has [ Selector.tag "button", Selector.text "Run" ]
                            , Query.has [ Selector.tag "button", Selector.text "Debug" ]
                            , Query.hasNot [ Selector.text "Loading the step run…" ]
                            ]
            ]
        , describe "the rail"
            [ test "a running node shows Stop and Debug only" <|
                \_ ->
                    let
                        state =
                            modelOn "join" (runOf "running" False) "running" [ stepRunWith "join" "running" ] []
                    in
                    rail state
                        |> Expect.all
                            [ Query.has [ Selector.text "Stop" ]
                            , Query.has [ Selector.text "Debug" ]
                            , Query.hasNot [ Selector.text "Rerun" ]
                            , Query.hasNot [ Selector.text "Accept" ]
                            ]
            , test "a passed node shows Rerun, Negotiate and Debug" <|
                \_ ->
                    let
                        state =
                            modelOn "join" (runOf "passed" False) "passed" [ stepRunWith "join" "passed" ] []
                    in
                    rail state
                        |> Expect.all
                            [ Query.has [ Selector.text "Rerun" ]
                            , Query.has [ Selector.text "Negotiate" ]
                            , Query.has [ Selector.text "Debug" ]
                            , Query.hasNot [ Selector.text "Stop" ]
                            ]
            , test "a cancelled run shows Debug only" <|
                \_ ->
                    let
                        state =
                            modelOn "join" (runOf "cancelled" False) "running" [ stepRunWith "join" "running" ] []
                    in
                    rail state
                        |> Expect.all
                            [ Query.has [ Selector.text "Debug" ]
                            , Query.hasNot [ Selector.text "Stop" ]
                            , Query.hasNot [ Selector.text "Rerun" ]
                            ]
            , test "a waiting approval shows Stop, Accept and Debug" <|
                \_ ->
                    let
                        state =
                            modelOn "gate" (runOf "waiting" False) "waiting" [ stepRunWith "gate" "waiting" ] (decisionFor "gate")
                    in
                    rail state
                        |> Expect.all
                            [ Query.has [ Selector.text "Stop" ]
                            , Query.has [ Selector.text "Accept" ]
                            , Query.has [ Selector.text "Debug" ]
                            , Query.hasNot [ Selector.text "Negotiate" ]
                            ]
            , test "each action carries its help text" <|
                \_ ->
                    let
                        state =
                            modelOn "join" (runOf "passed" False) "passed" [ stepRunWith "join" "passed" ] []
                    in
                    rail state
                        |> Query.has [ Selector.text "Reopens the step and the steps that depend on it, then launches the run." ]
            ]
        , describe "the attempts"
            [ test "the shown chip's status takes the chip's own text colour, readable on the accent" <|
                \_ ->
                    let
                        light =
                            Tokens.stylesheet Tokens.Light

                        dark =
                            Tokens.stylesheet Tokens.Dark
                    in
                    Expect.all
                        [ \_ -> Expect.equal True (String.contains ".mnemo-attempt-shown .muted{color:inherit}" light)
                        , \_ -> Expect.equal True (String.contains ".mnemo-attempt-shown .muted{color:inherit}" dark)
                        , \_ -> Expect.equal True (String.contains ".mnemo-attempt-shown{border-color:#2563eb;background:#2563eb;color:#ffffff}" light)
                        , \_ -> Expect.equal True (String.contains ".mnemo-attempt-shown{border-color:#5b8def;background:#5b8def;color:#0d1117}" dark)
                        ]
                        ()
            , test "lists the attempts and marks the shown one" <|
                \_ ->
                    let
                        state =
                            modelOn "join"
                                (runOf "running" False)
                                "running"
                                [ stepRunWith "join" "passed", secondAttempt "join" "running" ]
                                []
                    in
                    App.view state
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.text "attempt 1" ]
                            , Query.has [ Selector.text "attempt 2" ]
                            , Query.has [ Selector.text "shown" ]
                            ]
            , test "selecting an earlier attempt picks it" <|
                \_ ->
                    let
                        state =
                            modelOn "join"
                                (runOf "running" False)
                                "running"
                                [ stepRunWith "join" "passed", secondAttempt "join" "running" ]
                                []

                        ( picked, _ ) =
                            State.update (State.PickStepRun (stepRunKey "join")) state
                    in
                    Expect.equal picked.pickedStepRun (Just (stepRunKey "join"))
            , test "a second attempt appears as the shown one until another is picked" <|
                \_ ->
                    let
                        firstKey =
                            stepRunKey "join"

                        secondKey =
                            "steprun|poc|graph-1/join/-/2"

                        second =
                            let
                                attemptTwo =
                                    secondAttempt "join" "running"
                            in
                            { attemptTwo | key = secondKey }

                        before =
                            modelOn "join" (runOf "running" False) "running" [ stepRunWith "join" "passed" ] []

                        polled =
                            { before
                                | runDetail =
                                    Just
                                        { run = runOf "running" False
                                        , steps =
                                            stepsWith "join"
                                                "running"
                                                [ stepRunWith "join" "passed", second ]
                                        }
                            }

                        ( picked, _ ) =
                            State.update (State.PickStepRun firstKey) polled
                    in
                    Expect.all
                        [ \_ -> Expect.equal (State.shownStepRunKey before) (Just firstKey)
                        , \_ -> Expect.equal (State.shownStepRunKey polled) (Just secondKey)
                        , \_ -> Expect.equal (State.shownStepRunKey picked) (Just firstKey)
                        ]
                        ()
            ]
        , describe "a failed read of the step run"
            [ test "keeps the node's status and its rail, and shows the notice with its retry" <|
                \_ ->
                    let
                        passed =
                            modelOn "join" (runOf "passed" False) "passed" [ stepRunWith "join" "passed" ] []

                        ( failed, _ ) =
                            State.update (State.GotStepRun (Err (Api.BadStatus 500))) passed
                    in
                    App.view failed
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.text "join" ]
                            , Query.has [ Selector.text "passed" ]
                            , Query.has [ Selector.text "/api/step-runs/<step-run> answered HTTP 500" ]
                            , Query.has [ Selector.attribute (A.attribute "aria-label" "Retry") ]
                            , Query.has [ Selector.tag "button", Selector.text "Rerun" ]
                            , Query.has [ Selector.tag "button", Selector.text "Debug" ]
                            ]
            ]
        , describe "the controls"
            [ test "Stop opens its confirmation before a name is typed" <|
                \_ ->
                    let
                        base =
                            modelOn "join" (runOf "running" False) "running" [ stepRunWith "join" "running" ] []

                        proposal =
                            base.proposal

                        unnamed =
                            { base | proposal = { proposal | by = "" } }

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Stop) unnamed
                    in
                    App.view opened
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.text "Cancel the whole run" ]
                            , Query.has [ Selector.tag "button", Selector.disabled True, Selector.text "Cancel the run" ]
                            ]
            , test "Rerun opens its confirmation before a name is typed" <|
                \_ ->
                    let
                        base =
                            modelOn "join" (runOf "passed" False) "passed" [ stepRunWith "join" "passed" ] []

                        proposal =
                            base.proposal

                        unnamed =
                            { base | proposal = { proposal | by = "" } }

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Rerun) unnamed
                    in
                    App.view opened
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.text "Rerun the step" ]
                            , Query.has [ Selector.text "Type your name to rerun: every write names who made it." ]
                            , Query.has [ Selector.tag "button", Selector.disabled True, Selector.text "Rerun the step" ]
                            ]
            , test "a recorded approval is not sent again from the rail" <|
                \_ ->
                    let
                        approved =
                            modelOn "join" (runOf "waiting" False) "waiting" [ stepRunWith "join" "waiting" ] (decisionFor "join")

                        written =
                            { approved
                                | stepRun = Just (detailWith [])
                                , thread =
                                    Thread.setWrite (stepRunKey "join")
                                        (Thread.WriteDone
                                            { status = 200
                                            , message = ""
                                            , author = Just "ana"
                                            , time = Just "2026-11-22T00:00:00Z"
                                            }
                                        )
                                        approved.thread
                            }
                    in
                    App.view written
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.tag "button", Selector.disabled True, Selector.text "Accept" ]
                            , Query.has [ Selector.text "The console recorded the approval of ana at 2026-11-22T00:00:00Z." ]
                            ]
            , test "Stop opens a confirmation that names the run and asks a reason" <|
                \_ ->
                    let
                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Stop)
                                (modelOn "join" (runOf "running" False) "running" [ stepRunWith "join" "running" ] [])
                    in
                    App.view opened
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.text "Cancel the whole run" ]
                            , Query.has [ Selector.text "This cancels run|poc|graph-1, not the step alone." ]
                            , Query.has [ Selector.text "Reason *" ]
                            ]
            , test "a confirmed Stop sends the cancel with the name and the reason" <|
                \_ ->
                    let
                        running =
                            modelOn "join" (runOf "running" False) "running" [ stepRunWith "join" "running" ] []

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Stop) running

                        ( typed, _ ) =
                            State.update (State.SetStopReason "wrong branch") opened

                        ( sent, _ ) =
                            State.update State.ConfirmStop typed
                    in
                    Expect.all
                        [ \_ -> Expect.equal (RunControl.isSending sent.runControl) True
                        , \_ ->
                            Expect.equal
                                (RunControl.phaseFor runKey RunControl.CancelRun sent.runControl)
                                RunControl.Sending
                        ]
                        ()
            , test "a Stop without a reason sends nothing" <|
                \_ ->
                    let
                        running =
                            modelOn "join" (runOf "running" False) "running" [ stepRunWith "join" "running" ] []

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Stop) running

                        ( sent, cmd ) =
                            State.update State.ConfirmStop opened
                    in
                    Expect.all
                        [ \_ -> Expect.equal sent.runControl RunControl.initial
                        , \_ -> Expect.equal cmd Cmd.none
                        ]
                        ()
            , test "Run resumes the run and sends the resume" <|
                \_ ->
                    let
                        ( sent, _ ) =
                            State.update (State.RailAction NodeActions.Run)
                                (modelOn "join" (runOf "stopped" False) "pending" [] [])
                    in
                    Expect.equal
                        (RunControl.phaseFor runKey RunControl.ResumeRun sent.runControl)
                        RunControl.Sending
            , test "Rerun lists the steps it reopens before the confirmation" <|
                \_ ->
                    let
                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Rerun)
                                (modelOn "join" (runOf "passed" False) "passed" [ stepRunWith "join" "passed" ] [])
                    in
                    App.view opened
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "Reopens: join, fan, after." ]
            , test "a control already pending disables every action but Debug" <|
                \_ ->
                    let
                        running =
                            modelOn "join" (runOf "running" False) "running" [ stepRunWith "join" "running" ] []

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Stop) running

                        ( typed, _ ) =
                            State.update (State.SetStopReason "wrong branch") opened

                        ( sent, _ ) =
                            State.update State.ConfirmStop typed
                    in
                    rail sent
                        |> Expect.all
                            [ Query.has [ Selector.tag "button", Selector.disabled True, Selector.text "Stop" ]
                            , Query.has [ Selector.tag "button", Selector.disabled False, Selector.text "Debug" ]
                            ]
            , test "Negotiate is disabled until the note says something" <|
                \_ ->
                    let
                        passed =
                            modelOn "join" (runOf "passed" False) "passed" [ stepRunWith "join" "passed" ] []

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Negotiate) passed

                        ( blank, _ ) =
                            State.update (State.SetRerunNote "   ") opened

                        ( written, _ ) =
                            State.update (State.SetRerunNote "split the page in two") blank
                    in
                    Expect.all
                        [ \_ ->
                            App.view blank
                                |> Query.fromHtml
                                |> Query.has [ Selector.tag "button", Selector.disabled True, Selector.text "Send the step back" ]
                        , \_ ->
                            App.view written
                                |> Query.fromHtml
                                |> Query.has [ Selector.tag "button", Selector.text "Send the step back" ]
                        ]
                        ()
            , test "Negotiate sends the step and the note" <|
                \_ ->
                    let
                        passed =
                            modelOn "join" (runOf "passed" False) "passed" [ stepRunWith "join" "passed" ] []

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Negotiate) passed

                        ( typed, _ ) =
                            State.update (State.SetRerunNote "split the page") opened

                        ( sent, _ ) =
                            State.update (State.NegotiateStep "join") typed
                    in
                    Expect.all
                        [ \_ -> Expect.equal (RunControl.isSending sent.runControl) True
                        , \_ ->
                            Expect.equal
                                (RunControl.phaseFor runKey (RunControl.NegotiateStep "join") sent.runControl)
                                RunControl.Sending
                        ]
                        ()
            ]
        , describe "Retry with a note (mnemo-retry-note)"
            [ test "a failed node of a failed run offers Retry with a note, a passed node does not" <|
                \_ ->
                    let
                        failed =
                            modelOn "join" (runOf "failed" False) "failed" [ stepRunWith "join" "failed" ] []

                        passed =
                            modelOn "join" (runOf "passed" False) "passed" [ stepRunWith "join" "passed" ] []
                    in
                    Expect.all
                        [ \_ ->
                            App.view failed
                                |> Query.fromHtml
                                |> Query.has [ Selector.tag "button", Selector.text "Retry with a note" ]
                        , \_ ->
                            App.view passed
                                |> Query.fromHtml
                                |> Query.hasNot [ Selector.tag "button", Selector.text "Retry with a note" ]
                        ]
                        ()
            , test "the panel shows the failure reason, the log tail, a name field and a note field" <|
                \_ ->
                    let
                        base =
                            modelOn "join" (runOf "failed" False) "failed" [ stepRunWith "join" "failed" ] []

                        failedDetail =
                            detailWith []

                        shown =
                            { base
                                | stepRun =
                                    Just
                                        { failedDetail
                                            | status = "failed"
                                            , reason = Just "exit 2"
                                            , log = Just { stdout = "", stderr = "line one\nboom: missing file\n", stdoutTruncated = False, stderrTruncated = False }
                                        }
                            }

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Retry) shown
                    in
                    App.view opened
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.text "Failure reason: exit 2" ]
                            , Query.has [ Selector.text "boom: missing file" ]
                            , Query.has [ Selector.tag "textarea" ]
                            , Query.has [ Selector.tag "button", Selector.text "Retry and resume" ]
                            , Query.has [ Selector.tag "button", Selector.disabled False, Selector.text "Retry and resume" ]
                            ]
            , test "the panel spans the node view, outside the narrow rail" <|
                \_ ->
                    let
                        base =
                            modelOn "join" (runOf "failed" False) "failed" [ stepRunWith "join" "failed" ] []

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Retry) base
                    in
                    App.view opened
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.find [ Selector.class "mnemo-node-wide" ]
                                >> Query.has [ Selector.tag "button", Selector.text "Retry and resume" ]
                            , Query.find [ Selector.class "mnemo-rail" ]
                                >> Query.hasNot [ Selector.text "Retry the failed step with a note" ]
                            ]
            , test "without a name the retry is disabled and says why" <|
                \_ ->
                    let
                        base =
                            modelOn "join" (runOf "failed" False) "failed" [ stepRunWith "join" "failed" ] []

                        proposal =
                            base.proposal

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Retry) { base | proposal = { proposal | by = "" } }
                    in
                    App.view opened
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.text "Type your name to retry: every write names who made it." ]
                            , Query.has [ Selector.tag "button", Selector.disabled True, Selector.text "Retry and resume" ]
                            ]
            , test "a run another process holds disables the retry" <|
                \_ ->
                    let
                        held =
                            modelOn "join" (runOf "failed" True) "failed" [ stepRunWith "join" "failed" ] []

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Retry) held
                    in
                    App.view opened
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "A process still holds this run: wait for it to stop, then retry." ]
            , test "pressing Retry sends one pending control" <|
                \_ ->
                    let
                        base =
                            modelOn "join" (runOf "failed" False) "failed" [ stepRunWith "join" "failed" ] []

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Retry) base

                        ( typed, _ ) =
                            State.update (State.SetRerunNote "use the other file") opened

                        ( sent, _ ) =
                            State.update (State.RetryStep "join") typed
                    in
                    Expect.all
                        [ \_ -> Expect.equal (RunControl.isSending sent.runControl) True
                        , \_ ->
                            Expect.equal
                                (RunControl.phaseFor runKey (RunControl.RetryStep "join") sent.runControl)
                                RunControl.Sending
                        ]
                        ()
            , test "a 409 refusal is shown inline and the run is not changed" <|
                \_ ->
                    let
                        base =
                            modelOn "join" (runOf "failed" False) "failed" [ stepRunWith "join" "failed" ] []

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Retry) base

                        ( sent, _ ) =
                            State.update (State.RetryStep "join") opened

                        refusal =
                            RunControl.Refused { status = 409, message = "step join did not fail" }

                        ( refused, _ ) =
                            State.update (State.GotRerun runKey (RunControl.RetryStep "join") (Ok refusal)) sent
                    in
                    Expect.all
                        [ \_ -> Expect.equal refused.runDetail sent.runDetail
                        , \_ ->
                            App.view refused
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "The console refused the retry (HTTP 409): step join did not fail" ]
                        ]
                        ()
            , test "the resume answer closes the panel and clears the note" <|
                \_ ->
                    let
                        base =
                            modelOn "join" (runOf "failed" False) "failed" [ stepRunWith "join" "failed" ] []

                        ( opened, _ ) =
                            State.update (State.RailAction NodeActions.Retry) base

                        ( typed, _ ) =
                            State.update (State.SetRerunNote "use the other file") opened

                        ( sent, _ ) =
                            State.update (State.RetryStep "join") typed

                        answer =
                            RunControl.outcomeFrom 200 Fixtures.controlRerunJson
                                |> Result.withDefault (RunControl.Refused { status = 0, message = "the fixture did not decode" })

                        ( done, _ ) =
                            State.update (State.GotRerun runKey (RunControl.RetryStep "join") (Ok answer)) sent
                    in
                    Expect.all
                        [ \_ -> Expect.equal done.railOpen Nothing
                        , \_ -> Expect.equal done.runControl.note ""
                        , \_ -> Expect.equal (RunControl.isSending done.runControl) False
                        ]
                        ()
            , test "a grant note stays visible in the step run" <|
                \_ ->
                    let
                        state =
                            modelOn "join" (runOf "running" False) "running" [ stepRunWith "join" "running" ] []

                        shown =
                            { state
                                | stepRun =
                                    Just (detailWith [ { by = "ana", at = "2026-11-22T00:02:00Z", note = Just "use the other file" } ])
                            }
                    in
                    App.view shown
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "ana at 2026-11-22T00:02:00Z · use the other file" ]
            ]
        , describe "the grants of a step run"
            [ test "a grant shows who asked, when and the note" <|
                \_ ->
                    let
                        state =
                            modelOn "join" (runOf "passed" False) "passed" [ stepRunWith "join" "passed" ] []

                        shown =
                            { state
                                | stepRun =
                                    Just
                                        (detailWith
                                            [ { by = "ana", at = "2026-11-22T00:02:00Z", note = Just "split the page in two" } ]
                                        )
                            }
                    in
                    App.view shown
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.text "Grants" ]
                            , Query.has [ Selector.text "asked by" ]
                            , Query.has [ Selector.text "ana at 2026-11-22T00:02:00Z · split the page in two" ]
                            ]
            , test "a step run without a grant shows no Grants section" <|
                \_ ->
                    let
                        state =
                            modelOn "join" (runOf "passed" False) "passed" [ stepRunWith "join" "passed" ] []

                        shown =
                            { state | stepRun = Just (detailWith []) }
                    in
                    App.view shown
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.text "Grants" ]
            ]
        , describe "failed checks and an interrupted attempt's changes (console API v3)"
            [ test "the failed checks are listed with their class and hint" <|
                \_ ->
                    let
                        state =
                            modelOn "join" (runOf "failed" False) "failed" [ stepRunWith "join" "failed" ] []

                        base =
                            detailWith []

                        shown =
                            { state
                                | stepRun =
                                    Just
                                        { base
                                            | status = "failed"
                                            , evidenceChecks =
                                                [ { check = "git_ref_exists", class = Just "transient", hint = Just "fetch the ref" }
                                                , { check = "other", class = Nothing, hint = Nothing }
                                                ]
                                        }
                            }
                    in
                    App.view shown
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.text "Failed checks" ]
                            , Query.has [ Selector.text "git_ref_exists (transient)" ]
                            , Query.has [ Selector.text "fetch the ref" ]
                            , Query.has [ Selector.text "other" ]
                            ]
            , test "a step run with no failed check and no changes shows neither section" <|
                \_ ->
                    let
                        state =
                            modelOn "join" (runOf "passed" False) "passed" [ stepRunWith "join" "passed" ] []
                    in
                    App.view { state | stepRun = Just (detailWith []) }
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.hasNot [ Selector.text "Failed checks" ]
                            , Query.hasNot [ Selector.text "Interrupted attempt" ]
                            ]
            , test "the paths an interrupted attempt changed are listed with their total" <|
                \_ ->
                    let
                        state =
                            modelOn "join" (runOf "failed" False) "failed" [ stepRunWith "join" "failed" ] []

                        base =
                            detailWith []
                    in
                    App.view { state | stepRun = Just { base | changes = Just (Decode.ChangesKnown { paths = [ "src/A.elm", "README.md" ], total = 5 }) } }
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.text "Interrupted attempt" ]
                            , Query.has [ Selector.text "5 changed paths" ]
                            , Query.has [ Selector.text "src/A.elm" ]
                            , Query.has [ Selector.text "README.md" ]
                            ]
            , test "an interrupted attempt whose changes are unknown says why" <|
                \_ ->
                    let
                        state =
                            modelOn "join" (runOf "failed" False) "failed" [ stepRunWith "join" "failed" ] []

                        base =
                            detailWith []
                    in
                    App.view { state | stepRun = Just { base | changes = Just (Decode.ChangesUnknown "not a git tree") } }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "unknown: not a git tree" ]
            ]
        , describe "Accept decides from the rail"
            [ test "Accept posts the approval and shows it in the thread" <|
                \_ ->
                    let
                        waiting =
                            modelOn "gate" (runOf "waiting" False) "waiting" [ stepRunWith "gate" "waiting" ] (decisionFor "gate")

                        ( sent, _ ) =
                            State.update (State.RailAction NodeActions.Accept) waiting
                    in
                    Expect.equal
                        (Thread.writeFor (stepRunKey "gate") sent.thread)
                        Thread.WriteSending
            , test "a recorded approval adds the step to the session's decided steps" <|
                \_ ->
                    let
                        waiting =
                            modelOn "gate" (runOf "waiting" False) "waiting" [ stepRunWith "gate" "waiting" ] (decisionFor "gate")

                        ( updated, _ ) =
                            State.update
                                (State.GotApprove (stepRunKey "gate")
                                    (Ok { status = 200, message = "", author = Just "ana", time = Nothing })
                                )
                                waiting
                    in
                    Expect.equal (Set.member "gate" updated.decidedSteps) True
            , test "after a recorded decision the rail offers Run" <|
                \_ ->
                    let
                        waiting =
                            modelOn "gate" (runOf "waiting" False) "waiting" [ stepRunWith "gate" "waiting" ] (decisionFor "gate")

                        ( updated, _ ) =
                            State.update
                                (State.GotApprove (stepRunKey "gate")
                                    (Ok { status = 200, message = "", author = Just "ana", time = Nothing })
                                )
                                waiting
                    in
                    App.view updated
                        |> Query.fromHtml
                        |> Query.has [ Selector.tag "button", Selector.text "Run" ]
            ]
        ]


rail : State.Model -> Query.Single State.Msg
rail state =
    App.view state
        |> Query.fromHtml
        |> Query.find [ Selector.class "mnemo-rail" ]
