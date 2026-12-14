module ContractTest exposing (suite)

{-| Graphos binary contract (AVI-1071): decode REAL graph.json output
produced by the graphos binary, not a hand-written fixture.

The `fixture` job in the Graphos repository's `.github/workflows/haskell.yml`
runs the built binary over the test corpus and uploads the resulting
graph.json files as the `graphos-fixture` artifact. This repository's
`.github/workflows/contract.yml` downloads the newest one from Graphos `main`,
regenerates ContractFixtures (codegen pre-step, since elm-test cannot read
files) and runs this suite; the Graphos `fixture` job runs it too, over the
files it has just produced. Each fixture
must decode through the same decoder `src` uses for graph.json
(Studio.Data.Graph.decoder) and carry usable data, so a binary output change
that breaks the studio fails CI.

The hand-written tests/fixtures/graph.json stays for the offline unit tests
(GraphTest); this suite validates against actual binary output.

-}

import ContractFixtures
import Dict
import Expect
import Json.Decode as D
import Studio.Data.Graph as Graph
import Test exposing (Test, test)


suite : Test
suite =
    Test.describe "graphos binary contract (real graph.json from the graphos-fixture artifact)"
        (if List.isEmpty ContractFixtures.fixtures then
            -- Placeholder state: no real fixtures embedded (Test.skip is not
            -- usable — elm-test exits nonzero on skipped tests). CI
            -- regenerates ContractFixtures from the graphos-fixture artifact
            -- before this suite runs, so this branch is only taken in the
            -- committed placeholder; it asserts exactly that state so the
            -- offline unit-test run stays green.
            [ Test.test "placeholder: no graphos fixtures embedded (CI runs the contract from the graphos-fixture artifact)" <|
                \_ -> List.isEmpty ContractFixtures.fixtures |> Expect.equal True
            ]

         else
            List.concatMap fixtureTests ContractFixtures.fixtures
        )


fixtureTests : ( String, String ) -> List Test
fixtureTests ( name, json ) =
    let
        decoded =
            D.decodeString Graph.decoder json
    in
    [ test (name ++ ": decodes through the studio graph decoder") <|
        \_ ->
            case decoded of
                Err err ->
                    Expect.fail (D.errorToString err)

                Ok g ->
                    Expect.all
                        [ \_ -> Graph.nodeCount g |> Expect.greaterThan 0
                        , \_ -> List.length g.aggregates |> Expect.greaterThan 0
                        ]
                        ()
    , test (name ++ ": every decoded code node carries a usable source file") <|
        \_ ->
            -- graph-json-contract makes `source_file` optional: a synthetic
            -- `External` package node (an import of `Control.Monad`, say)
            -- carries an empty one. Every other node comes from a parsed
            -- file and must name it.
            case decoded of
                Err err ->
                    Expect.fail (D.errorToString err)

                Ok g ->
                    g.nodes
                        |> Dict.values
                        |> List.filter (\n -> n.kind /= Just "External")
                        |> List.all (\n -> not (String.isEmpty n.sourceFile))
                        |> Expect.equal True
    , test (name ++ ": every decoded edge references decoded nodes") <|
        \_ ->
            case decoded of
                Err err ->
                    Expect.fail (D.errorToString err)

                Ok g ->
                    g.edges
                        |> Dict.values
                        |> List.all
                            (\e ->
                                Dict.member e.source g.nodes
                                    && Dict.member e.target g.nodes
                            )
                        |> Expect.equal True
    , test (name ++ ": every community id resolves to a label") <|
        \_ ->
            case decoded of
                Err err ->
                    Expect.fail (D.errorToString err)

                Ok g ->
                    g.aggregates
                        |> List.all
                            (\a ->
                                not (String.isEmpty (Graph.communityLabel g a.id))
                            )
                        |> Expect.equal True
    ]
