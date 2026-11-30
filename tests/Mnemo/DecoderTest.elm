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
        , describe "heartbeats"
            [ test "the orchestrator list: one live and one dead on two spaces" <|
                \_ ->
                    case decode Decode.orchestratorsDecoder Fixtures.orchestratorsLiveAndDeadJson of
                        Err err ->
                            Expect.fail err

                        Ok answer ->
                            case answer.cards of
                                [ live, dead ] ->
                                    Expect.all
                                        [ \_ -> Expect.equal (Just "a1b2c3d4") answer.digest
                                        , \_ -> Expect.equal ( "console", "console" ) ( live.name, live.space )
                                        , \_ ->
                                            Expect.equal
                                                ( "/home/console/workspace/console", True )
                                                ( live.directory, live.live )
                                        , \_ ->
                                            Expect.equal
                                                ( Just 4242, Just "console.local", Just "2026-11-26T22:25:08Z" )
                                                ( live.pid, live.host, live.lastHeartbeat )
                                        , \_ -> Expect.equal ( Just 3, Just 2 ) ( live.sequence, live.held )
                                        , \_ -> Expect.equal ( Just 1, Just 4 ) ( live.launched, live.leftToPerson )
                                        , \_ -> Expect.equal [ "decided", "granted" ] live.causes
                                        , \_ -> Expect.equal ( Just 0, Nothing ) ( live.restarts, live.lastExit )
                                        , \_ -> Expect.equal (Just "/xdg-state/mnemo/orchestrator/console/console.log") live.log
                                        , \_ -> Expect.equal [ "dev-plan", "release" ] live.workflows
                                        , \_ -> Expect.equal { start = False, stop = True, beat = True } live.controls
                                        , \_ ->
                                            Expect.equal
                                                [ { run = "run|console|r1"
                                                  , workflow = "dev-plan"
                                                  , space = "console"
                                                  , pid = Just 4300
                                                  , host = Just "console.local"
                                                  , since = "2026-11-26T22:20:00Z"
                                                  , what = "the cause decided moves it"
                                                  }
                                                , { run = "run|graphos-studio|r2"
                                                  , workflow = "build"
                                                  , space = "graphos-studio"
                                                  , pid = Just 4301
                                                  , host = Just "console.local"
                                                  , since = "2026-11-26T22:10:00Z"
                                                  , what = "the next heartbeat launches it"
                                                  }
                                                ]
                                                live.holding
                                        , \_ -> Expect.equal ( "graphos-studio", "graphos-studio" ) ( dead.name, dead.space )
                                        , \_ -> Expect.equal ( False, Just "2026-11-26T10:00:00Z" ) ( dead.live, dead.lastHeartbeat )
                                        , \_ -> Expect.equal (Just "2026-11-26T21:00:00Z") dead.lastExit
                                        ]
                                        ()
                                _ ->
                                    Expect.fail "the list is not one live and one dead orchestrator"
            , test "an orchestrator list with no orchestrator decodes empty" <|
                \_ ->
                    case decode Decode.orchestratorsDecoder Fixtures.orchestratorsNoneConfiguredJson of
                        Err err ->
                            Expect.fail err

                        Ok answer ->
                            Expect.equal ( Just "00000000", [] ) ( answer.digest, answer.cards )
            , test "a renamed field of a card fails the decoder" <|
                \_ ->
                    let
                        renamed =
                            String.replace "\"live\"" "\"alive\"" Fixtures.orchestratorsLiveAndDeadJson
                    in
                    case decode Decode.orchestratorsDecoder renamed of
                        Err _ ->
                            Expect.pass

                        Ok _ ->
                            Expect.fail "a renamed live field still decoded"
            , test "start's answer records the live orchestrator" <|
                \_ ->
                    case decode Decode.writeOutcomeDecoder Fixtures.writeStartSuccessJson of
                        Err err ->
                            Expect.fail err

                        Ok outcome ->
                            case outcome of
                                Decode.Recorded card recorded ->
                                    Expect.all
                                        [ \_ -> Expect.equal "graphos-studio" card.name
                                        , \_ -> Expect.equal True card.live
                                        , \_ -> Expect.equal "The graphos-studio orchestrator is now live" recorded
                                        ]
                                        ()

                                Decode.Refused decision ->
                                    Expect.fail ("the 200 answer was read as a refusal: " ++ decision)
            , test "stop's answer records the stopped orchestrator" <|
                \_ ->
                    case decode Decode.writeOutcomeDecoder Fixtures.writeStopSuccessJson of
                        Err err ->
                            Expect.fail err

                        Ok outcome ->
                            case outcome of
                                Decode.Recorded card recorded ->
                                    Expect.all
                                        [ \_ -> Expect.equal False card.live
                                        , \_ -> Expect.equal "The console orchestrator is stopped" recorded
                                        ]
                                        ()

                                Decode.Refused decision ->
                                    Expect.fail ("the 200 answer was read as a refusal: " ++ decision)
            , test "beat's answer records the refreshed heartbeat" <|
                \_ ->
                    case decode Decode.writeOutcomeDecoder Fixtures.writeBeatSuccessJson of
                        Err err ->
                            Expect.fail err

                        Ok outcome ->
                            case outcome of
                                Decode.Recorded card recorded ->
                                    Expect.all
                                        [ \_ -> Expect.equal (Just "2026-11-26T22:27:08Z") card.lastHeartbeat
                                        , \_ -> Expect.equal (Just 4) card.sequence
                                        , \_ -> Expect.equal "A beat is recorded for the console orchestrator" recorded
                                        ]
                                        ()

                                Decode.Refused decision ->
                                    Expect.fail ("the 200 answer was read as a refusal: " ++ decision)
            , test "a 401, 403, 409 and 422 answer carries the console's decision" <|
                \_ ->
                    let
                        decisions =
                            [ ( Fixtures.writeUnauthorizedJson, "the session expired" )
                            , ( Fixtures.writeForbiddenJson, "the console refuses to stop this orchestrator" )
                            , ( Fixtures.writeConflictJson, "the orchestrator is already running" )
                            , ( Fixtures.writeUnprocessableJson, "there is no run to start on this orchestrator" )
                            ]
                    in
                    decisions
                        |> List.map
                            (\( raw, expected ) ->
                                case decode Decode.writeOutcomeDecoder raw of
                                    Err err ->
                                        Expect.fail err

                                    Ok outcome ->
                                        case outcome of
                                            Decode.Refused decision ->
                                                Expect.equal expected decision

                                            Decode.Recorded _ recorded ->
                                                Expect.fail ("a refusal was read as a record: " ++ recorded)
                            )
                        |> (\expectations -> Expect.all (List.map (\expectation _ -> expectation) expectations) ())
            , test "a renamed field of a write answer fails the decoder" <|
                \_ ->
                    let
                        renamed =
                            String.replace "\"recorded\"" "\"said\"" Fixtures.writeStartSuccessJson
                    in
                    case decode Decode.writeOutcomeDecoder renamed of
                        Err _ ->
                            Expect.pass

                        Ok _ ->
                            Expect.fail "a renamed recorded field still decoded"
            ]
        ]
