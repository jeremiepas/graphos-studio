module Mnemo.DependenciesTest exposing (suite)

{-| `mnemo-node-view` task 2.2: the ancestors, the descendants, the steps a
rerun reopens and the blocking ancestors of a step, over the graph fixture
copied from poc-graphos and over a chain with a failed ancestor.
-}

import Expect
import Json.Decode as D
import Mnemo.Decode as Decode
import Mnemo.Dependencies as Dependencies
import Mnemo.Fixtures as Fixtures
import Test exposing (Test, describe, test)


{-| The graph of the fixed space: `plan → left`, `plan → right`,
`left → join`, `right → join`, `join → fan`, `join → after` and an implied
`plan → after`.
-}
graph : Decode.Graph
graph =
    D.decodeString Decode.graphDecoder Fixtures.runGraphJson
        |> Result.withDefault (Decode.Graph "" "" [] [])


step : String -> String -> Decode.Step
step id status =
    { id = id
    , status = status
    , reason = Nothing
    , stepRuns = []
    , gate = Nothing
    }


suite : Test
suite =
    describe "mnemo-node-view: the dependencies of a step"
        [ describe "ancestors and descendants"
            [ test "join depends on plan, left and right" <|
                \_ ->
                    Expect.equal (Dependencies.ancestors graph "join") [ "plan", "left", "right" ]
            , test "join is depended on by fan and after" <|
                \_ ->
                    Expect.equal (Dependencies.descendants graph "join") [ "fan", "after" ]
            , test "the implied plan → after edge counts as a dependency" <|
                \_ ->
                    Expect.equal (Dependencies.ancestors graph "after") [ "plan", "left", "right", "join" ]
            , test "a step with no edge has no ancestor and no descendant" <|
                \_ ->
                    Expect.equal
                        ( Dependencies.ancestors graph "plan", Dependencies.descendants graph "fan" )
                        ( [], [] )
            ]
        , describe "the steps the Debug view draws"
            [ test "join draws plan, left and right before it, fan and after after it" <|
                \_ ->
                    Expect.equal
                        (Dependencies.debug graph "join")
                        [ "plan", "left", "right", "join", "fan", "after" ]
            , test "left draws plan, left, join, fan and after, and not right" <|
                \_ ->
                    Expect.equal
                        (Dependencies.debug graph "left")
                        [ "plan", "left", "join", "fan", "after" ]
            ]
        , describe "the steps a rerun reopens"
            [ test "b of a → b → c and a → d reopens b and c" <|
                \_ ->
                    let
                        chain =
                            Decode.Graph "run"
                                "w"
                                [ node "a", node "b", node "c", node "d" ]
                                [ edge "a" "b", edge "a" "d", edge "b" "c" ]
                    in
                    Expect.equal (Dependencies.reopened chain "b") [ "b", "c" ]
            , test "a step with no descendant reopens alone" <|
                \_ ->
                    Expect.equal (Dependencies.reopened graph "fan") [ "fan" ]
            ]
        , describe "blocking"
            [ test "a pending node d says b (failed) blocks it and not c (passed)" <|
                \_ ->
                    let
                        graphOf =
                            Decode.Graph "run"
                                "w"
                                [ node "b", node "c", node "d" ]
                                [ edge "b" "d", edge "c" "d" ]

                        steps =
                            [ step "b" "failed", step "c" "passed", step "d" "pending" ]
                    in
                    Expect.equal (Dependencies.blocking graphOf steps "d") [ ( "b", "failed" ) ]
            , test "a passed node has no blocking ancestor" <|
                \_ ->
                    Expect.equal
                        (Dependencies.blocking graph [ step "join" "passed", step "left" "failed" ] "join")
                        []
            , test "an ancestor that has not started blocks too, with its status" <|
                \_ ->
                    Expect.equal
                        (Dependencies.blocking graph [ step "join" "pending" ] "join")
                        [ ( "plan", "pending" ), ( "left", "pending" ), ( "right", "pending" ) ]
            ]
        ]


node : String -> Decode.GraphNode
node id =
    { id = id, executor = "command", layer = 0, foreach = False }


edge : String -> String -> Decode.GraphEdge
edge from to =
    { from = from, to = to, implied = False }
