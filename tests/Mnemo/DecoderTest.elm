module Mnemo.DecoderTest exposing (suite)

{-| The console API decoders against the copied fixtures. A renamed field must
fail the decoder, not silently become a default.
-}

import Expect
import Json.Decode as D
import Mnemo.Decode as Decode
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
                            }
                            session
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
        ]
