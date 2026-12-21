module Mnemo.AppTest exposing (suite)

{-| The page's state: the session fills the spaces, a selection replaces the
space and clears the run, a refusal keeps the list, and a failed read keeps the
last data. The views keep the empty, stale and session-expired states distinct
and the controls reachable.
-}

import Dict
import Expect
import Html.Attributes as A
import Json.Decode as D
import Json.Encode as E
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.State as State
import Mnemo.Decode as Decode exposing (Run, Session)
import Mnemo.Deliveries as Deliveries
import Mnemo.DeliveryScenarios as Scenarios
import Mnemo.Fixtures as Fixtures
import Mnemo.RunList as RunList
import Mnemo.Heartbeats as Heartbeats
import Mnemo.NewProposal as NewProposal
import Mnemo.Proposal as RunProposal
import Mnemo.Thread as Thread
import Studio.DesignSystem.Tokens as Tokens
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time


detailOf : Maybe State.Notice -> String
detailOf notice =
    Maybe.map .detail notice |> Maybe.withDefault ""


titleOf : Maybe State.Notice -> String
titleOf notice =
    Maybe.map .title notice |> Maybe.withDefault ""


session : Session
session =
    case D.decodeString Decode.sessionDecoder Fixtures.sessionJson of
        Ok value ->
            value

        Err _ ->
            Session "console" [ "console" ] 2 "csrf"


otherSession : Session
otherSession =
    { session | space = "graphos-studio" }


runs : List Run
runs =
    case D.decodeString Decode.runsDecoder Fixtures.runsJson of
        Err _ ->
            []

        Ok values ->
            (Decode.decodeRuns values).runs


graphFixture : Decode.Graph
graphFixture =
    D.decodeString Decode.graphDecoder Fixtures.graphJson
        |> Result.withDefault (Decode.Graph "" "" [] [])


runsNoTokens : List Run
runsNoTokens =
    case D.decodeString Decode.runsDecoder Fixtures.runsNoTokensJson of
        Err _ ->
            []

        Ok values ->
            (Decode.decodeRuns values).runs


makeRun : String -> String -> Maybe Decode.Tokens -> Run
makeRun key status maybeTokens =
    { key = key
    , workflow = "workflow"
    , status = status
    , started = "2026-11-26T09:00:00Z"
    , ended = Nothing
    , stepRuns = 0
    , waiting = 0
    , tokens = maybeTokens
    , params = Nothing
    , stoppedBy = Nothing
    , held = False
    }


initialModel : App.Model
initialModel =
    App.initialModel


modelWithSession : App.Model
modelWithSession =
    { initialModel
        | session = Just session
        , runs = runs
        , runsLoaded = True
    }


workflowEntries : List Decode.WorkflowEntry
workflowEntries =
    D.decodeString Decode.workflowsDecoder Fixtures.workflowsJson
        |> Result.withDefault []


proposalModel : App.Model
proposalModel =
    let
        proposal =
            NewProposal.initial

        chosen =
            { proposal
                | workflows = workflowEntries
                , loaded = True
                , chosen = Just "w-startable"
                , prompt = "plan a change"
                , params = NewProposal.fieldsFor { params = [ "change", "topic" ], prompt = "plan a change" }
                , by = "ana"
            }
    in
    { modelWithSession | proposal = chosen }


startAnswer : Decode.StartAnswer
startAnswer =
    D.decodeString Decode.startAnswerDecoder Fixtures.startJson
        |> Result.withDefault
            { run =
                { key = "run|poc|r1"
                , workflow = "mnemo-plan"
                , status = "stopped"
                , started = ""
                , ended = Nothing
                , stepRuns = 0
                , waiting = 0
                , tokens = Nothing
                , params = Nothing
                , stoppedBy = Nothing
                , held = False
                }
            , steps = []
            , launch = { pid = 0, log = Nothing }
            }


threadStep : String -> String -> Decode.Step
threadStep id status =
    { id = id
    , status = status
    , reason = Nothing
    , stepRuns = []
    , gate = Nothing
    }


threadInbox : List Decode.Decision
threadInbox =
    D.decodeString Decode.inboxDecoder Fixtures.inboxJson
        |> Result.withDefault []


proposalStepRun : Decode.StepRunDetail
proposalStepRun =
    D.decodeString Decode.stepRunDetailDecoder Fixtures.stepRunProposalJson
        |> Result.withDefault
            { key = "run|poc|r1/proposal/-/1"
            , status = "passed"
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
            }


threadDetail : Decode.RunDetail
threadDetail =
    let
        base =
            D.decodeString Decode.runDetailDecoder Fixtures.runJson
                |> Result.withDefault
                    { run = Maybe.withDefault (Run "" "" "" "" Nothing 0 0 Nothing Nothing Nothing False) (List.head runs)
                    , steps = []
                    }

        oldRun =
            base.run

        waitingRun =
            { oldRun | key = "run|poc|waiting-1" }
    in
    { base
        | run = waitingRun
        , steps = [ threadStep "ask" "waiting", threadStep "gate" "waiting" ]
    }


threadModel : App.Model
threadModel =
    let
        state =
            Thread.initial
    in
    { modelWithSession
        | selectedRun = Just "run|poc|waiting-1"
        , runDetail = Just threadDetail
        , proposal = proposalModel.proposal
        , thread =
            { state
                | inbox = threadInbox
                , stepRuns = Dict.fromList [ ( proposalStepRun.key, proposalStepRun ) ]
            }
    }


questionStepRun : String
questionStepRun =
    "steprun|poc|waiting-1/ask/-/1"


approvalStepRun : String
approvalStepRun =
    "steprun|poc|waiting-1/gate/-/1"


approvalModel : App.Model
approvalModel =
    { threadModel
        | runDetail = Just { threadDetail | steps = [ threadStep "gate" "waiting" ] }
    }


proposalFixture : Decode.Proposal
proposalFixture =
    D.decodeString Decode.proposalDecoder Fixtures.proposalJson
        |> Result.withDefault
            { summary = ""
            , why = ""
            , whatChanges = []
            , newCapabilities = []
            , modifiedCapabilities = []
            , tasksDone = 0
            , tasksOpen = 0
            , sourcePath = ""
            }


fullProposal : Decode.Proposal
fullProposal =
    { proposalFixture
        | summary = "Adds a proposal section to the run view."
        , why = "A validator cannot see the proposal without opening files."
        , whatChanges = [ "The first change.", "The second change.", "The third change." ]
        , newCapabilities = [ "cap-one", "cap-two" ]
        , modifiedCapabilities = [ "cap-modified" ]
        , tasksDone = 2
        , tasksOpen = 1
        , sourcePath = "openspec/changes/fixture-change/proposal.md"
    }


proposalSectionModel : App.Model
proposalSectionModel =
    { modelWithSession
        | selectedRun = Just "run|console|r1"
        , runProposal = RunProposal.Loaded { proposal = fullProposal, readAt = now }
    }


gateFor : String -> List Decode.Decision
gateFor step =
    List.filter (\item -> item.step == "gate") threadInbox
        |> List.head
        |> Maybe.map
            (\decision ->
                [ { decision
                    | step = step
                    , stepRun = "steprun|poc|waiting-1/" ++ step ++ "/-/1"
                    , prompt = "Accept the proposal."
                  }
                ]
            )
        |> Maybe.withDefault []


gateModel : String -> App.Model
gateModel step =
    let
        thread =
            threadModel.thread
    in
    { threadModel
        | runDetail = Just { threadDetail | steps = [ threadStep step "waiting" ] }
        , thread = { thread | inbox = gateFor step }
        , runProposal = RunProposal.Loaded { proposal = fullProposal, readAt = now }
    }


recordedWrite : Int -> String -> Maybe String -> Api.WriteResult
recordedWrite status message author =
    { status = status
    , message = message
    , author = author
    , time = Just "2026-11-22T04:00:00Z"
    }


heartbeatsAnswer : Decode.Orchestrators
heartbeatsAnswer =
    D.decodeString Decode.orchestratorsDecoder Fixtures.orchestratorsLiveAndDeadJson
        |> Result.withDefault { digest = Nothing, cards = [] }


now : Time.Posix
now =
    Time.millisToPosix 1795731908000


modelWithHeartbeats : App.Model
modelWithHeartbeats =
    { modelWithSession
        | heartbeats = Heartbeats.accept now heartbeatsAnswer Heartbeats.empty
    }


suite : Test
suite =
    describe "Mnemo.App"
        [ describe "update"
            [ test "the session fills the spaces, the selected space and the poll" <|
                \_ ->
                    App.update (State.GotSession (Ok session)) App.initialModel
                        |> Tuple.first
                        |> .session
                        |> Expect.equal (Just session)
            , test "a successful selection replaces the space and clears the run" <|
                \_ ->
                    let
                        selected =
                            { modelWithSession | selectedRun = Just "run|console|r1" }

                        updated =
                            App.update (State.GotSpace (Ok otherSession)) selected |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just otherSession) updated.session
                        , \_ -> Expect.equal Nothing updated.selectedRun
                        ]
                        ()
            , test "a refused selection keeps the runs and the space and shows the error" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotSpace (Err (Api.BadStatus 403))) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just session) updated.session
                        , \_ -> Expect.equal runs updated.runs
                        , \_ -> Expect.equal True (String.contains "403" (detailOf updated.selectionNotice))
                        ]
                        ()
            , test "a 401 keeps the last runs and says the session expired" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotRuns (Err Api.Unauthorized)) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal runs updated.runs
                        , \_ -> Expect.equal True updated.sessionExpired
                        , \_ -> Expect.equal True (String.contains "expired" (detailOf updated.runsNotice))
                        ]
                        ()
            , test "a failed read keeps the last runs and names the route" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotRuns (Err (Api.BadStatus 503))) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal runs updated.runs
                        , \_ -> Expect.equal True (String.contains "/api/runs" (detailOf updated.runsNotice))
                        ]
                        ()
            , test "a malformed run keeps the others and names the one left out" <|
                \_ ->
                    let
                        record =
                            case D.decodeString Decode.runsDecoder Fixtures.runsMalformedJson of
                                Err _ ->
                                    { runs = [], skipped = 0, firstError = Nothing }

                                Ok values ->
                                    Decode.decodeRuns values

                        updated =
                            App.update (State.GotRuns (Ok record)) modelWithSession |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal 2 (List.length updated.runs)
                        , \_ ->
                            Expect.equal True
                                (String.contains "1 run left out" (titleOf updated.runsNotice))
                        ]
                        ()
            , test "a first read that fails says none could be loaded" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotRuns (Err (Api.BadStatus 503)))
                                { modelWithSession | runs = [] }
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ ->
                            Expect.equal True
                                (String.contains "No run could be loaded." (detailOf updated.runsNotice))
                        ]
                        ()
            , test "a later read that fails keeps the last runs below" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotRuns (Err (Api.BadStatus 503))) modelWithSession |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal runs updated.runs
                        , \_ ->
                            Expect.equal True
                                (String.contains "stay below" (detailOf updated.runsNotice))
                        ]
                        ()
            , test "no session leaves no run list and says the session expired" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotSession (Err Api.Unauthorized)) App.initialModel
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal [] updated.runs
                        , \_ -> Expect.equal True updated.sessionExpired
                        ]
                        ()
            , test "polling keeps the zoom and pan of the graph" <|
                \_ ->
                    let
                        viewport =
                            { scale = 2, x = 10, y = 20 }

                        model =
                            { modelWithSession
                                | selectedRun = Just "run|console|r1"
                                , graph = Just graphFixture
                                , graphViewport = Just viewport
                            }
                    in
                    App.update (State.Poll (Time.millisToPosix 1000)) model
                        |> Tuple.first
                        |> .graphViewport
                        |> Expect.equal (Just viewport)
            , test "selecting another run resets the graph view" <|
                \_ ->
                    let
                        model =
                            { modelWithSession
                                | selectedRun = Just "run|console|r1"
                                , graph = Just graphFixture
                                , graphViewport = Just { scale = 2, x = 10, y = 20 }
                            }
                    in
                    App.update (State.SelectRun "run|console|r2") model
                        |> Tuple.first
                        |> .graphViewport
                        |> Expect.equal Nothing
            , test "a note with tags writes them and shows the saving notice" <|
                \_ ->
                    let
                        updated =
                            App.update (State.SelectNote "A note for the space." ["review", "draft"]) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just "A note for the space.") updated.note
                        , \_ -> Expect.equal ["review", "draft"] updated.tags
                        , \_ -> Expect.equal (Just "Saving the note…") updated.noteNotice
                        ]
                        ()
            , test "a successful save reads back the note and its tags" <|
                \_ ->
                    let
                        saved =
                            { note = Just "A note for the space."
                            , tags = ["review", "draft"]
                            }

                        updated =
                            App.update (State.GotSaveNote (Ok saved)) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just "A note for the space.") updated.note
                        , \_ -> Expect.equal ["review", "draft"] updated.tags
                        , \_ -> Expect.equal Nothing updated.noteNotice
                        ]
                        ()
            , test "a refused save keeps the last note and names the route" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotSaveNote (Err (Api.BadStatus 403)))
                                ({ modelWithSession | note = Just "A note.", tags = ["review", "draft"] })
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just "A note.") updated.note
                        , \_ -> Expect.equal ["review", "draft"] updated.tags
                        , \_ -> Expect.equal (Just True) (Maybe.map (String.contains "/api/session/space") updated.noteNotice)
                        , \_ -> Expect.equal (Just True) (Maybe.map (String.contains "403") updated.noteNotice)
                        ]
                        ()
            , test "an empty note with no session clears the note and sends nothing" <|
                \_ ->
                    App.update (State.SelectNote "" []) App.initialModel
                        |> Tuple.first
                        |> .note
                        |> Expect.equal Nothing
            , test "every non-GET request the page can send is a documented write" <|
                \_ ->
                    Expect.equal
                        [ "POST /api/session/space"
                        , "POST /api/runs"
                        , "POST /inbox/<step-run>/answer"
                        , "POST /inbox/<step-run>/approve"
                        , "POST /api/orchestrators/<name>/start"
                        , "POST /api/orchestrators/<name>/stop"
                        , "POST /api/orchestrators/<name>/beat"
                        , "POST /api/deliveries/<issue>/approvals/<approval>"
                        , "POST /api/runs/<run>/rerun"
                        ]
                        Api.writes
            , test "a 403 refusal of a write keeps the last state and shows the decision" <|
                \_ ->
                    let
                        updated =
                            App.update
                                (State.GotOrchestratorWrite "console" Heartbeats.Stop
                                    (Ok (Decode.Refused "the console refuses to stop this orchestrator"))
                                )
                                modelWithHeartbeats
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just heartbeatsAnswer) (Heartbeats.data updated.heartbeats.state)
                        , \_ ->
                            Expect.equal (Just True)
                                (Maybe.map
                                    (String.contains "the console refuses to stop this orchestrator")
                                    (Heartbeats.controlText (Heartbeats.controlFor "console" Heartbeats.Stop updated.heartbeats))
                                )
                        , \_ -> Expect.equal False updated.sessionExpired
                        ]
                        ()
            , test "a 409 refusal of a write keeps the last state and shows the decision" <|
                \_ ->
                    let
                        updated =
                            App.update
                                (State.GotOrchestratorWrite "graphos-studio" Heartbeats.Start
                                    (Ok (Decode.Refused "the orchestrator is already running"))
                                )
                                modelWithHeartbeats
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just heartbeatsAnswer) (Heartbeats.data updated.heartbeats.state)
                        , \_ ->
                            Expect.equal (Just True)
                                (Maybe.map
                                    (String.contains "the orchestrator is already running")
                                    (Heartbeats.controlText (Heartbeats.controlFor "graphos-studio" Heartbeats.Start updated.heartbeats))
                                )
                        ]
                        ()
            , test "a first read of the orchestrators that fails claims no earlier state" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotOrchestrators now (Err Api.Network)) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal Nothing (Heartbeats.data updated.heartbeats.state)
                        , \_ -> Expect.equal [] (Heartbeats.cards updated.heartbeats.state)
                        ]
                        ()
            , test "the start's body carries the workflow, its params and the by, and no other key" <|
                \_ ->
                    let
                        value =
                            Api.startBody
                                { workflow = "mnemo-plan"
                                , params = [ ( "change", "a-plan" ), ( "topic", "a plan" ) ]
                                , by = "ana"
                                }
                    in
                    case D.decodeValue (D.keyValuePairs D.value) value of
                        Err err ->
                            Expect.fail (D.errorToString err)

                        Ok fields ->
                            Expect.all
                                [ \_ -> Expect.equal [ "by", "params", "workflow" ] (List.sort (List.map Tuple.first fields))
                                , \_ ->
                                    Expect.equal
                                        (Ok "ana")
                                        (D.decodeValue (D.field "by" D.string) value)
                                , \_ ->
                                    Expect.equal
                                        (Ok [ ( "change", "a-plan" ), ( "topic", "a plan" ) ])
                                        (D.decodeValue (D.field "params" (D.dict D.string)) value
                                            |> Result.map Dict.toList
                                            |> Result.map List.sort
                                            |> Result.mapError D.errorToString
                                        )
                                ]
                                ()
            , test "a start accepted opens the run's thread" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotStart (Ok (Api.Accepted startAnswer))) proposalModel
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just "run|poc|r1") updated.selectedRun
                        , \_ -> Expect.equal (Just [ "a" ]) (Maybe.map (\detail -> List.map .id detail.steps) updated.runDetail)
                        , \_ ->
                            case updated.proposal.start of
                                NewProposal.Accepted answer ->
                                    Expect.equal 4242 answer.launch.pid

                                _ ->
                                    Expect.fail "the start is not shown as accepted"
                        ]
                        ()
            , test "a refused start keeps the prompt and the name and shows the message" <|
                \_ ->
                    let
                        refusal =
                            { status = 409
                            , message = "a run with the same parameters is not final: run|poc|r1"
                            , key = Just "run|poc|r1"
                            , run = Nothing
                            }

                        updated =
                            App.update (State.GotStart (Ok (Api.Refused refusal))) proposalModel
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal "plan a change" updated.proposal.prompt
                        , \_ -> Expect.equal "ana" updated.proposal.by
                        , \_ ->
                            case updated.proposal.start of
                                NewProposal.Refused shown ->
                                    Expect.all
                                        [ \_ -> Expect.equal 409 shown.status
                                        , \_ -> Expect.equal True (String.contains "run|poc|r1" shown.message)
                                        ]
                                        ()

                                _ ->
                                    Expect.fail "the refusal is not shown"
                        ]
                        ()
            , test "every start refusal keeps the prompt and shows the console's message" <|
                \_ ->
                    let
                        cases =
                            [ ( 403, Fixtures.startNoCsrfJson )
                            , ( 400, Fixtures.startMalformedJson )
                            , ( 400, Fixtures.startParameterMissingJson )
                            , ( 404, Fixtures.startNotImportedJson )
                            , ( 404, Fixtures.startNotStartableJson )
                            , ( 409, Fixtures.startBusyJson )
                            , ( 409, Fixtures.startLiveRunJson )
                            , ( 503, Fixtures.startLaunchFailedJson )
                            ]

                        check ( status, raw ) =
                            case D.decodeString Decode.refusalDecoder raw of
                                Err err ->
                                    Expect.fail (D.errorToString err)

                                Ok refusal ->
                                    let
                                        updated =
                                            App.update
                                                (State.GotStart (Ok (Api.Refused { refusal | status = status })))
                                                proposalModel
                                                |> Tuple.first
                                    in
                                    case updated.proposal.start of
                                        NewProposal.Refused shown ->
                                            Expect.all
                                                [ \_ -> Expect.equal status shown.status
                                                , \_ -> Expect.equal "plan a change" updated.proposal.prompt
                                                , \_ -> Expect.equal "ana" updated.proposal.by
                                                , \_ -> Expect.equal False (String.isEmpty shown.message)
                                                ]
                                                ()

                                        _ ->
                                            Expect.fail "the refusal is not shown"
                    in
                    Expect.all (List.map (\item _ -> check item) cases) ()
            , test "a failed launch keeps the stored run on the refusal" <|
                \_ ->
                    case D.decodeString Decode.refusalDecoder Fixtures.startLaunchFailedJson of
                        Err err ->
                            Expect.fail (D.errorToString err)

                        Ok refusal ->
                            let
                                updated =
                                    App.update
                                        (State.GotStart (Ok (Api.Refused { refusal | status = 503 })))
                                        proposalModel
                                        |> Tuple.first
                            in
                            case updated.proposal.start of
                                NewProposal.Refused shown ->
                                    Expect.equal (Just "run|poc|r1") (Maybe.map .key shown.run)

                                _ ->
                                    Expect.fail "the refusal is not shown"
            , test "the start control sends one write while sending" <|
                \_ ->
                    let
                        updated =
                            App.update State.StartRun proposalModel |> Tuple.first
                    in
                    case updated.proposal.start of
                        NewProposal.Sending ->
                            Expect.pass

                        _ ->
                            Expect.fail "the start did not enter its sending state"
            , test "a start that is not ready sends nothing" <|
                \_ ->
                    let
                        proposal =
                            proposalModel.proposal

                        notReady =
                            { proposalModel | proposal = { proposal | by = "" } }

                        updated =
                            App.update State.StartRun notReady |> Tuple.first
                    in
                    case updated.proposal.start of
                        NewProposal.Idle ->
                            Expect.pass

                        _ ->
                            Expect.fail "a start that is not ready still entered a state"
            , test "no request the panel can produce cancels, resumes or retries a run" <|
                \_ ->
                    Expect.all
                        [ \_ -> Expect.equal False (List.any (\request -> String.contains "cancel" request) NewProposal.requests)
                        , \_ -> Expect.equal False (List.any (\request -> String.contains "resume" request) NewProposal.requests)
                        , \_ -> Expect.equal False (List.any (\request -> String.contains "retry" request) NewProposal.requests)
                        , \_ -> Expect.equal True (List.all (String.startsWith "POST /api/runs") NewProposal.requests)
                        ]
                        ()
            , test "the answer control sends one write and shows it sending" <|
                \_ ->
                    let
                        typed =
                            App.update (State.SetAnswer questionStepRun "files" "rules.md") threadModel
                                |> Tuple.first

                        sending =
                            App.update (State.Answer questionStepRun) typed
                                |> Tuple.first
                    in
                    Expect.equal Thread.WriteSending (Thread.writeFor questionStepRun sending.thread)
            , test "an answer that is not ready sends nothing" <|
                \_ ->
                    let
                        updated =
                            App.update (State.Answer questionStepRun) threadModel
                                |> Tuple.first
                    in
                    Expect.equal Thread.WriteIdle (Thread.writeFor questionStepRun updated.thread)
            , test "a 200 answer is shown only after the console recorded it" <|
                \_ ->
                    let
                        updated =
                            App.update
                                (State.GotAnswer questionStepRun (Ok (recordedWrite 200 "" (Just "ana"))))
                                threadModel
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ ->
                            case Thread.writeFor questionStepRun updated.thread of
                                Thread.WriteDone write ->
                                    Expect.equal 200 write.status

                                _ ->
                                    Expect.fail "the answer is not shown as recorded"
                        , \_ ->
                            App.view updated
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "The console recorded the answer of ana at 2026-11-22T04:00:00Z." ]
                        ]
                        ()
            , test "a 409 answer shows the decision that won and offers no action again" <|
                \_ ->
                    let
                        updated =
                            App.update
                                (State.GotAnswer questionStepRun (Ok (recordedWrite 409 "ana answered first" (Just "ana"))))
                                threadModel
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ ->
                            case Thread.writeFor questionStepRun updated.thread of
                                Thread.WriteRefused write ->
                                    Expect.equal 409 write.status

                                _ ->
                                    Expect.fail "the conflict is not shown as a refusal"
                        , \_ ->
                            App.view updated
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "Another decision won (HTTP 409), of ana. ana answered first" ]
                        , \_ ->
                            App.view updated
                                |> Query.fromHtml
                                |> Query.hasNot [ Selector.text "Send the answer" ]
                        ]
                        ()
            , test "a 422 answer keeps the typed answer and shows the message next to the form" <|
                \_ ->
                    let
                        typed =
                            App.update (State.SetAnswer questionStepRun "files" "rules.md") threadModel
                                |> Tuple.first

                        updated =
                            App.update
                                (State.GotAnswer questionStepRun (Ok (recordedWrite 422 "files must be an array" Nothing)))
                                typed
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Dict.fromList [ ( "files", "rules.md" ) ]) (Thread.draftFor questionStepRun updated.thread)
                        , \_ ->
                            App.view updated
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "files must be an array" ]
                        , \_ ->
                            App.view updated
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "Send the answer" ]
                        , \_ ->
                            App.view updated
                                |> Query.fromHtml
                                |> Query.findAll [ Selector.class "mnemo-thread-controls" ]
                                |> Query.index 0
                                |> Query.has [ Selector.text "files must be an array" ]
                        , \_ ->
                            App.view updated
                                |> Query.fromHtml
                                |> Query.findAll [ Selector.class "mnemo-thread-controls" ]
                                |> Query.index 0
                                |> Query.has [ Selector.text "Send the answer" ]
                        ]
                        ()
            , test "an approval sends one write and is shown after the console recorded it" <|
                \_ ->
                    let
                        sending =
                            App.update (State.Approve approvalStepRun) threadModel
                                |> Tuple.first

                        updated =
                            App.update
                                (State.GotApprove approvalStepRun (Ok (recordedWrite 200 "" (Just "ana"))))
                                sending
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal Thread.WriteSending (Thread.writeFor approvalStepRun sending.thread)
                        , \_ ->
                            App.view updated
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "The console recorded the approval of ana at 2026-11-22T04:00:00Z." ]
                        ]
                        ()
            ]
        , describe "theme"
            [ test "nothing stored and a dark system opens dark" <|
                \_ ->
                    App.init
                        (E.object
                            [ ( "storedTheme", E.null )
                            , ( "prefersDark", E.bool True )
                            ]
                        )
                        |> Tuple.first
                        |> .theme
                        |> Expect.equal Tokens.Dark
            , test "a stored theme wins over the system preference" <|
                \_ ->
                    App.init
                        (E.object
                            [ ( "storedTheme", E.string "light" )
                            , ( "prefersDark", E.bool True )
                            ]
                        )
                        |> Tuple.first
                        |> .theme
                        |> Expect.equal Tokens.Light
            , test "the header toggle switches to the other theme" <|
                \_ ->
                    let
                        updated =
                            App.update State.ToggleTheme { initialModel | theme = Tokens.Light }
                                |> Tuple.first

                        html =
                            App.view updated |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Expect.equal Tokens.Dark updated.theme
                        , \_ ->
                            html
                                |> Query.has
                                    [ Selector.attribute (A.attribute "aria-label" "Switch to the light theme") ]
                        ]
                        ()
            ]
        , describe "view"
            [ test "the spaces panel marks the session's space" <|
                \_ ->
                    App.view modelWithSession
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "graphos-studio" ]
            , test "the selected space is marked for assistive users" <|
                \_ ->
                    App.view modelWithSession
                        |> Query.fromHtml
                        |> Query.has [ Selector.attribute (A.attribute "aria-current" "true") ]
            , test "an empty space says it has no run" <|
                \_ ->
                    App.view { modelWithSession | runs = [] }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "This space has no run." ]
            , test "the run list shows its loading state before the first answer" <|
                \_ ->
                    App.view { modelWithSession | runs = [], runsLoading = True }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "Loading runs…" ]
            , test "the graph shows its loading state before it is fetched" <|
                \_ ->
                    App.view { modelWithSession | selectedRun = Just "run|console|r1" }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "Loading the graph…" ]
            , test "a space and a run are buttons, so the keyboard reaches them" <|
                \_ ->
                    let
                        html =
                            App.view modelWithSession |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.tag "button", Selector.class "nav-item" ]
                        , \_ -> html |> Query.has [ Selector.tag "button", Selector.class "mnemo-run" ]
                        ]
                        ()
            , test "a stale run list stays visible beside the notice" <|
                \_ ->
                    let
                        html =
                            App.view
                                { modelWithSession
                                    | runsNotice =
                                        Just
                                            { level = "error"
                                            , route = "/api/runs"
                                            , title = "/api/runs is unreachable"
                                            , detail = "GET /api/runs is unreachable."
                                            }
                                }
                                |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "r1" ]
                        , \_ -> html |> Query.has [ Selector.attribute (A.attribute "title" "run|console|r1") ]
                        , \_ -> html |> Query.has [ Selector.text "/api/runs is unreachable" ]
                        ]
                        ()
            , test "a decode error is a banner with the route, the details and the runs below" <|
                \_ ->
                    let
                        updated =
                            App.update
                                (State.GotRuns (Err (Api.BadBody "Problem with the given value")))
                                modelWithSession
                                |> Tuple.first

                        opened =
                            App.update (State.ToggleNoticeDetails "/api/runs") updated
                                |> Tuple.first

                        html =
                            App.view opened |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.class "banner", Selector.class "banner-error" ]
                        , \_ -> html |> Query.has [ Selector.attribute (A.attribute "role" "alert") ]
                        , \_ -> html |> Query.has [ Selector.text "/api/runs did not decode" ]
                        , \_ -> html |> Query.has [ Selector.text "Problem with the given value" ]
                        , \_ -> html |> Query.has [ Selector.text "r1" ]
                        ]
                        ()
            , test "a dismissed banner stays hidden until the error text changes" <|
                \_ ->
                    let
                        failed =
                            App.update
                                (State.GotRuns (Err (Api.BadBody "boom")))
                                modelWithSession
                                |> Tuple.first

                        dismissed =
                            App.update
                                (State.DismissNotice "/api/runs" (detailOf failed.runsNotice))
                                failed
                                |> Tuple.first

                        sameAgain =
                            App.update
                                (State.GotRuns (Err (Api.BadBody "boom")))
                                dismissed
                                |> Tuple.first

                        different =
                            App.update
                                (State.GotRuns (Err (Api.BadBody "another")) )
                                dismissed
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ ->
                            App.view sameAgain
                                |> Query.fromHtml
                                |> Query.hasNot [ Selector.class "banner-error" ]
                        , \_ ->
                            App.view different
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "/api/runs did not decode" ]
                        ]
                        ()
            , test "a filter shows only its status rows and keeps the label count" <|
                \_ ->
                    let
                        failed =
                            [ makeRun "run|console|f1" "failed" Nothing
                            , makeRun "run|console|f2" "failed" Nothing
                            ]

                        passed =
                            List.map (\key -> makeRun key "passed" Nothing)
                                [ "run|console|p1", "run|console|p2", "run|console|p3", "run|console|p4", "run|console|p5" ]

                        model =
                            { modelWithSession
                                | runs = passed ++ failed
                                , runFilter = "failed"
                            }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "failed (2)" ]
                        , \_ -> html |> Query.has [ Selector.text "f1" ]
                        , \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-run" ]
                                |> Query.count (\count -> Expect.equal 2 count)
                        ]
                        ()
            , test "a workflow with no reported tokens shows the count and a dash" <|
                \_ ->
                    let
                        model =
                            { modelWithSession | runs = runsNoTokens }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "2 runs" ]
                        , \_ -> html |> Query.has [ Selector.text "card —" ]
                        , \_ -> html |> Query.has [ Selector.text "prompt —" ]
                        ]
                        ()
            , test "the session-expired message is shown" <|
                \_ ->
                    App.view { modelWithSession | sessionExpired = True }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "The session expired" ]
            , test "a node with a step run is reachable and clickable" <|
                \_ ->
                    let
                        graph =
                            graphFixture

                        detail =
                            D.decodeString Decode.runDetailDecoder Fixtures.runJson
                                |> Result.toMaybe

                        model =
                            { modelWithSession | selectedRun = Just "run|console|r1", graph = Just graph, runDetail = detail }
                    in
                    App.view model
                        |> Query.fromHtml
                        |> Query.findAll [ Selector.attribute (A.attribute "tabindex" "0") ]
                        |> Query.count (\count -> Expect.equal 3 count)
            , test "the graph is drawn with the viewport transform and the zoom controls" <|
                \_ ->
                    let
                        model =
                            { modelWithSession
                                | selectedRun = Just "run|console|r1"
                                , graph = Just graphFixture
                                , graphViewport = Just { scale = 2, x = 10, y = 20 }
                            }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.attribute (A.attribute "transform" "translate(10,20) scale(2)") ]
                        , \_ -> html |> Query.has [ Selector.attribute (A.attribute "aria-label" "Zoom in") ]
                        , \_ -> html |> Query.has [ Selector.attribute (A.attribute "aria-label" "Zoom out") ]
                        , \_ -> html |> Query.has [ Selector.text "Fit" ]
                        ]
                        ()
            , test "no side column with no node open, and a complete legend" <|
                \_ ->
                    let
                        model =
                            { modelWithSession
                                | selectedRun = Just "run|console|r1"
                                , graph = Just graphFixture
                            }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.hasNot [ Selector.class "mnemo-graph-side" ]
                        , \_ -> html |> Query.has [ Selector.text "dependency" ]
                        , \_ -> html |> Query.has [ Selector.text "implied dependency" ]
                        , \_ -> html |> Query.has [ Selector.text "· fans out" ]
                        ]
                        ()
            , test "the note shows its text and the joined tags" <|
                \_ ->
                    let
                        model =
                            { modelWithSession | note = Just "A note for the space.", tags = ["review", "draft"] }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.attribute (A.attribute "value" "A note for the space.") ]
                        , \_ -> html |> Query.has [ Selector.attribute (A.attribute "value" "review, draft") ]
                        ]
                        ()
            , test "the note save button is reachable" <|
                \_ ->
                    App.view { modelWithSession | note = Just "A note." }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "Save the note" ]
            , test "the saving notice is shown" <|
                \_ ->
                    App.view { modelWithSession | note = Just "A note.", noteNotice = Just "Saving the note…" }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "Saving the note…" ]
            , test "the thread shows its steps in order with their statuses" <|
                \_ ->
                    let
                        html =
                            App.view threadModel |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-thread-step" ]
                                |> Query.index 0
                                |> Query.has [ Selector.text "ask", Selector.text "waiting" ]
                        , \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-thread-step" ]
                                |> Query.index 1
                                |> Query.has [ Selector.text "gate", Selector.text "waiting" ]
                        ]
                        ()
            , test "a waiting step says so in words and shows its question" <|
                \_ ->
                    App.view threadModel
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "waiting for a person"
                            , Selector.text "Which files hold the rules?"
                            ]
            , test "the thread shows the proposal text with its path" <|
                \_ ->
                    App.view threadModel
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "openspec/changes/fixture-change/proposal.md"
                            , Selector.text "A person at an approval gate cannot see what a run proposes."
                            ]
            , test "the thread says the brainstorm is not written yet" <|
                \_ ->
                    App.view threadModel
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "The brainstorm is not written yet." ]
            , test "a question draws the field of its answer schema and an answer control" <|
                \_ ->
                    App.view threadModel
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "Files *"
                            , Selector.text "Send the answer"
                            ]
            , test "an approval draws an approve control and no answer field" <|
                \_ ->
                    let
                        html =
                            App.view approvalModel |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "Approve" ]
                        , \_ -> html |> Query.hasNot [ Selector.text "Files *" ]
                        ]
                        ()
            , test "an approval of the thread shows the summary of what is approved before its control" <|
                \_ ->
                    let
                        html =
                            App.view approvalModel |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.find [ Selector.class "mnemo-approval-summary" ]
                                |> Expect.all
                                    [ Query.has [ Selector.text approvalStepRun ]
                                    , Query.has [ Selector.text "Sign the report." ]
                                    , Query.has [ Selector.text " · waiting" ]
                                    , Query.has [ Selector.text "not available" ]
                                    ]
                        , \_ ->
                            html
                                |> Query.find [ Selector.class "mnemo-thread-controls" ]
                                |> Query.children []
                                |> Query.first
                                |> Query.has [ Selector.class "mnemo-approval-summary" ]
                        ]
                        ()
            , test "the thread's fields and controls are labelled and reachable by keyboard" <|
                \_ ->
                    let
                        html =
                            App.view threadModel |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.tag "label", Selector.text "Files *" ]
                        , \_ -> html |> Query.has [ Selector.tag "input" ]
                        , \_ -> html |> Query.has [ Selector.tag "button", Selector.text "Send the answer" ]
                        ]
                        ()
            , test "the panel lists an available and an unavailable workflow with its reason" <|
                \_ ->
                    let
                        proposal =
                            NewProposal.initial

                        model =
                            { modelWithSession
                                | proposal = { proposal | workflows = workflowEntries, loaded = True }
                            }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "w-startable" ]
                        , \_ -> html |> Query.has [ Selector.text "w-missing" ]
                        , \_ ->
                            html
                                |> Query.has
                                    [ Selector.text "the workflow is not imported in the space poc" ]
                        ]
                        ()
            , test "a console without the route hides the picker and says why" <|
                \_ ->
                    let
                        proposal =
                            NewProposal.initial

                        model =
                            { modelWithSession
                                | proposal = { proposal | notServed = True, workflows = [] }
                            }
                    in
                    App.view model
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text
                                "This console does not list startable workflows (GET /api/workflows)."
                            ]
            , test "a space with no startable workflow says so" <|
                \_ ->
                    let
                        proposal =
                            NewProposal.initial

                        model =
                            { modelWithSession
                                | proposal = { proposal | loaded = True, workflows = [] }
                            }
                    in
                    App.view model
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "No workflow can be started from here." ]
            , test "the chosen workflow draws the suggested change and the prompt" <|
                \_ ->
                    App.view proposalModel
                        |> Query.fromHtml
                        |> Query.has [ Selector.attribute (A.attribute "value" "plan-a-change") ]
            , test "the name field stays usable when the console does not list workflows" <|
                \_ ->
                    let
                        proposal =
                            NewProposal.initial

                        model =
                            { modelWithSession
                                | proposal = { proposal | notServed = True, workflows = [] }
                            }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "Your name" ]
                        , \_ ->
                            html
                                |> Query.has
                                    [ Selector.text
                                        "This console does not list startable workflows (GET /api/workflows)."
                                    ]
                        ]
                        ()
            , test "a launch that fails shows the stored run, still queued" <|
                \_ ->
                    case D.decodeString Decode.refusalDecoder Fixtures.startLaunchFailedJson of
                        Err err ->
                            Expect.fail (D.errorToString err)

                        Ok refusal ->
                            let
                                proposal =
                                    proposalModel.proposal
                            in
                            App.view
                                { proposalModel
                                    | proposal =
                                        { proposal | start = NewProposal.Refused { refusal | status = 503 } }
                                }
                                |> Query.fromHtml
                                |> Query.has
                                    [ Selector.text
                                        "The run run|poc|r1 is stored and still queued; the console could not launch it."
                                    ]
            , test "editing the prompt keeps a parameter the person typed" <|
                \_ ->
                    let
                        entry =
                            { workflow = "w-extra"
                            , description = Nothing
                            , params = [ "change", "topic", "colour" ]
                            , available = True
                            , reason = Nothing
                            }

                        proposal =
                            let
                                base =
                                    NewProposal.initial
                            in
                            { base
                                | workflows = workflowEntries ++ [ entry ]
                                , loaded = True
                                , chosen = Just "w-extra"
                                , prompt = "a plan"
                                , params =
                                    NewProposal.fieldsFor { params = entry.params, prompt = "a plan" }
                                        |> Dict.insert "colour" "red"
                                , by = "ana"
                            }

                        updated =
                            App.update (State.SetPrompt "another plan")
                                { proposalModel | proposal = proposal }
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just "red") (Dict.get "colour" updated.proposal.params)
                        , \_ -> Expect.equal (Just "another-plan") (Dict.get "change" updated.proposal.params)
                        , \_ -> Expect.equal (Just "another plan") (Dict.get "topic" updated.proposal.params)
                        ]
                        ()
            , test "the start is a labelled control, reachable by keyboard" <|
                \_ ->
                    App.view proposalModel
                        |> Query.fromHtml
                        |> Query.has [ Selector.tag "button", Selector.text "Start the run" ]
            , test "the list names a run like its pull request" <|
                \_ ->
                    let
                        namedRuns =
                            case D.decodeString Decode.runsDecoder Fixtures.runsWithParamsJson of
                                Err _ ->
                                    []

                                Ok values ->
                                    (Decode.decodeRuns values).runs

                        model =
                            { modelWithSession | runs = namedRuns }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "openspec: mnemo-deliveries" ]
                        , \_ -> html |> Query.has [ Selector.text "openspec-release · r3" ]
                        ]
                        ()
            , test "the run filter matches a run by its name" <|
                \_ ->
                    let
                        namedRuns =
                            case D.decodeString Decode.runsDecoder Fixtures.runsWithParamsJson of
                                Err _ ->
                                    []

                                Ok values ->
                                    (Decode.decodeRuns values).runs
                    in
                    Expect.all
                        [ \_ -> Expect.equal 1 (List.length (RunList.filterRuns "deliveries" namedRuns))
                        , \_ ->
                            Expect.equal [ "run|console|r3" ]
                                (List.map .key (RunList.filterRuns "deliveries" namedRuns))
                        ]
                        ()
            , test "the graph header names the selected run like its pull request" <|
                \_ ->
                    let
                        graph =
                            graphFixture

                        detail =
                            D.decodeString Decode.runDetailDecoder Fixtures.runJson
                                |> Result.toMaybe

                        model =
                            { modelWithSession
                                | selectedRun = Just "run|console|r1"
                                , graph = Just graph
                                , runDetail = detail
                            }
                    in
                    App.view model
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "dev-plan · r1" ]
            , test "the graph header links the selected run to its pull request" <|
                \_ ->
                    let
                        graph =
                            graphFixture

                        detail =
                            D.decodeString Decode.runDetailDecoder Fixtures.runJson
                                |> Result.toMaybe

                        prStep =
                            { key = "run|console|r1/draft-pr/-/1"
                            , status = "passed"
                            , attempt = 1
                            , reason = Nothing
                            , started = Nothing
                            , ended = Nothing
                            , cardTokens = 0
                            , promptTokens = 0
                            , output =
                                Just "{ \"number\": 18, \"url\": \"https://github.com/x/y/pull/18\" }"
                            , outputText = Nothing
                            , page = Nothing
                            , trace = Nothing
                            }

                        baseThread =
                            modelWithSession.thread

                        stepRuns =
                            Dict.insert prStep.key prStep baseThread.stepRuns

                        thread =
                            { baseThread | stepRuns = stepRuns }

                        model =
                            { modelWithSession
                                | selectedRun = Just "run|console|r1"
                                , graph = Just graph
                                , runDetail = detail
                                , thread = thread
                            }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.attribute (A.attribute "href" "https://github.com/x/y/pull/18") ]
                        , \_ -> html |> Query.has [ Selector.text "#18" ]
                        ]
                        ()
            , test "the conversation names the selected run like its pull request" <|
                \_ ->
                    let
                        html =
                            App.view threadModel |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.class "mnemo-run-title", Selector.text "plan" ]
                        , \_ ->
                            html
                                |> Query.has
                                    [ Selector.class "mnemo-run-subtitle"
                                    , Selector.text "dev-plan · waiting-1"
                                    ]
                        ]
                        ()
            , test "a run with no pull request step run shows no link" <|
                \_ ->
                    App.view { threadModel | graph = Just graphFixture }
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.class "mnemo-run-pr" ]
            ]
        , describe "the proposal section"
            [ test "a proposal shows its summary, Why, What Changes, capabilities, tasks and source" <|
                \_ ->
                    let
                        html =
                            App.view proposalSectionModel |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.class "mnemo-proposal-section" ]
                        , \_ -> html |> Query.has [ Selector.text "Adds a proposal section to the run view." ]
                        , \_ -> html |> Query.has [ Selector.text "A validator cannot see the proposal without opening files." ]
                        , \_ -> html |> Query.has [ Selector.text "The first change." ]
                        , \_ -> html |> Query.has [ Selector.text "The second change." ]
                        , \_ -> html |> Query.has [ Selector.text "The third change." ]
                        , \_ -> html |> Query.has [ Selector.text "cap-one" ]
                        , \_ -> html |> Query.has [ Selector.text "cap-two" ]
                        , \_ -> html |> Query.has [ Selector.text "cap-modified" ]
                        , \_ -> html |> Query.has [ Selector.text "2 done, 1 open" ]
                        , \_ -> html |> Query.has [ Selector.text "openspec/changes/fixture-change/proposal.md" ]
                        ]
                        ()
            , test "a proposal with no tasks and one capability shows zeros and the capability" <|
                \_ ->
                    let
                        html =
                            App.view
                                { proposalSectionModel
                                    | runProposal =
                                        RunProposal.Loaded
                                            { proposal =
                                                { fullProposal
                                                    | whatChanges = [ "One change." ]
                                                    , newCapabilities = []
                                                    , modifiedCapabilities = [ "cap-one" ]
                                                    , tasksDone = 0
                                                    , tasksOpen = 0
                                                }
                                            , readAt = now
                                            }
                                }
                                |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "One change." ]
                        , \_ -> html |> Query.has [ Selector.text "cap-one" ]
                        , \_ -> html |> Query.has [ Selector.text "0 done, 0 open" ]
                        ]
                        ()
            , test "selecting another run reads its proposal and shows it instead of the first" <|
                \_ ->
                    let
                        selected =
                            App.update (State.SelectRun "run|console|r2") proposalSectionModel
                                |> Tuple.first

                        loaded =
                            App.update
                                (State.GotProposal now (Ok { fullProposal | summary = "The second proposal." }))
                                selected
                                |> Tuple.first

                        html =
                            App.view loaded |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Expect.equal RunProposal.Loading selected.runProposal
                        , \_ -> html |> Query.has [ Selector.text "The second proposal." ]
                        , \_ -> html |> Query.hasNot [ Selector.text "Adds a proposal section to the run view." ]
                        ]
                        ()
            , test "a 404 of the proposal shows no section and no error and keeps the run" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotProposal now (Err Api.NotFound)) proposalSectionModel
                                |> Tuple.first

                        html =
                            App.view updated |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Expect.equal RunProposal.NotFound updated.runProposal
                        , \_ -> html |> Query.hasNot [ Selector.class "mnemo-proposal-section" ]
                        , \_ -> html |> Query.hasNot [ Selector.text "did not decode" ]
                        , \_ -> Expect.equal Nothing updated.graphNotice
                        ]
                        ()
            , test "an answer that does not decode shows the console's error and no partial section" <|
                \_ ->
                    let
                        updated =
                            App.update
                                (State.GotProposal now (Err (Api.BadBody "Problem with the given value")))
                                { proposalSectionModel | runProposal = RunProposal.Loading }
                                |> Tuple.first

                        html =
                            App.view updated |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.text
                                        "The answer of /api/runs/<run>/proposal did not decode: Problem with the given value"
                                    ]
                        , \_ -> html |> Query.hasNot [ Selector.text "Adds a proposal section to the run view." ]
                        ]
                        ()
            , test "a 401 of the proposal read marks the session expired and shows no section" <|
                \_ ->
                    let
                        updated =
                            App.update
                                (State.GotProposal now (Err Api.Unauthorized))
                                { proposalSectionModel | runProposal = RunProposal.Loading }
                                |> Tuple.first

                        html =
                            App.view updated |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Expect.equal True updated.sessionExpired
                        , \_ -> html |> Query.has [ Selector.text "The session expired" ]
                        , \_ -> html |> Query.hasNot [ Selector.class "mnemo-proposal-section" ]
                        ]
                        ()
            , test "a run waiting at an accept-proposal gate shows the proposal at the gate" <|
                \_ ->
                    let
                        html =
                            App.view (gateModel "accept-proposal") |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-gate-proposal" ]
                                |> Query.count (\count -> Expect.equal 1 count)
                        , \_ ->
                            html
                                |> Query.find [ Selector.class "mnemo-gate-proposal" ]
                                |> Query.has [ Selector.text "Adds a proposal section to the run view." ]
                        ]
                        ()
            , test "a run waiting at another gate shows no proposal at the gate" <|
                \_ ->
                    App.view (gateModel "gate")
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.class "mnemo-gate-proposal" ]
            , test "a run waiting at an accept-proposal gate with no proposal shows none" <|
                \_ ->
                    let
                        model =
                            gateModel "accept-proposal"
                    in
                    App.view { model | runProposal = RunProposal.NotFound }
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.class "mnemo-gate-proposal" ]
            , test "the section's only request is a GET of the proposal route" <|
                \_ ->
                    Expect.equal [ "GET /api/runs/<run>/proposal" ] RunProposal.requests
            , test "a later read that fails keeps the last proposal and offers a retry" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotProposal now (Err (Api.BadStatus 503))) proposalSectionModel
                                |> Tuple.first

                        html =
                            App.view updated |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just fullProposal) (RunProposal.last updated.runProposal)
                        , \_ -> html |> Query.has [ Selector.text "Adds a proposal section to the run view." ]
                        , \_ -> html |> Query.has [ Selector.tag "button", Selector.text "Retry the proposal" ]
                        ]
                        ()
            , test "the section refreshes only while it holds or last held a proposal" <|
                \_ ->
                    Expect.all
                        [ \_ ->
                            Expect.equal True
                                (RunProposal.active (RunProposal.Loaded { proposal = fullProposal, readAt = now }))
                        , \_ -> Expect.equal False (RunProposal.active RunProposal.NotFound)
                        , \_ -> Expect.equal False (RunProposal.active RunProposal.Loading)
                        ]
                        ()
            , test "starting a run reads that run's proposal instead of the last" <|
                \_ ->
                    App.update (State.GotStart (Ok (Api.Accepted startAnswer))) proposalModel
                        |> Tuple.first
                        |> .runProposal
                        |> Expect.equal RunProposal.Loading
            , test "selecting a held run in another space reads its proposal, not the last" <|
                \_ ->
                    let
                        selected =
                            App.update (State.SelectHeldRun otherSession.space "run|console|r1")
                                { modelWithSession
                                    | runProposal = RunProposal.Loaded { proposal = fullProposal, readAt = now }
                                }
                                |> Tuple.first

                        updated =
                            App.update (State.GotSpace (Ok otherSession)) selected
                                |> Tuple.first
                    in
                    Expect.equal RunProposal.Loading updated.runProposal
            , test "the section, its source path and its labels are reachable by keyboard" <|
                \_ ->
                    let
                        html =
                            App.view proposalSectionModel |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.class "mnemo-proposal-section"
                                    , Selector.attribute (A.tabindex 0)
                                    , Selector.attribute (A.attribute "role" "group")
                                    , Selector.attribute (A.attribute "aria-label" "Proposal of the selected run")
                                    ]
                        , \_ ->
                            html
                                |> Query.has
                                    [ Selector.tag "code"
                                    , Selector.attribute (A.tabindex 0)
                                    , Selector.attribute (A.attribute "aria-label" "Proposal source path")
                                    ]
                        , \_ ->
                            html
                                |> Query.has
                                    [ Selector.tag "button"
                                    , Selector.attribute (A.attribute "aria-label" "Copy the proposal source path")
                                    ]
                        , \_ -> html |> Query.has [ Selector.text "Summary" ]
                        , \_ -> html |> Query.has [ Selector.text "Why" ]
                        , \_ -> html |> Query.has [ Selector.text "What Changes" ]
                        , \_ -> html |> Query.has [ Selector.text "New capabilities" ]
                        , \_ -> html |> Query.has [ Selector.text "Modified capabilities" ]
                        , \_ -> html |> Query.has [ Selector.text "Tasks" ]
                        , \_ -> html |> Query.has [ Selector.text "Source" ]
                        ]
                        ()
            ]

        , describe "the Runs and Deliveries switch"
            [ test "the page opens on Runs and offers Deliveries beside it" <|
                \_ ->
                    let
                        html =
                            App.view modelWithSession |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Expect.equal "runs" modelWithSession.listView
                        , \_ -> html |> Query.has [ Selector.text "Runs" ]
                        , \_ -> html |> Query.has [ Selector.text "Deliveries" ]
                        , \_ -> html |> Query.has [ Selector.text "r1" ]
                        , \_ -> html |> Query.hasNot [ Selector.class "mnemo-delivery-row" ]
                        ]
                        ()
            , test "selecting Deliveries shows the deliveries and Runs keeps its filter and run" <|
                \_ ->
                    let
                        deliveriesAnswer =
                            D.decodeString Decode.deliveriesDecoder Scenarios.deliveriesScenarioJson
                                |> Result.withDefault { digest = Nothing, deliveries = [] }

                        start =
                            { modelWithSession
                                | runFilter = "failed"
                                , selectedRun = Just "run|console|r1"
                                , deliveries = Deliveries.accept (Time.millisToPosix 0) deliveriesAnswer Deliveries.empty
                            }

                        opened =
                            App.update (State.SelectListView "deliveries") start
                                |> Tuple.first

                        closed =
                            App.update (State.SelectListView "runs") opened
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal "deliveries" opened.listView
                        , \_ -> Expect.equal (Just "run|console|r1") opened.selectedRun
                        , \_ ->
                            App.view opened
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "SOL-2062" ]
                        , \_ -> Expect.equal "runs" closed.listView
                        , \_ -> Expect.equal "failed" closed.runFilter
                        , \_ -> Expect.equal (Just "run|console|r1") closed.selectedRun
                        ]
                        ()
            , test "another space keeps the choice, clears the selection and reads the new space" <|
                \_ ->
                    let
                        deliveriesAnswer =
                            D.decodeString Decode.deliveriesDecoder Scenarios.deliveriesScenarioJson
                                |> Result.withDefault { digest = Nothing, deliveries = [] }

                        start =
                            { modelWithSession
                                | listView = "deliveries"
                                , deliveries =
                                    Deliveries.accept (Time.millisToPosix 0) deliveriesAnswer Deliveries.empty
                                        |> Deliveries.startBoard "SOL-2062"
                            }

                        changed =
                            App.update (State.GotSpace (Ok otherSession)) start
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal "deliveries" changed.listView
                        , \_ -> Expect.equal Nothing (Deliveries.selected changed.deliveries)
                        , \_ -> Expect.equal Nothing (Deliveries.data (Deliveries.list changed.deliveries))
                        ]
                        ()
            ]
        ]
