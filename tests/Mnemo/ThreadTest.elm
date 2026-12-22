module Mnemo.ThreadTest exposing (suite)

{-| The thread's pure rules (`mnemo-new-proposal`, design decisions 4 and 5):
the order of the steps, the gate each waiting step holds, and the brainstorm
and proposal texts a step output names.
-}

import Dict
import Expect
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.Decode as Decode exposing (Decision, Step, StepRunDetail)
import Mnemo.Fixtures as Fixtures
import Mnemo.Thread as Thread
import Test exposing (Test, describe, test)


step : String -> String -> Step
step id status =
    { id = id
    , status = status
    , reason = Nothing
    , stepRuns = []
    , gate = Nothing
    }


inbox : List Decision
inbox =
    D.decodeString Decode.inboxDecoder Fixtures.inboxJson
        |> Result.withDefault []


proposalStepRun : StepRunDetail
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
            , log = Nothing
            , traceId = Nothing
            , spanId = Nothing
            , grafanaUrl = Nothing
            , logPruned = False
            , evidenceChecks = []
            , changes = Nothing
            , grants = []
            }


suite : Test
suite =
    describe "Mnemo.Thread"
        [ describe "stepsOf"
            [ test "the steps keep the workflow's order and their statuses" <|
                \_ ->
                    Thread.stepsOf
                        [ step "pinned" "passed", step "brainstorm" "running", step "direction" "pending" ]
                        []
                        |> List.map (\item -> ( item.id, item.status ))
                        |> Expect.equal
                            [ ( "pinned", "passed" )
                            , ( "brainstorm", "running" )
                            , ( "direction", "pending" )
                            ]
            , test "a step with a waiting status is marked as waiting, with a text and not a colour" <|
                \_ ->
                    Thread.stepsOf [ step "direction" "waiting" ] []
                        |> List.map .waiting
                        |> Expect.equal [ True ]
            , test "the question of the gate is joined to the step it names" <|
                \_ ->
                    Thread.stepsOf [ step "ask" "waiting" ] (Thread.inboxFor "run|poc|waiting-1" inbox)
                        |> List.head
                        |> Maybe.andThen .decision
                        |> Maybe.map .prompt
                        |> Expect.equal (Just "Which files hold the rules?")
            , test "an approval names its step too" <|
                \_ ->
                    Thread.stepsOf [ step "gate" "waiting" ] (Thread.inboxFor "run|poc|waiting-1" inbox)
                        |> List.head
                        |> Maybe.andThen .decision
                        |> Maybe.map .kind
                        |> Expect.equal (Just Decode.Approval)
            , test "an inbox item of another run is not joined" <|
                \_ ->
                    Thread.stepsOf [ step "ask" "waiting" ] (Thread.inboxFor "run|poc|other" inbox)
                        |> List.head
                        |> Maybe.andThen .decision
                        |> Expect.equal Nothing
            ]
        , describe "texts"
            [ test "the proposal output names the file and the thread shows its text" <|
                \_ ->
                    let
                        found =
                            Thread.texts (Dict.fromList [ ( proposalStepRun.key, proposalStepRun ) ])
                    in
                    Expect.equal
                        (Just
                            { path = "openspec/changes/fixture-change/proposal.md"
                            , body = "A person at an approval gate cannot see what a run proposes."
                            }
                        )
                        found.proposal
            , test "until an output names the brainstorm, it is not written yet" <|
                \_ ->
                    Thread.texts (Dict.fromList [ ( proposalStepRun.key, proposalStepRun ) ])
                        |> .brainstorm
                        |> Expect.equal Nothing
            , test "no step run means neither text is written yet" <|
                \_ ->
                    Thread.texts Dict.empty
                        |> Thread.paths
                        |> Expect.equal []
            ]
        , test "the thread never cancels, resumes or retries a run" <|
            \_ ->
                Expect.equal
                    [ "POST /inbox/<step-run>/answer", "POST /inbox/<step-run>/approve" ]
                    Thread.requests
        , describe "the answer form"
            [ test "a question draws its form from its answer schema" <|
                \_ ->
                    case Thread.decisionFor "steprun|poc|waiting-1/ask/-/1" inbox of
                        Nothing ->
                            Expect.fail "the fixture holds the question"

                        Just decision ->
                            Thread.answerFields decision
                                |> List.map (\field -> ( field.name, field.required ))
                                |> Expect.equal [ ( "files", True ) ]
            , test "an approval draws no answer field" <|
                \_ ->
                    case Thread.decisionFor "steprun|poc|waiting-1/gate/-/1" inbox of
                        Nothing ->
                            Expect.fail "the fixture holds the approval"

                        Just decision ->
                            Expect.equal [] (Thread.answerFields decision)
            , test "the answer pairs follow the form and carry the typed value" <|
                \_ ->
                    case Thread.decisionFor "steprun|poc|waiting-1/ask/-/1" inbox of
                        Nothing ->
                            Expect.fail "the fixture holds the question"

                        Just decision ->
                            Thread.answerPairs
                                (Thread.answerFields decision)
                                (Dict.fromList [ ( "files", "rules.md" ) ])
                                |> Expect.equal [ ( "files", "rules.md" ) ]
            , test "a required field that is empty leaves the answer not ready" <|
                \_ ->
                    case Thread.decisionFor "steprun|poc|waiting-1/ask/-/1" inbox of
                        Nothing ->
                            Expect.fail "the fixture holds the question"

                        Just decision ->
                            Expect.all
                                [ \_ -> Expect.equal False (Thread.fieldsReady (Thread.answerFields decision) Dict.empty)
                                , \_ ->
                                    Expect.equal True
                                        (Thread.fieldsReady
                                            (Thread.answerFields decision)
                                            (Dict.fromList [ ( "files", "rules.md" ) ])
                                        )
                                ]
                                ()
            , test "the answer posts to the console's own inbox route" <|
                \_ ->
                    Expect.all
                        [ \_ -> Expect.equal "/inbox/abc/answer" (Api.answerRoute "abc")
                        , \_ -> Expect.equal "/inbox/abc/approve" (Api.approveRoute "abc")
                        ]
                        ()
            , test "the answer body carries the form's fields and the by" <|
                \_ ->
                    Expect.equal
                        "direction=left&by=ana"
                        (Api.answerBody { answer = [ ( "direction", "left" ) ], by = "ana" })
            , test "the approve body carries only the by" <|
                \_ ->
                    Expect.equal "by=ana" (Api.approveBody { by = "ana" })
            ]
        ]
