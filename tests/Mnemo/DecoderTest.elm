module Mnemo.DecoderTest exposing (suite)

{-| The console API decoders against the copied fixtures. A renamed field must
fail the decoder, not silently become a default.
-}

import Expect
import Json.Decode as D
import Mnemo.Decode as Decode
import Mnemo.DeliveryScenarios as Scenarios
import Mnemo.Fixtures as Fixtures
import Test exposing (Test, describe, test)


decode : D.Decoder a -> String -> Result String a
decode decoder raw =
    D.decodeString decoder raw |> Result.mapError D.errorToString


{-| The `/api/runs` answer, decoded run by run: the error of the run list
itself (missing or non-list `runs`) or the kept runs with what was left out.
-}
runsRecord : String -> Result String { runs : List Decode.Run, skipped : Int, firstError : Maybe String }
runsRecord raw =
    decode Decode.runsDecoder raw
        |> Result.mapError (\list -> "runs list: " ++ list)
        |> Result.map Decode.decodeRuns


cardTotal : Decode.Run -> Maybe Int
cardTotal run =
    case run.tokens of
        Just tokens ->
            tokens.card

        Nothing ->
            Nothing


promptTotal : Decode.Run -> Maybe Int
promptTotal run =
    case run.tokens of
        Just tokens ->
            tokens.prompt

        Nothing ->
            Nothing


suite : Test
suite =
    describe "Mnemo.Decode"
        [ test "session: spaces, selected space, poll and CSRF token" <|
            \_ ->
                case decode Decode.sessionDecoder Fixtures.sessionJson of
                    Err err ->
                        Expect.fail err

                    Ok session ->
                        Expect.equal
                            { space = "console"
                            , spaces = [ "console", "graphos-studio" ]
                            , poll = 2
                            , csrf = "csrf-token-of-the-session"
                            , apiVersion = Just 3
                            }
                            session
        , test "session: the console's api_version is read when it is there and read from the fixture" <|
            \_ ->
                Expect.equal
                    [ Ok (Just 1), Ok (Just 3) ]
                    [ decode Decode.sessionDecoder """{"api_version":1,"csrf":"<csrf>","digest":"<digest>","poll_interval":2,"space":"poc","spaces":["poc"]}"""
                        |> Result.map .apiVersion
                    , decode Decode.sessionDecoder Fixtures.sessionJson
                        |> Result.map .apiVersion
                    ]
        , test "api version: a console on another version is named, the expected one and a silent one are not" <|
            \_ ->
                Expect.equal
                    [ Just ("console API v" ++ String.fromInt (Decode.expectedApiVersion + 1) ++ ", the studio expects v" ++ String.fromInt Decode.expectedApiVersion), Nothing, Nothing ]
                    [ Decode.apiVersionMismatch (Just (Decode.expectedApiVersion + 1))
                    , Decode.apiVersionMismatch (Just Decode.expectedApiVersion)
                    , Decode.apiVersionMismatch Nothing
                    ]
        , test "runs: three runs, the first with its token totals" <|
            \_ ->
                case runsRecord Fixtures.runsJson of
                    Err err ->
                        Expect.fail err

                    Ok record ->
                        case List.head record.runs of
                            Nothing ->
                                Expect.fail "the fixture holds no run"

                            Just run ->
                                Expect.all
                                    [ \_ -> Expect.equal 3 (List.length record.runs)
                                    , \_ -> Expect.equal 0 record.skipped
                                    , \_ -> Expect.equal ( Just 1200, Just 3400 ) ( cardTotal run, promptTotal run )
                                    , \_ -> Expect.equal [ Nothing, Nothing, Nothing ] (List.map .params record.runs)
                                    ]
                                    ()
        , test "runs: a run with its params keeps them, the others decode with none" <|
            \_ ->
                case runsRecord Fixtures.runsWithParamsJson of
                    Err err ->
                        Expect.fail err

                    Ok record ->
                        Expect.all
                            [ \_ -> Expect.equal 3 (List.length record.runs)
                            , \_ -> Expect.equal 0 record.skipped
                            , \_ ->
                                Expect.equal
                                    [ Nothing
                                    , Nothing
                                    , Just [ ( "change", "mnemo-deliveries" ) ]
                                    ]
                                    (List.map .params record.runs)
                            ]
                            ()
        , test "runs: a console without token totals decodes every run with missing tokens" <|
            \_ ->
                case runsRecord Fixtures.runsNoTokensJson of
                    Err err ->
                        Expect.fail err

                    Ok record ->
                        Expect.all
                            [ \_ -> Expect.equal 2 (List.length record.runs)
                            , \_ -> Expect.equal 0 record.skipped
                            , \_ -> Expect.equal True (List.all (\run -> run.tokens == Nothing) record.runs)
                            ]
                            ()
        , test "runs: one malformed run is left out, the others keep" <|
            \_ ->
                case runsRecord Fixtures.runsMalformedJson of
                    Err err ->
                        Expect.fail err

                    Ok record ->
                        Expect.all
                            [ \_ -> Expect.equal 2 (List.length record.runs)
                            , \_ -> Expect.equal 1 record.skipped
                            , \_ -> Expect.equal (Just True) (Maybe.map (\e -> String.contains "status" e) record.firstError)
                            ]
                            ()
        , test "runs: an answer without a runs list fails the whole read" <|
            \_ ->
                case decode Decode.runsDecoder "{ \"foo\": 1 }" of
                    Err _ ->
                        Expect.pass

                    Ok _ ->
                        Expect.fail "an answer without a runs list still decoded"
        , test "run detail: a run without token totals decodes with missing tokens" <|
            \_ ->
                case decode Decode.runDetailDecoder Fixtures.runNoTokensJson of
                    Err err ->
                        Expect.fail err

                    Ok detail ->
                        Expect.equal Nothing detail.run.tokens
        , test "session: mnemo's console sends poll_interval" <|
            \_ ->
                case decode Decode.sessionDecoder Fixtures.sessionMnemoJson of
                    Err err ->
                        Expect.fail err

                    Ok session ->
                        Expect.all
                            [ \_ -> Expect.equal [ "console", "graphos-studio" ] session.spaces
                            , \_ -> Expect.equal 2 session.poll
                            ]
                            ()
        , test "run detail: the board and its step runs" <|
            \_ ->
                case decode Decode.runDetailDecoder Fixtures.runJson of
                    Err err ->
                        Expect.fail err

                    Ok detail ->
                        Expect.equal
                            [ ( "plan", "passed" ), ( "code", "running" ), ( "gate", "waiting" ) ]
                            (List.map (\step -> ( step.id, step.status )) detail.steps)
        , test "graph: nodes, layers, edges and implied" <|
            \_ ->
                case decode Decode.graphDecoder Fixtures.graphJson of
                    Err err ->
                        Expect.fail err

                    Ok graph ->
                        Expect.all
                            [ \_ -> Expect.equal [ 0, 1, 1, 2 ] (List.map .layer graph.nodes)
                            , \_ -> Expect.equal 5 (List.length graph.edges)
                            , \_ ->
                                Expect.equal
                                    [ "plan" ]
                                    (List.map .from (List.filter .implied graph.edges))
                            ]
                            ()
        , test "step run: status, attempt and token use" <|
            \_ ->
                case decode Decode.stepRunDetailDecoder Fixtures.stepRunJson of
                    Err err ->
                        Expect.fail err

                    Ok stepRun ->
                        Expect.equal
                            ( ( "running", 2 ), ( 1200, 3400 ) )
                            ( ( stepRun.status, stepRun.attempt ), ( stepRun.cardTokens, stepRun.promptTokens ) )
        , describe "orchestrator"
            [ test "a live orchestrator: state, heartbeat, counts and causes" <|
                \_ ->
                    case decode Decode.orchestratorDecoder Fixtures.orchestratorLiveJson of
                        Err err ->
                            Expect.fail err

                        Ok report ->
                            Expect.all
                                [ \_ -> Expect.equal True report.live
                                , \_ -> Expect.equal (Just "2026-11-26T22:25:08Z") report.lastHeartbeat
                                , \_ -> Expect.equal (Just 1) report.sequence
                                , \_ -> Expect.equal [ "decided", "granted" ] report.causes
                                ]
                                ()
            , test "none after one ran: the heartbeat stays, the state is not live" <|
                \_ ->
                    case decode Decode.orchestratorDecoder Fixtures.orchestratorGoneJson of
                        Err err ->
                            Expect.fail err

                        Ok report ->
                            Expect.equal
                                ( False, Just "2026-11-26T22:25:08Z", Just 1 )
                                ( report.live, report.lastHeartbeat, report.sequence )
            , test "a space never held: no heartbeat and no counts" <|
                \_ ->
                    case decode Decode.orchestratorDecoder Fixtures.orchestratorNeverJson of
                        Err err ->
                            Expect.fail err

                        Ok report ->
                            Expect.all
                                [ \_ -> Expect.equal False report.live
                                , \_ -> Expect.equal Nothing report.lastHeartbeat
                                , \_ -> Expect.equal Nothing report.held
                                , \_ -> Expect.equal [] report.runs
                                ]
                                ()
            , test "a list of the seven words and one the page does not know" <|
                \_ ->
                    case decode Decode.orchestratorDecoder Fixtures.orchestratorWordsJson of
                        Err err ->
                            Expect.fail err

                        Ok report ->
                            Expect.equal
                                [ "held", "moves", "later", "waits", "failed", "remediation", "off", "queued" ]
                                (List.map .word report.runs)
            , test "a renamed field of the orchestrator fails the decoder" <|
                \_ ->
                    let
                        renamed =
                            String.replace "\"live\"" "\"alive\"" Fixtures.orchestratorLiveJson
                    in
                    case decode Decode.orchestratorDecoder renamed of
                        Err _ ->
                            Expect.pass

                        Ok _ ->
                            Expect.fail "a renamed live field still decoded"
            ]
        , describe "workflows, starts and decisions"
            [ test "workflows: two entries, one available, in the console's order" <|
                \_ ->
                    case decode Decode.workflowsDecoder Fixtures.workflowsJson of
                        Err err ->
                            Expect.fail err

                        Ok entries ->
                            case entries of
                                [ first, second ] ->
                                    Expect.all
                                        [ \_ -> Expect.equal "w-startable" first.workflow
                                        , \_ -> Expect.equal True first.available
                                        , \_ -> Expect.equal [ "change", "topic" ] first.params
                                        , \_ -> Expect.equal (Just "Plan a change") first.description
                                        , \_ -> Expect.equal "w-missing" second.workflow
                                        , \_ -> Expect.equal False second.available
                                        , \_ -> Expect.equal [] second.params
                                        , \_ ->
                                            Expect.equal
                                                (Just "the workflow is not imported in the space poc")
                                                second.reason
                                        ]
                                        ()

                                _ ->
                                    Expect.fail "the fixture holds two workflows"
            , test "a renamed workflows field fails the decoder" <|
                \_ ->
                    let
                        renamed =
                            String.replace "\"workflows\"" "\"flows\"" Fixtures.workflowsJson
                    in
                    case decode Decode.workflowsDecoder renamed of
                        Err _ ->
                            Expect.pass

                        Ok _ ->
                            Expect.fail "a renamed workflows field still decoded"
            , test "start: a 202 answer with the run, its steps and its launch" <|
                \_ ->
                    case decode Decode.startAnswerDecoder Fixtures.startJson of
                        Err err ->
                            Expect.fail err

                        Ok answer ->
                            Expect.all
                                [ \_ -> Expect.equal "run|poc|r1" answer.run.key
                                , \_ -> Expect.equal "stopped" answer.run.status
                                , \_ -> Expect.equal "mnemo-plan" answer.run.workflow
                                , \_ -> Expect.equal 4242 answer.launch.pid
                                , \_ -> Expect.equal (Just "/log/r1.log") answer.launch.log
                                , \_ -> Expect.equal [ ( "a", "pending" ) ] (List.map (\step -> ( step.id, step.status )) answer.steps)
                                ]
                                ()
            , test "a start refusal names the console's message" <|
                \_ ->
                    case decode Decode.refusalDecoder Fixtures.startNoCsrfJson of
                        Err err ->
                            Expect.fail err

                        Ok refusal ->
                            Expect.equal
                                "forbidden: a CSRF token bound to the session is required"
                                refusal.message
            , test "a live run refusal names the run that won" <|
                \_ ->
                    case decode Decode.refusalDecoder Fixtures.startLiveRunJson of
                        Err err ->
                            Expect.fail err

                        Ok refusal ->
                            Expect.all
                                [ \_ -> Expect.equal True (String.contains "run|poc|r1" refusal.message)
                                , \_ -> Expect.equal Nothing refusal.run
                                ]
                                ()
            , test "a failed launch keeps the stored run, still queued" <|
                \_ ->
                    case decode Decode.refusalDecoder Fixtures.startLaunchFailedJson of
                        Err err ->
                            Expect.fail err

                        Ok refusal ->
                            Expect.all
                                [ \_ -> Expect.equal True (String.contains "no such program" refusal.message)
                                , \_ -> Expect.equal (Just "run|poc|r1") (Maybe.map .key refusal.run)
                                , \_ -> Expect.equal (Just "stopped") (Maybe.map .status refusal.run)
                                ]
                                ()
            , test "inbox: a question with its schema and an approval with none" <|
                \_ ->
                    case decode Decode.inboxDecoder Fixtures.inboxJson of
                        Err err ->
                            Expect.fail err

                        Ok items ->
                            case items of
                                [ question, approval ] ->
                                    Expect.all
                                        [ \_ -> Expect.equal Decode.Question question.kind
                                        , \_ -> Expect.equal "run|poc|waiting-1" question.run
                                        , \_ -> Expect.equal "steprun|poc|waiting-1/ask/-/1" question.stepRun
                                        , \_ ->
                                            Expect.equal
                                                [ { name = "files", label = "Files", required = True } ]
                                                (Decode.fieldsForSchema question.schema)
                                        , \_ -> Expect.equal Decode.Approval approval.kind
                                        , \_ -> Expect.equal [] (Decode.fieldsForSchema approval.schema)
                                        ]
                                        ()

                                _ ->
                                    Expect.fail "the fixture holds two decisions"
            , test "a write records its author and its time; a conflict records the winner" <|
                \_ ->
                    let
                        accepted =
                            decode Decode.writeDecoder
                                "{\"recorded\":\"approval\",\"author\":\"ana\",\"time\":\"2026-11-22T04:00:00Z\",\"status\":\"passed\"}"

                        conflict =
                            decode Decode.writeDecoder
                                "{\"error\":\"someone decided first\",\"recorded\":{\"author\":\"bo\",\"time\":\"2026-11-22T03:00:00Z\"}}"

                        invalid =
                            decode Decode.writeDecoder "{\"error\":\"missing direction\"}"
                    in
                    Expect.all
                        [ \_ ->
                            case accepted of
                                Err err ->
                                    Expect.fail err

                                Ok written ->
                                    Expect.equal ( Just "ana", Just "2026-11-22T04:00:00Z", "" )
                                        ( written.author, written.time, written.message )
                        , \_ ->
                            case conflict of
                                Err err ->
                                    Expect.fail err

                                Ok written ->
                                    Expect.equal ( Just "bo", True )
                                        ( written.author, String.contains "decided first" written.message )
                        , \_ ->
                            case invalid of
                                Err err ->
                                    Expect.fail err

                                Ok written ->
                                    Expect.equal ( Nothing, "missing direction" ) ( written.author, written.message )
                        ]
                        ()
            , test "a step run names the proposal file and its text" <|
                \_ ->
                    case decode Decode.stepRunDetailDecoder Fixtures.stepRunProposalJson of
                        Err err ->
                            Expect.fail err

                        Ok detail ->
                            case detail.output of
                                Nothing ->
                                    Expect.fail "the step run names no output"

                                Just output ->
                                    Expect.all
                                        [ \_ -> Expect.equal True (String.contains "proposal.md" output)
                                        , \_ -> Expect.equal True (String.contains "A person at an approval gate" output)
                                        ]
                                        ()
            ]
        , describe "heartbeats"
            [ test "the console's list: four spaces, a held run, the digest" <|
                \_ ->
                    case decode Decode.orchestratorsDecoder Fixtures.orchestratorsJson of
                        Err err ->
                            Expect.fail err

                        Ok answer ->
                            case answer.cards of
                                [ none, studio, graphos, homelab ] ->
                                    Expect.all
                                        [ \_ -> Expect.equal (Just "953d51939388ce311bdca92ac1d12c86") answer.digest
                                        , \_ -> Expect.equal ( 0, Nothing ) ( answer.skipped, answer.firstError )
                                        , \_ ->
                                            Expect.equal ( ( "console", Nothing ), ( False, False ) )
                                                ( ( none.space, none.name ), ( none.supervised, none.live ) )
                                        , \_ -> Expect.equal ( Nothing, Nothing, Nothing ) ( none.heartbeat, none.holder, none.state )
                                        , \_ ->
                                            Expect.equal ( Just "studio", Just "/srv/studio", [ "devenv", "shell", "--" ] )
                                                ( studio.name, studio.directory, studio.wrapper )
                                        , \_ ->
                                            Expect.equal
                                                (Just { pid = 4242, host = "desk", since = "2026-11-30T09:30:00Z", controls = [ "stop" ] })
                                                studio.holder
                                        , \_ ->
                                            Expect.equal
                                                (Just { at = "2026-11-30T10:07:00Z", sequence = 7, held = 1, launched = 2, leftToPerson = 0, causes = [ "decided" ] })
                                                studio.heartbeat
                                        , \_ -> Expect.equal ( Just "live", Just 0, True ) ( studio.state, studio.restarts, studio.supervised )
                                        , \_ -> Expect.equal (Just "/state/console/orchestrators/studio.log") studio.log
                                        , \_ ->
                                            Expect.equal ( Just "mnemo-pinned", Just "console-pinned.yaml", Just 30 )
                                                ( graphos.program, graphos.config, graphos.intervalSeconds )
                                        , \_ -> Expect.equal ( Just "never_started", Nothing ) ( graphos.state, graphos.holder )
                                        , \_ ->
                                            Expect.equal ( Just "waiting", Just 2, Just "2026-11-30T10:01:00Z" )
                                                ( homelab.state, homelab.restarts, homelab.nextStart )
                                        , \_ ->
                                            Expect.equal ( Just { code = 2, at = "2026-11-30T09:59:00Z" }, Just "2026-11-30T09:58:00Z" )
                                                ( homelab.lastExit, homelab.lastStart )
                                        , \_ ->
                                            Expect.equal
                                                [ { run = "c0", workflow = "dev-x", space = "console", pid = Just 11, host = Just "desk", since = Just "2026-11-30T09:30:00Z", what = Just "start" }
                                                , { run = "c1", workflow = "dev-x", space = "console", pid = Just 10, host = Just "desk", since = Just "2026-11-30T10:00:00Z", what = Just "start" }
                                                , { run = "h1", workflow = "dev-x", space = "homelab", pid = Just 20, host = Just "desk", since = Just "2026-11-30T09:00:00Z", what = Just "start" }
                                                ]
                                                answer.processes
                                        ]
                                        ()

                                _ ->
                                    Expect.fail "the list is not the four items of the fixture"
            , test "the answer of a running console: a space with no entry, name null" <|
                \_ ->
                    case decode Decode.orchestratorsDecoder Fixtures.orchestratorsRealJson of
                        Err err ->
                            Expect.fail err

                        Ok answer ->
                            case answer.cards of
                                [ card ] ->
                                    Expect.all
                                        [ \_ -> Expect.equal ( "graphos-studio", Nothing, Nothing ) ( card.space, card.name, card.directory )
                                        , \_ -> Expect.equal ( False, False, [] ) ( card.supervised, card.live, card.wrapper )
                                        , \_ -> Expect.equal (Just 3397) (Maybe.map .sequence card.heartbeat)
                                        , \_ -> Expect.equal [] answer.processes
                                        ]
                                        ()

                                _ ->
                                    Expect.fail "the list is not one item"
            , test "the three cases: supervised, unsupervised live, unsupervised dead" <|
                \_ ->
                    case decode Decode.orchestratorsDecoder Fixtures.orchestratorsThreeCasesJson of
                        Err err ->
                            Expect.fail err

                        Ok answer ->
                            Expect.equal
                                [ ( Just "studio", True, True ), ( Nothing, False, True ), ( Nothing, False, False ) ]
                                (List.map (\card -> ( card.name, card.supervised, card.live )) answer.cards)
            , test "one item that does not decode is counted and the others are kept" <|
                \_ ->
                    case decode Decode.orchestratorsDecoder Fixtures.orchestratorsOneBadItemJson of
                        Err err ->
                            Expect.fail err

                        Ok answer ->
                            Expect.all
                                [ \_ -> Expect.equal 3 (List.length answer.cards)
                                , \_ -> Expect.equal 1 answer.skipped
                                , \_ -> Expect.equal (Just True) (Maybe.map (String.contains "name") answer.firstError)
                                ]
                                ()
            , test "an answer with no orchestrator decodes empty" <|
                \_ ->
                    case decode Decode.orchestratorsDecoder "{\"digest\":\"x\",\"orchestrators\":[],\"processes\":[]}" of
                        Err err ->
                            Expect.fail err

                        Ok answer ->
                            Expect.equal ( ( Just "x", [] ), ( [], 0 ) ) ( ( answer.digest, answer.cards ), ( answer.processes, answer.skipped ) )
            , test "a renamed field of an item is an item that could not be read" <|
                \_ ->
                    let
                        renamed =
                            String.replace "\"live\"" "\"alive\"" Fixtures.orchestratorsJson
                    in
                    case decode Decode.orchestratorsDecoder renamed of
                        Err _ ->
                            Expect.fail "the whole answer failed"

                        Ok answer ->
                            Expect.equal ( [], 4 ) ( answer.cards, answer.skipped )
            , test "start's answer is the item the console now holds" <|
                \_ ->
                    case decode Decode.writeOutcomeDecoder Fixtures.writeStartJson of
                        Err err ->
                            Expect.fail err

                        Ok (Decode.Recorded card recorded) ->
                            Expect.all
                                [ \_ -> Expect.equal ( Just "homelab", Just "starting", Just 3 ) ( card.name, card.state, card.restarts )
                                , \_ -> Expect.equal "Recorded: homelab is starting" recorded
                                ]
                                ()

                        Ok (Decode.Refused decision) ->
                            Expect.fail ("the 200 answer was read as a refusal: " ++ decision)
            , test "stop's answer is the item, still live until its orchestrator exits" <|
                \_ ->
                    case decode Decode.writeOutcomeDecoder Fixtures.writeStopJson of
                        Err err ->
                            Expect.fail err

                        Ok (Decode.Recorded card _) ->
                            Expect.equal ( True, Just "ana", Just [ "stop", "beat" ] )
                                ( card.live, card.stoppedBy, Maybe.map .controls card.holder )

                        Ok (Decode.Refused decision) ->
                            Expect.fail ("the 200 answer was read as a refusal: " ++ decision)
            , test "a refused beat carries the console's reason" <|
                \_ ->
                    case decode Decode.writeOutcomeDecoder Fixtures.writeBeatRefusedJson of
                        Err err ->
                            Expect.fail err

                        Ok (Decode.Refused decision) ->
                            Expect.equal "the orchestrator of graphos-studio does not answer beat (its controls: stop)" decision

                        Ok (Decode.Recorded _ recorded) ->
                            Expect.fail ("a refusal was read as a record: " ++ recorded)
            , test "a refusal with only an error text carries it" <|
                \_ ->
                    case decode Decode.writeOutcomeDecoder "{\"error\":\"forbidden: a CSRF token bound to the session is required\"}" of
                        Ok (Decode.Refused decision) ->
                            Expect.equal "forbidden: a CSRF token bound to the session is required" decision

                        _ ->
                            Expect.fail "the refusal was not read"
            , test "a renamed field of a write answer fails the decoder" <|
                \_ ->
                    case decode Decode.writeOutcomeDecoder (String.replace "\"supervised\"" "\"entry\"" Fixtures.writeStartJson) of
                        Err _ ->
                            Expect.pass

                        Ok _ ->
                            Expect.fail "a renamed supervised field still decoded"
            ]
        , describe "proposal"
            [ test "a full proposal decodes to its summary, why, what changes and nested fields" <|
                \_ ->
                    case decode Decode.proposalDecoder Fixtures.proposalJson of
                        Err err ->
                            Expect.fail err

                        Ok proposal ->
                            Expect.all
                                [ \_ -> Expect.equal "Adds the proposal route" proposal.summary
                                , \_ ->
                                    Expect.equal
                                        "A person at an approval gate cannot see what a run proposes without opening files."
                                        proposal.why
                                , \_ -> Expect.equal 2 (List.length proposal.whatChanges)
                                , \_ -> Expect.equal [ "fixture-summary" ] proposal.newCapabilities
                                , \_ -> Expect.equal [] proposal.modifiedCapabilities
                                , \_ -> Expect.equal 2 proposal.tasksDone
                                , \_ -> Expect.equal 3 proposal.tasksOpen
                                , \_ -> Expect.equal "openspec/changes/fixture-change/proposal.md" proposal.sourcePath
                                ]
                                ()
            , test "a body missing the summary does not decode" <|
                \_ ->
                    let
                        missingSummary =
                            String.replace "\"summary\":\"Adds the proposal route\"," "" Fixtures.proposalJson
                    in
                    case decode Decode.proposalDecoder missingSummary of
                        Err _ ->
                            Expect.pass

                        Ok _ ->
                            Expect.fail "a body missing the summary still decoded"
            , test "a body missing the changes does not decode" <|
                \_ ->
                    let
                        missingChanges =
                            String.replace "\"what_changes\"" "\"what_changz\"" Fixtures.proposalJson
                    in
                    case decode Decode.proposalDecoder missingChanges of
                        Err _ ->
                            Expect.pass

                        Ok _ ->
                            Expect.fail "a body missing the changes still decoded"
            , test "a renamed field of the proposal fails the decoder" <|
                \_ ->
                    let
                        renamed =
                            String.replace "\"summary\"" "\"summzary\"" Fixtures.proposalJson
                    in
                    case decode Decode.proposalDecoder renamed of
                        Err _ ->
                            Expect.pass

                        Ok _ ->
                            Expect.fail "a renamed summary field still decoded"
            ]
        , describe "deliveries"
            [ test "the emitted list: SOL-1 at lc with w3 given, SOL-2 at wt with w3 pending" <|
                \_ ->
                    case decode Decode.deliveriesDecoder Fixtures.deliveriesJson of
                        Err err ->
                            Expect.fail err

                        Ok answer ->
                            case answer.deliveries of
                                [ first, second ] ->
                                    Expect.all
                                        [ \_ -> Expect.equal (Just "0be9a3eb200d8d9fe873e2b46ce237c4") answer.digest
                                        , \_ -> Expect.equal "SOL-1" first.workflow
                                        , \_ -> Expect.equal Nothing first.linear
                                        , \_ -> Expect.equal (Just "lc") first.current
                                        , \_ -> Expect.equal Nothing first.model
                                        , \_ -> Expect.equal ( 2, 4 ) ( first.done, first.total )
                                        , \_ -> Expect.equal [] first.prs
                                        , \_ -> Expect.equal [] first.blockers
                                        , \_ ->
                                            Expect.equal
                                                [ { id = "w3"
                                                  , label = "W.3. Approbation"
                                                  , gates = "wt"
                                                  , given = Just { by = "ana", at = "2026-12-01T10:00:02Z" }
                                                  , reached = False
                                                  }
                                                ]
                                                first.approvals
                                        , \_ -> Expect.equal "SOL-2" second.workflow
                                        , \_ -> Expect.equal (Just "wt") second.current
                                        , \_ -> Expect.equal ( 1, 4 ) ( second.done, second.total )
                                        , \_ -> Expect.equal Nothing (List.head second.approvals |> Maybe.andThen .given)
                                        , \_ -> Expect.equal (Just "wt") (List.head second.approvals |> Maybe.map .gates)
                                        , \_ ->
                                            Expect.equal
                                                [ "W.3. Approbation is not given: from step wt on, a person approves first with `mnemo delivery approve SOL-2 w3 --by <name>`" ]
                                                second.blockers
                                        ]
                                        ()

                                _ ->
                                    Expect.fail "the fixture does not hold two deliveries"
            , test "the scenario list: the four deliveries and the approval each declares" <|
                \_ ->
                    case decode Decode.deliveriesDecoder Scenarios.deliveriesScenarioJson of
                        Err err ->
                            Expect.fail err

                        Ok answer ->
                            case answer.deliveries of
                                [ first, second, third, fourth ] ->
                                    Expect.all
                                        [ \_ -> Expect.equal "SOL-2062" first.workflow
                                        , \_ -> Expect.equal (Just "s10") first.current
                                        , \_ -> Expect.equal (Just "human") first.model
                                        , \_ -> Expect.equal ( 10, 14 ) ( first.done, first.total )
                                        , \_ -> Expect.equal [ "org/repo#98 OPEN" ] first.prs
                                        , \_ -> Expect.equal (Just { by = "Jeremie", at = "2026-12-01T10:07:23Z" }) (List.head first.approvals |> Maybe.andThen .given)
                                        , \_ -> Expect.equal "SOL-2" second.workflow
                                        , \_ -> Expect.equal Nothing (List.head second.approvals |> Maybe.andThen .given)
                                        , \_ -> Expect.equal [ "the pull request #14 has a failed check" ] second.blockers
                                        , \_ -> Expect.equal Nothing third.linear
                                        , \_ -> Expect.equal Nothing fourth.current
                                        ]
                                        ()

                                _ ->
                                    Expect.fail "the scenario does not hold four deliveries"
            , test "the emitted board: SOL-1 at lc, the g_x gate, w3 given by ana at 10:00:02" <|
                \_ ->
                    case decode Decode.boardDecoder Fixtures.deliveryJson of
                        Err err ->
                            Expect.fail err

                        Ok board ->
                            let
                                currentStep =
                                    List.filter .current board.steps |> List.head

                                gates =
                                    List.filter .gate board.steps
                            in
                            Expect.all
                                [ \_ -> Expect.equal "SOL-1" board.workflow
                                , \_ -> Expect.equal (Just "lc") board.current
                                , \_ -> Expect.equal [] board.blockers
                                , \_ -> Expect.equal (Just "e95e00375f0b8dff1e08b688c79dc080") board.digest
                                , \_ -> Expect.equal [ "s0", "wt", "lc", "s6", "g_x" ] (List.map .id board.steps)
                                , \_ -> Expect.equal [ "done", "done", "current", "todo", "confirm" ] (List.map .state board.steps)
                                , \_ -> Expect.equal (Just "lc") (Maybe.map .id currentStep)
                                , \_ -> Expect.equal (Just "2. Linear comment") (Maybe.map .title currentStep)
                                , \_ -> Expect.equal [ "g_x" ] (List.map .id gates)
                                , \_ ->
                                    Expect.equal
                                        (Just { by = "ana", at = "2026-12-01T10:00:02Z" })
                                        (board.approvals |> List.head |> Maybe.andThen .given)
                                , \_ -> Expect.equal (Just True) (board.approvals |> List.head |> Maybe.map .reached)
                                , \_ -> Expect.equal (Just "wt") (board.approvals |> List.head |> Maybe.map .gates)
                                , \_ ->
                                    Expect.equal
                                        [ { step = "wt", kind = "record", summary = "recorded wt", by = Just "walker", at = "2026-12-01T10:00:03Z", evidence = [], pr = Nothing }
                                        , { step = "wt", kind = "approve", summary = "w3", by = Just "ana", at = "2026-12-01T10:00:02Z", evidence = [ "W.3. Approbation" ], pr = Nothing }
                                        , { step = "s0", kind = "record", summary = "recorded s0", by = Just "walker", at = "2026-12-01T10:00:01Z", evidence = [], pr = Nothing }
                                        ]
                                        board.events
                                ]
                                ()
            , test "the scenario board: s10 current and human, w3 given by Jeremie at 10:07" <|
                \_ ->
                    case decode Decode.boardDecoder Scenarios.deliveryHumanStepJson of
                        Err err ->
                            Expect.fail err

                        Ok board ->
                            let
                                currentStep =
                                    List.filter .current board.steps |> List.head
                            in
                            Expect.all
                                [ \_ -> Expect.equal (Just "s10") board.current
                                , \_ -> Expect.equal 14 (List.length board.steps)
                                , \_ -> Expect.equal (Just "s10") (Maybe.map .id currentStep)
                                , \_ -> Expect.equal (Just "waiting") (Maybe.map .state currentStep)
                                , \_ ->
                                    Expect.equal
                                        (Just { by = "Jeremie", at = "2026-12-01T10:07:23Z" })
                                        (board.approvals |> List.head |> Maybe.andThen .given)
                                , \_ -> Expect.equal (Just True) (board.approvals |> List.head |> Maybe.map .reached)
                                , \_ -> Expect.equal (Just "s10") (board.approvals |> List.head |> Maybe.map .gates)
                                , \_ -> Expect.equal 1 (List.length board.events)
                                ]
                                ()
            , test "the board of a 200: w3 given by ana" <|
                \_ ->
                    case decode Decode.boardDecoder Fixtures.deliveryApproveJson of
                        Err err ->
                            Expect.fail err

                        Ok board ->
                            Expect.all
                                [ \_ -> Expect.equal "SOL-2" board.workflow
                                , \_ -> Expect.equal (Just "wt") board.current
                                , \_ ->
                                    Expect.equal
                                        (Just { by = "ana", at = "2026-12-01T10:12:00Z" })
                                        (board.approvals |> List.head |> Maybe.andThen .given)
                                , \_ -> Expect.equal (Just True) (board.approvals |> List.head |> Maybe.map .reached)
                                , \_ -> Expect.equal [ "approve", "record" ] (List.map .kind board.events)
                                , \_ -> Expect.equal (Just "ec3b86d263aa17f3619b7af3061dd378") board.digest
                                ]
                                ()
            , test "a 409 names who gave it first and when" <|
                \_ ->
                    let
                        refusal =
                            Decode.approvalRefusalFrom 409 Fixtures.deliveryApproveGivenJson
                    in
                    Expect.all
                        [ \_ -> Expect.equal 409 refusal.status
                        , \_ -> Expect.equal (Just { by = "ana", at = "2026-12-01T10:00:02Z" }) refusal.given
                        , \_ -> Expect.equal True (String.contains "already given" refusal.message)
                        , \_ ->
                            Expect.equal
                                "the approval w3 is already given by ana at 2026-12-01T10:00:02Z; nothing was written"
                                refusal.message
                        ]
                        ()
            , test "a 404 names the declared approvals" <|
                \_ ->
                    let
                        refusal =
                            Decode.approvalRefusalFrom 404 Fixtures.deliveryApproveUnknownJson
                    in
                    Expect.all
                        [ \_ -> Expect.equal 404 refusal.status
                        , \_ -> Expect.equal [ "w3" ] refusal.declared
                        , \_ -> Expect.equal Nothing refusal.given
                        , \_ ->
                            Expect.equal
                                "the approval lc is not declared in the catalogue (declared: w3)"
                                refusal.message
                        ]
                        ()
            , test "a renamed field of a delivery fails the decoder" <|
                \_ ->
                    let
                        renamed =
                            String.replace "\"workflow\"" "\"workflow_name\"" Fixtures.deliveriesJson
                    in
                    case decode Decode.deliveriesDecoder renamed of
                        Err _ ->
                            Expect.pass

                        Ok _ ->
                            Expect.fail "a renamed workflow field still decoded"
            ]
        , describe "a grant of a step run (mnemo-node-view)"
            [ test "a grant with a note decodes its author, its time and its note" <|
                \_ ->
                    case decode Decode.grantDecoder """{"by":"ana","at":"2026-12-01T10:00:00Z","note":"split the page in two"}""" of
                        Ok grant ->
                            Expect.equal grant { by = "ana", at = "2026-12-01T10:00:00Z", note = Just "split the page in two" }

                        Err err ->
                            Expect.fail err
            , test "a grant without a note decodes to Nothing" <|
                \_ ->
                    case decode Decode.grantDecoder """{"by":"ana","at":"2026-12-01T10:00:00Z","note":null}""" of
                        Ok grant ->
                            Expect.equal grant.note Nothing

                        Err err ->
                            Expect.fail err
            , test "a step run of console API v3 with no failed check and no changes decodes as none" <|
                \_ ->
                    case decode Decode.stepRunDetailDecoder Fixtures.consoleTraceStepRunJson of
                        Ok detail ->
                            Expect.equal ( detail.evidenceChecks, detail.changes ) ( [], Nothing )

                        Err err ->
                            Expect.fail err
            , test "evidence_checks: name, class and hint, a bare name, and none when absent" <|
                \_ ->
                    let
                        names json =
                            decode Decode.stepRunDetailDecoder json |> Result.map .evidenceChecks
                    in
                    Expect.equal
                        [ Ok [ { check = "git_ref_exists", class = Just "transient", hint = Just "fetch" } ]
                        , Ok [ { check = "tree-committed", class = Nothing, hint = Nothing } ]
                        , Ok []
                        ]
                        [ names (withExtra "\"evidence_checks\":[{\"check\":\"git_ref_exists\",\"class\":\"transient\",\"hint\":\"fetch\"}]")
                        , names (withExtra "\"evidence_checks\":[\"tree-committed\"]")
                        , names (withExtra "\"reason\":null")
                        ]
            , test "changes: known paths and total, unknown with its reason, null, and a missing total" <|
                \_ ->
                    let
                        changes json =
                            decode Decode.stepRunDetailDecoder json |> Result.map .changes
                    in
                    Expect.equal
                        [ Ok (Just (Decode.ChangesKnown { paths = [ "a", "b" ], total = 7 }))
                        , Ok (Just (Decode.ChangesUnknown "no git"))
                        , Ok Nothing
                        , Ok (Just (Decode.ChangesKnown { paths = [ "a" ], total = 1 }))
                        ]
                        [ changes (withExtra "\"changes\":{\"known\":true,\"total\":7,\"paths\":[\"a\",\"b\"]}")
                        , changes (withExtra "\"changes\":{\"known\":false,\"reason\":\"no git\"}")
                        , changes (withExtra "\"changes\":null")
                        , changes (withExtra "\"changes\":{\"known\":true,\"paths\":[\"a\"]}")
                        ]
            , test "a step run with no grants lists none" <|
                \_ ->
                    case decode Decode.stepRunDetailDecoder Fixtures.stepRunJson of
                        Ok detail ->
                            Expect.equal detail.grants []

                        Err err ->
                            Expect.fail err
            ]
        , describe "the trace of a step run (mnemo-node-view)"
            [ test "two calls in mode content: messages, response, reasoning and tool output" <|
                \_ ->
                    case decode Decode.traceDecoder Fixtures.stepRunTraceJson of
                        Ok value ->
                            Expect.all
                                [ \_ -> Expect.equal value.mode (Just "content")
                                , \_ -> Expect.equal value.unavailable Nothing
                                , \_ -> Expect.equal (List.length value.calls) 2
                                , \_ -> Expect.equal (List.map .index value.calls) [ 1, 2 ]
                                , \_ ->
                                    Expect.equal
                                        (List.map .role (Maybe.withDefault [] (List.head value.calls |> Maybe.map .messages)))
                                        [ "system", "user" ]
                                , \_ ->
                                    Expect.equal
                                        (List.head value.calls |> Maybe.andThen .response)
                                        (Just "{\"content\":\"Let me look.\"}")
                                , \_ ->
                                    Expect.equal
                                        (List.head value.calls
                                            |> Maybe.andThen (List.head << .toolCalls)
                                            |> Maybe.map .name
                                        )
                                        (Just "read_file")
                                , \_ ->
                                    Expect.equal
                                        (List.head value.calls
                                            |> Maybe.andThen (List.head << .toolCalls)
                                            |> Maybe.andThen .output
                                        )
                                        (Just "ok")
                                , \_ ->
                                    Expect.equal
                                        (value.calls
                                            |> List.drop 1
                                            |> List.head
                                            |> Maybe.andThen .reasoning
                                        )
                                        (Just "The tool returned the file.")
                                ]
                                ()

                        Err err ->
                            Expect.fail err
            , test "a mode without content: no call and the console's reason" <|
                \_ ->
                    case decode Decode.traceDecoder Fixtures.stepRunTraceSizesJson of
                        Ok value ->
                            Expect.all
                                [ \_ -> Expect.equal value.mode (Just "sizes")
                                , \_ -> Expect.equal value.calls []
                                , \_ -> Expect.equal (value.unavailable /= Nothing) True
                                ]
                                ()

                        Err err ->
                            Expect.fail err
            , test "a trace with no call decodes to an empty list" <|
                \_ ->
                    case decode Decode.traceDecoder """{"key":"steprun|x","calls":[]}""" of
                        Ok value ->
                            Expect.all
                                [ \_ -> Expect.equal value.calls []
                                , \_ -> Expect.equal value.mode Nothing
                                , \_ -> Expect.equal value.unavailable Nothing
                                ]
                                ()

                        Err err ->
                            Expect.fail err
            , test "a renamed key field fails the decoder" <|
                \_ ->
                    let
                        renamed =
                            String.replace "\"key\"" "\"trace_key\"" Fixtures.stepRunTraceJson
                    in
                    case decode Decode.traceDecoder renamed of
                        Err _ ->
                            Expect.pass

                        Ok _ ->
                            Expect.fail "a renamed key field still decoded"
            ]
        ]


withExtra : String -> String
withExtra field =
    "{\"key\":\"k\",\"status\":\"failed\",\"attempt\":1," ++ field ++ "}"
