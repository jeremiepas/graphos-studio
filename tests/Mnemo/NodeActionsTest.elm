module Mnemo.NodeActionsTest exposing (suite)

{-| `mnemo-node-view` task 4.1: the table of the rail. Every run status, every
step status, a waiting approval, a waiting question, a recorded decision and an
unknown status. The rule is pure, so these tests read its list directly.
-}

import Expect
import Json.Decode as D
import Mnemo.Decode as Decode
import Mnemo.Fixtures as Fixtures
import Mnemo.NodeActions as NodeActions exposing (Action(..))
import Set
import Test exposing (Test, describe, test)


runWith : String -> Decode.Run
runWith status =
    { key = "run|poc|w"
    , workflow = "w"
    , status = status
    , started = "2026-12-01T10:00:00Z"
    , ended = Nothing
    , stepRuns = 1
    , waiting = 0
    , tokens = Nothing
    , params = Nothing
    , stoppedBy = Nothing
    , held = False
    }


stepWith : String -> List Decode.StepRun -> Decode.Step
stepWith status stepRuns =
    { id = "b"
    , status = status
    , reason = Nothing
    , stepRuns = stepRuns
    , gate = Nothing
    }


stepRunWith : String -> String -> Decode.StepRun
stepRunWith key status =
    { key = key
    , item = Nothing
    , attempt = 1
    , status = status
    , reason = Nothing
    , started = "2026-12-01T10:00:00Z"
    , ended = Nothing
    }


decisionOf : Decode.DecisionKind -> String -> String -> Decode.Decision -> Decode.Decision
decisionOf kind step run item =
    { item | kind = kind, step = step, run = run }


inbox : List Decode.Decision
inbox =
    D.decodeString Decode.inboxDecoder Fixtures.inboxJson
        |> Result.withDefault []


oneDecision : Decode.DecisionKind -> String -> String -> List Decode.Decision
oneDecision kind step run =
    List.map (decisionOf kind step run) (List.take 1 inbox)


actions : String -> String -> List Decode.StepRun -> List Decode.Decision -> List Action
actions runStatus stepStatus stepRuns decisions =
    NodeActions.actionsFor
        (runWith runStatus)
        (stepWith stepStatus stepRuns)
        stepRuns
        decisions
        Set.empty


noRuns : List Decode.StepRun
noRuns =
    []


passedRun : List Decode.StepRun
passedRun =
    [ stepRunWith "steprun|poc|w/b/-/1" "passed" ]


failedRun : List Decode.StepRun
failedRun =
    [ stepRunWith "steprun|poc|w/b/-/1" "failed" ]


suite : Test
suite =
    describe "mnemo-node-view: the actions of a node"
        [ describe "the six scenarios"
            [ test "a running node offers Stop and Debug" <|
                \_ ->
                    Expect.equal [ Stop, Debug ]
                        (actions "running" "running" [ stepRunWith "steprun|poc|w/b/-/1" "running" ] [])
            , test "a failed node of a failed run offers Rerun, Retry, Negotiate and Debug" <|
                \_ ->
                    Expect.equal [ Rerun, Retry, Negotiate, Debug ]
                        (actions "failed" "failed" failedRun [])
            , test "a waiting approval offers Stop, Accept and Debug" <|
                \_ ->
                    Expect.equal [ Stop, Accept, Debug ]
                        (actions "waiting"
                            "waiting"
                            [ stepRunWith "steprun|poc|w/b/-/1" "waiting" ]
                            (oneDecision Decode.Approval "b" "run|poc|w")
                        )
            , test "a waiting question offers Stop, Answer and Debug" <|
                \_ ->
                    Expect.equal [ Stop, Answer, Debug ]
                        (actions "waiting"
                            "waiting"
                            [ stepRunWith "steprun|poc|w/b/-/1" "waiting" ]
                            (oneDecision Decode.Question "b" "run|poc|w")
                        )
            , test "a pending node of a stopped run offers Run and Debug" <|
                \_ ->
                    Expect.equal [ Run, Debug ]
                        (actions "stopped" "pending" noRuns [])
            , test "a cancelled run offers Debug only" <|
                \_ ->
                    Expect.equal [ Debug ]
                        (actions "cancelled" "running" [ stepRunWith "steprun|poc|w/b/-/1" "running" ] [])
            ]
        , describe "unknown statuses"
            [ test "an unknown step status offers Debug only" <|
                \_ ->
                    Expect.equal [ Debug ]
                        (actions "running" "exploded" [ stepRunWith "steprun|poc|w/b/-/1" "passed" ] [])
            , test "an unknown run status offers Debug only" <|
                \_ ->
                    Expect.equal [ Debug ]
                        (actions "suspended" "passed" passedRun [])
            ]
        , describe "the rules under the six scenarios"
            [ test "Rerun reads the latest step run, not the step's status" <|
                \_ ->
                    Expect.equal [ Debug ]
                        (actions "stopped" "passed" [ stepRunWith "steprun|poc|w/b/-/1" "pending" ] [])
            , test "a passed step in a cancelled run offers no Rerun" <|
                \_ ->
                    Expect.equal [ Debug ] (actions "cancelled" "passed" passedRun [])
            , test "Rerun and Negotiate need a passed or failed latest attempt" <|
                \_ ->
                    Expect.equal [ Rerun, Negotiate, Debug ]
                        (actions "running" "passed" passedRun [])
            , test "a waiting item of another step is not this node's decision" <|
                \_ ->
                    Expect.equal [ Stop, Debug ]
                        (actions "waiting"
                            "waiting"
                            [ stepRunWith "steprun|poc|w/b/-/1" "waiting" ]
                            (oneDecision Decode.Approval "other" "run|poc|w")
                        )
            , test "a waiting item of another run is not this node's decision" <|
                \_ ->
                    Expect.equal [ Stop, Debug ]
                        (actions "waiting"
                            "waiting"
                            [ stepRunWith "steprun|poc|w/b/-/1" "waiting" ]
                            (oneDecision Decode.Approval "b" "run|poc|other")
                        )
            , test "a recorded decision offers Run while the step still waits" <|
                \_ ->
                    Expect.equal [ Stop, Run, Debug ]
                        (NodeActions.actionsFor (runWith "waiting")
                            (stepWith "waiting" [ stepRunWith "steprun|poc|w/b/-/1" "waiting" ])
                            [ stepRunWith "steprun|poc|w/b/-/1" "waiting" ]
                            []
                            (Set.singleton "b")
                        )
            , test "a run held by a process hides Run after a recorded decision" <|
                \_ ->
                    let
                        base =
                            runWith "waiting"

                        held =
                            { base | held = True }
                    in
                    Expect.equal [ Stop, Debug ]
                        (NodeActions.actionsFor held
                            (stepWith "waiting" [ stepRunWith "steprun|poc|w/b/-/1" "waiting" ])
                            [ stepRunWith "steprun|poc|w/b/-/1" "waiting" ]
                            []
                            (Set.singleton "b")
                        )
            , test "a step no longer waiting hides Run after a recorded decision" <|
                \_ ->
                    Expect.equal [ Rerun, Negotiate, Debug ]
                        (NodeActions.actionsFor (runWith "waiting")
                            (stepWith "passed" passedRun)
                            passedRun
                            []
                            (Set.singleton "b")
                        )
            , test "Stop is not offered on a finished run" <|
                \_ ->
                    Expect.equal [] (List.filter ((==) Stop) (actions "passed" "waiting" noRuns []))
            , test "Run is not offered for a finished step of a stopped run" <|
                \_ ->
                    Expect.equal [ Rerun, Negotiate, Debug ] (actions "stopped" "passed" passedRun [])
            ]
        , describe "the rail"
            [ test "every action has a label and a help text" <|
                \_ ->
                    Expect.equal
                        [ ( "Stop", NodeActions.help Stop )
                        , ( "Run", NodeActions.help Run )
                        , ( "Rerun", NodeActions.help Rerun )
                        , ( "Accept", NodeActions.help Accept )
                        , ( "Answer", NodeActions.help Answer )
                        , ( "Negotiate", NodeActions.help Negotiate )
                        , ( "Debug", NodeActions.help Debug )
                        ]
                        (List.map (\action -> ( NodeActions.label action, NodeActions.help action ))
                            [ Stop, Run, Rerun, Accept, Answer, Negotiate, Debug ]
                        )
            , test "Retry has its label and a help text that says the run resumes" <|
                \_ ->
                    Expect.equal ( "Retry with a note", True )
                        ( NodeActions.label Retry, String.contains "resumes the run" (NodeActions.help Retry) )
            , test "Retry is offered on a failed step of a failed run only" <|
                \_ ->
                    Expect.equal [ False, True, False, False ]
                        (List.map (List.member Retry)
                            [ actions "failed" "passed" passedRun []
                            , actions "failed" "failed" failedRun []
                            , actions "running" "failed" failedRun []
                            , actions "cancelled" "failed" failedRun []
                            ]
                        )
            , test "the labels stay the fixed words" <|
                \_ ->
                    Expect.equal [ "Stop", "Run", "Rerun", "Accept", "Answer", "Negotiate", "Debug" ]
                        (List.map NodeActions.label [ Stop, Run, Rerun, Accept, Answer, Negotiate, Debug ])
            ]
        ]
