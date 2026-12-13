module TuningLifecycleTest exposing (suite)

{-| What a tuning change asks of the canvas, which tuning a loaded graph
starts with, and the nodes the render cap never drops (review of #32).
-}

import Expect
import Studio.Tuning as Tuning exposing (Flag(..), Param(..))
import Test exposing (Test, describe, test)


tuned : Tuning.Tuning
tuned =
    Tuning.defaults |> Tuning.set LinkDistance 300 |> Tuning.toggle Arrows


suite : Test
suite =
    describe "tuning lifecycle"
        [ describe "what a change asks of the canvas (Tuning.effects)"
            [ test "a physics parameter re-stabilises, nothing else" <|
                \_ ->
                    Tuning.effects Tuning.defaults (Tuning.set LinkDistance 300 Tuning.defaults)
                        |> Expect.equal { restabilize = True, redraw = False, evictTo = Nothing, freeze = False }
            , test "a visual parameter is an in-place restyle only" <|
                \_ ->
                    Tuning.effects Tuning.defaults (Tuning.defaults |> Tuning.set EdgeOpacity 40 |> Tuning.toggle DegreeScaling |> Tuning.set LabelThreshold 3)
                        |> Expect.equal { restabilize = False, redraw = False, evictTo = Nothing, freeze = False }
            , test "physics on or off is not a re-stabilisation" <|
                \_ ->
                    (Tuning.effects Tuning.defaults (Tuning.toggle LivePhysics Tuning.defaults)).restabilize
                        |> Expect.equal False
            , test "turning live physics off freezes at once; turning it on does not" <|
                \_ ->
                    ( (Tuning.effects (Tuning.toggle LivePhysics Tuning.defaults) Tuning.defaults).freeze
                    , (Tuning.effects Tuning.defaults (Tuning.toggle LivePhysics Tuning.defaults)).freeze
                    )
                        |> Expect.equal ( True, False )
            , test "lowering the budget evicts to it" <|
                \_ ->
                    (Tuning.effects Tuning.defaults (Tuning.set ResidentBudget 5000 Tuning.defaults)).evictTo
                        |> Expect.equal (Just 5000)
            , test "raising the budget evicts nothing" <|
                \_ ->
                    (Tuning.effects (Tuning.set ResidentBudget 5000 Tuning.defaults) Tuning.defaults).evictTo
                        |> Expect.equal Nothing
            , test "the render cap redraws" <|
                \_ ->
                    (Tuning.effects Tuning.defaults (Tuning.set LodCap 300 Tuning.defaults)).redraw
                        |> Expect.equal True
            , test "the page size changes nothing now" <|
                \_ ->
                    Tuning.effects Tuning.defaults (Tuning.set PageSize 1500 Tuning.defaults)
                        |> Expect.equal { restabilize = False, redraw = False, evictTo = Nothing, freeze = False }
            ]
        , describe "the tuning a loaded graph starts with"
            [ test "another graph reads its own stored tuning, not the previous one" <|
                \_ ->
                    Tuning.forLoadedGraph { carryOver = False, current = tuned, stored = Just (Tuning.set Repulsion 120 Tuning.defaults) }
                        |> Expect.equal (Tuning.set Repulsion 120 Tuning.defaults)
            , test "another graph with nothing stored starts at the defaults" <|
                \_ ->
                    Tuning.forLoadedGraph { carryOver = False, current = tuned, stored = Nothing }
                        |> Expect.equal Tuning.defaults
            , test "a replacement of the same server's graph keeps the session's tuning" <|
                \_ ->
                    Tuning.forLoadedGraph { carryOver = True, current = tuned, stored = Nothing }
                        |> Expect.equal tuned
            ]
        , describe "the render cap"
            [ test "keeps the selected node even when its degree is lowest" <|
                \_ ->
                    Tuning.lodCut (Tuning.set LodCap 2 Tuning.defaults) (\n -> n == 1) identity [ 3, 9, 1, 7 ]
                        |> Expect.equal [ 9, 1 ]
            , test "keeps every protected node beyond the cap" <|
                \_ ->
                    Tuning.lodCut (Tuning.set LodCap 1 Tuning.defaults) (\n -> n < 3) identity [ 3, 9, 1, 2 ]
                        |> Expect.equal [ 1, 2 ]
            , test "no cap keeps everything" <|
                \_ ->
                    Tuning.lodCut Tuning.defaults (\_ -> False) identity [ 3, 9, 1 ]
                        |> Expect.equal [ 3, 9, 1 ]
            ]
        , describe "labels"
            [ test "a node without a degree keeps its label under a threshold" <|
                \_ ->
                    Tuning.nodeLabel (Tuning.set LabelThreshold 5 Tuning.defaults) Nothing "old node"
                        |> Expect.equal "old node"
            ]
        ]
