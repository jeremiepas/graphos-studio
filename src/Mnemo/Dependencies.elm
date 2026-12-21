module Mnemo.Dependencies exposing
    ( ancestors
    , blocking
    , debug
    , descendants
    , reopened
    )

{-| The dependencies of a step, derived from the run's graph and nothing else
(`mnemo-node-view`, design decision 8): the steps it depends on directly or
through other steps, the steps that depend on it, the steps a rerun reopens,
and the ones that block a step that has not finished. Pure, so the rail, the
rerun confirmation and the Debug view read the same walk.

Every list is in the graph's node order, so two calls on the same graph give
the same list and a test can assert it.

-}

import Mnemo.Decode exposing (Graph, GraphEdge, Step)
import Set exposing (Set)


{-| The steps the given step depends on, directly or through other steps. The
step itself is never in the list, even in a cycle.
-}
ancestors : Graph -> String -> List String
ancestors graph id =
    inNodeOrder graph (walk graph predecessor (\edge -> Just edge.from) id)


{-| The steps that depend on the given step, directly or through other steps.
-}
descendants : Graph -> String -> List String
descendants graph id =
    inNodeOrder graph (walk graph successor (\edge -> Just edge.to) id)


{-| The steps a rerun from a step reopens: the step and the steps that depend
on it, in the order the console reopens them.
-}
reopened : Graph -> String -> List String
reopened graph id =
    inNodeOrder graph (Set.insert id (walk graph successor (\edge -> Just edge.to) id))


{-| The steps the Debug view draws: the ancestors, the step itself and the
descendants, in node order. A step that is neither is not drawn.
-}
debug : Graph -> String -> List String
debug graph id =
    inNodeOrder graph
        (Set.insert id
            (Set.union
                (walk graph predecessor (\edge -> Just edge.from) id)
                (walk graph successor (\edge -> Just edge.to) id)
            )
        )


{-| The ancestors that block a step that has not finished, with the status of
each: every ancestor that is not `passed` or `skipped`. A step that finished
(`passed`, `failed` or `skipped`) has no blocking ancestor; neither has a step
whose ancestors all passed or were skipped.
-}
blocking : Graph -> List Step -> String -> List ( String, String )
blocking graph steps id =
    if List.member (statusOf steps id) finished then
        []

    else
        ancestors graph id
            |> List.filterMap
                (\ancestor ->
                    let
                        status =
                            statusOf steps ancestor
                    in
                    if List.member status passedOrSkipped then
                        Nothing

                    else
                        Just ( ancestor, status )
                )


finished : List String
finished =
    [ "passed", "failed", "skipped" ]


passedOrSkipped : List String
passedOrSkipped =
    [ "passed", "skipped" ]


{-| The status the run's board holds for a step; a step the board does not
name has not started.
-}
statusOf : List Step -> String -> String
statusOf steps id =
    steps
        |> List.filter (\step -> step.id == id)
        |> List.head
        |> Maybe.map .status
        |> Maybe.withDefault "pending"


predecessor : String -> GraphEdge -> Bool
predecessor current edge =
    edge.to == current


successor : String -> GraphEdge -> Bool
successor current edge =
    edge.from == current


{-| Every step reachable from `start`, never including `start`. A cycle ends
because a step seen once is not walked again.
-}
walk : Graph -> (String -> GraphEdge -> Bool) -> (GraphEdge -> Maybe String) -> String -> Set String
walk graph keeps next start =
    let
        go frontier seen =
            if Set.isEmpty frontier then
                seen

            else
                let
                    found =
                        Set.toList frontier
                            |> List.concatMap
                                (\current ->
                                    graph.edges
                                        |> List.filter (keeps current)
                                        |> List.filterMap next
                                )
                            |> List.filter (\id -> not (Set.member id seen) && id /= start)
                            |> Set.fromList
                in
                go found (Set.union seen found)
    in
    go (Set.singleton start) Set.empty


inNodeOrder : Graph -> Set String -> List String
inNodeOrder graph members =
    graph.nodes
        |> List.map .id
        |> List.filter (\id -> Set.member id members)
