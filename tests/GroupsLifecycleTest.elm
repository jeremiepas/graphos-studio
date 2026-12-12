module GroupsLifecycleTest exposing (suite)

{-| Which group set a loaded graph starts with, what is kept from stored or
served sets, and which group requests a panel change sends (review of #31).
-}

import Dict
import Expect
import Set
import Studio.Groups as Groups exposing (Group)
import Test exposing (Test, describe, test)


auth : Group
auth =
    Groups.newGroup "auth" "auth token" "#ff8800"


tests : Group
tests =
    Groups.newGroup "tests" "spec test" "#888888"


fileSet : List Group
fileSet =
    [ Groups.newGroup "from file Y" "parser" "#123456" ]


planFor : List Group -> { evaluated : List Group, members : List Group, countsFor : Maybe (List Group), pending : Groups.Pending } -> Groups.Plan
planFor groups r =
    Groups.plan
        { groups = groups
        , evaluated = Set.fromList (List.map Groups.memberKey r.evaluated)
        , membersKnown = Set.fromList (List.map Groups.memberKey r.members)
        , countsFor = Maybe.map (List.map Groups.memberKey) r.countsFor
        , pending = r.pending
        }


held : List Group -> { evaluated : List Group, members : List Group, countsFor : Maybe (List Group), pending : Groups.Pending }
held groups =
    { evaluated = groups, members = groups, countsFor = Just groups, pending = Groups.noPending }


names : Groups.Plan -> ( List String, List String, Maybe (List String) )
names p =
    ( List.map .name p.evaluate, List.map .name p.members, Maybe.map (List.map .name) p.counts )


suite : Test
suite =
    describe "group set lifecycle"
        [ describe "the set a loaded graph starts with"
            [ test "connecting to graph X after file Y reads X's stored set, not Y's panel" <|
                \_ ->
                    Groups.forLoadedGraph { carryOver = False, current = fileSet, stored = [ auth ] }
                        |> Expect.equal [ auth ]
            , test "a graph with nothing stored starts empty, whatever the previous panel" <|
                \_ ->
                    Groups.forLoadedGraph { carryOver = False, current = fileSet, stored = [] }
                        |> Expect.equal []
            , test "a replacement of the same server's graph carries the panel over" <|
                \_ ->
                    Groups.forLoadedGraph { carryOver = True, current = [ auth, tests ], stored = [] }
                        |> Expect.equal [ auth, tests ]
            ]
        , describe "stored and served sets keep only what the server accepts"
            [ test "a valid set is kept whole and in order" <|
                \_ ->
                    Groups.keepValid [ tests, auth ] |> Expect.equal ( [ tests, auth ], [] )
            , test "an invalid group is left out and named, the rest kept" <|
                \_ ->
                    Groups.keepValid [ { auth | color = "orange" }, tests, { auth | name = "x", query = "ab" } ]
                        |> Tuple.mapSecond List.length
                        |> Expect.equal ( [ tests ], 2 )
            , test "a repeated name keeps the first" <|
                \_ ->
                    Groups.keepValid [ auth, { tests | name = "auth" } ]
                        |> Tuple.first
                        |> Expect.equal [ auth ]
            , test "at most 64 groups" <|
                \_ ->
                    List.range 1 70
                        |> List.map (\i -> { auth | name = "g" ++ String.fromInt i })
                        |> Groups.keepValid
                        |> Tuple.mapBoth List.length List.length
                        |> Expect.equal ( 64, 6 )
            ]
        , describe "which group requests a change sends"
            [ test "a new group: its evaluation, its members and the counts" <|
                \_ ->
                    planFor [ auth, tests ] (held [ auth ] |> (\h -> { h | countsFor = Just [ auth ] }))
                        |> names
                        |> Expect.equal ( [ "tests" ], [ "tests" ], Just [ "auth", "tests" ] )
            , test "hide, isolate or recolour: nothing" <|
                \_ ->
                    planFor [ { auth | hidden = True, color = "#000" }, { tests | isolated = True } ] (held [ auth, tests ])
                        |> names
                        |> Expect.equal ( [], [], Nothing )
            , test "a reorder: the counts only" <|
                \_ ->
                    planFor [ tests, auth ] (held [ auth, tests ])
                        |> names
                        |> Expect.equal ( [], [], Just [ "tests", "auth" ] )
            , test "nothing is sent again while it is in flight" <|
                \_ ->
                    let
                        pending =
                            { evaluations = Set.singleton (Groups.memberKey tests)
                            , members = Dict.fromList [ ( Groups.memberKey tests, 2 ) ]
                            , counts = Just (List.map Groups.memberKey [ auth, tests ])
                            }
                    in
                    planFor [ auth, tests ] { evaluated = [ auth ], members = [ auth ], countsFor = Nothing, pending = pending }
                        |> names
                        |> Expect.equal ( [], [], Nothing )
            , test "two groups with the same query are evaluated once" <|
                \_ ->
                    planFor [ auth, { auth | name = "auth again", color = "#000" } ] { evaluated = [], members = [], countsFor = Nothing, pending = Groups.noPending }
                        |> (\p -> ( List.length p.evaluate, List.length p.members ))
                        |> Expect.equal ( 1, 1 )
            , test "an empty panel sends nothing" <|
                \_ ->
                    planFor [] (held [])
                        |> names
                        |> Expect.equal ( [], [], Nothing )
            ]
        ]
