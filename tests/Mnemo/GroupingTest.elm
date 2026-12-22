module Mnemo.GroupingTest exposing (suite)

import Expect
import Json.Decode as D
import Mnemo.Decode as Decode
import Mnemo.Fixtures as Fixtures
import Mnemo.Grouping as Grouping
import Test exposing (Test, describe, test)


runs : List Decode.Run
runs =
    case D.decodeString Decode.runsDecoder Fixtures.runsJson of
        Err _ ->
            []

        Ok values ->
            Decode.decodeRuns values |> .runs


suite : Test
suite =
    describe "Mnemo.Grouping.groupRuns"
        [ test "groups by workflow, newest run first, groups by their newest run" <|
            \_ ->
                Grouping.groupRuns runs
                    |> List.map (\group -> ( group.workflow, List.map .key group.runs ))
                    |> Expect.equal
                        [ ( "dev-plan", [ "run|console|r1", "run|console|r2" ] )
                        , ( "release", [ "run|console|r3" ] )
                        ]
        , test "an empty list gives no group" <|
            \_ ->
                Grouping.groupRuns []
                    |> Expect.equal []
        , test "a workflow keeps its runs even when another workflow is newer in between" <|
            \_ ->
                let
                    interleaved =
                        [ Decode.Run "a|1" "one" "passed" "2026-11-26T09:00:00Z" Nothing 1 0 Nothing Nothing Nothing False
                        , Decode.Run "b|1" "two" "passed" "2026-11-26T08:00:00Z" Nothing 1 0 Nothing Nothing Nothing False
                        , Decode.Run "a|2" "one" "passed" "2026-11-26T07:00:00Z" Nothing 1 0 Nothing Nothing Nothing False
                        ]
                in
                Grouping.groupRuns interleaved
                    |> List.map (\group -> ( group.workflow, List.map .key group.runs ))
                    |> Expect.equal
                        [ ( "one", [ "a|1", "a|2" ] )
                        , ( "two", [ "b|1" ] )
                        ]
        ]
