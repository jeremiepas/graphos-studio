module BudgetTest exposing (suite)

{-| Client memory budget and graph replacement (Graphos
`progressive-graph-interface` 2.3–2.4): slice-granular LRU under a resident
budget, the protection set, refetch on return, and what an answer from a
replaced graph does.
-}

import Dict
import Expect
import Set
import SliceFixtures as F
import Studio.Data.Payload as Payload exposing (Fate(..), Payload(..), Request(..))
import Studio.Data.Residency as Residency exposing (CommunityState(..), SliceKey(..))
import Studio.Navigation exposing (Position(..))
import Test exposing (Test, describe, test)


hash : String
hash =
    "h1"


budget : Int
budget =
    5000


{-| Visit a community: its page arrives while it is the current position,
then the budget is enforced with the current community protected.
-}
visit : Residency.Protection -> Int -> Residency.Store -> Residency.Store
visit extra cid store =
    store
        |> Residency.addCommunityPage (F.communityPage hash cid 2000)
        |> Residency.enforceBudget budget { extra | keys = CommunitySlice cid :: extra.keys }
        |> Tuple.first


fourCommunities : Residency.Protection -> Residency.Store
fourCommunities extra =
    List.foldl (visit extra) (Residency.empty hash) [ 1, 2, 3, 4 ]


members : Int -> List String
members cid =
    List.map (\i -> "c" ++ String.fromInt cid ++ "-" ++ String.fromInt i) (List.range 0 1999)


resident : Residency.Store -> String -> Bool
resident store nid =
    Dict.member nid (Residency.residentNodes store)


suite : Test
suite =
    describe "memory budget and graph replacement"
        [ describe "eviction under budget pressure"
            [ test "four 2,000-node communities under a 5,000 budget stay within budget" <|
                \_ ->
                    Residency.residentCount (fourCommunities Residency.noProtection)
                        |> Expect.atMost budget
            , test "the current community remains fully resident" <|
                \_ ->
                    let
                        store =
                            fourCommunities Residency.noProtection
                    in
                    ( Residency.communityState 4 store |> isResident
                    , List.all (resident store) (members 4)
                    )
                        |> Expect.equal ( True, True )
            , test "the least recently viewed communities are the ones evicted" <|
                \_ ->
                    let
                        store =
                            fourCommunities Residency.noProtection
                    in
                    List.map (\cid -> isResident (Residency.communityState cid store)) [ 1, 2, 3, 4 ]
                        |> Expect.equal [ False, False, True, True ]
            , test "recency, not arrival order, decides: a re-viewed community survives" <|
                \_ ->
                    Residency.empty hash
                        |> visit Residency.noProtection 1
                        |> visit Residency.noProtection 2
                        |> Residency.touch (CommunitySlice 1)
                        |> visit Residency.noProtection 3
                        |> (\s -> List.map (\cid -> isResident (Residency.communityState cid s)) [ 1, 2, 3 ])
                        |> Expect.equal [ True, False, True ]
            , test "eviction reports the evicted slices oldest first" <|
                \_ ->
                    Residency.empty hash
                        |> Residency.addCommunityPage (F.communityPage hash 1 2000)
                        |> Residency.addCommunityPage (F.communityPage hash 2 2000)
                        |> Residency.addCommunityPage (F.communityPage hash 3 2000)
                        |> Residency.enforceBudget 2000 { keys = [ CommunitySlice 3 ], nodes = Set.empty }
                        |> Tuple.second
                        |> Expect.equal [ CommunitySlice 1, CommunitySlice 2 ]
            , test "a protected slice is kept even when it alone exceeds the budget" <|
                \_ ->
                    Residency.empty hash
                        |> Residency.addCommunityPage (F.communityPage hash 1 2000)
                        |> Residency.enforceBudget 1000 { keys = [ CommunitySlice 1 ], nodes = Set.empty }
                        |> Tuple.first
                        |> Residency.residentCount
                        |> Expect.equal 2000
            , test "lowering the budget below residency evicts to the new budget" <|
                \_ ->
                    fourCommunities Residency.noProtection
                        |> Residency.enforceBudget 2000 { keys = [ CommunitySlice 4 ], nodes = Set.empty }
                        |> Tuple.first
                        |> (\s -> ( Residency.residentCount s, isResident (Residency.communityState 3 s) ))
                        |> Expect.equal ( 2000, False )
            ]
        , describe "protected residents are never evicted"
            [ test "a cross-community path and the selection survive eviction" <|
                \_ ->
                    let
                        path =
                            Set.fromList [ "c1-1999", "c2-7", "c3-0" ]

                        selection =
                            "c1-5"

                        store =
                            fourCommunities { keys = [], nodes = Set.insert selection path }
                    in
                    List.map (resident store) (selection :: Set.toList path)
                        |> Expect.equal [ True, True, True, True ]
            , test "protected nodes of an evicted community render in the resident graph" <|
                \_ ->
                    fourCommunities { keys = [], nodes = Set.singleton "c1-5" }
                        |> Residency.toGraph []
                        |> .nodes
                        |> Dict.member "c1-5"
                        |> Expect.equal True
            , test "a node no longer protected is released at the next enforcement" <|
                \_ ->
                    fourCommunities { keys = [], nodes = Set.singleton "c1-5" }
                        |> Residency.enforceBudget budget { keys = [ CommunitySlice 4 ], nodes = Set.empty }
                        |> Tuple.first
                        |> (\s -> resident s "c1-5")
                        |> Expect.equal False
            , test "the selected node's neighbourhood slice is kept as a whole" <|
                \_ ->
                    Residency.empty hash
                        |> Residency.addCommunityPage (F.communityPage hash 9 10)
                        |> Residency.addNeighborhood
                            { graphHash = hash
                            , focus = "c9-0"
                            , depth = { requested = Just 1, effective = 1, capped = False }
                            , nodeCap = { requested = Just 200, effective = 200, capped = False }
                            , nodes = [ F.node 9 "c9-0", F.node 1 "far-away" ]
                            , edges = []
                            , truncatedOut = False
                            , truncatedIn = False
                            , beyondDepth = False
                            }
                        |> Residency.addCommunityPage (F.communityPage hash 2 2000)
                        |> Residency.enforceBudget 2000
                            { keys = [ CommunitySlice 2, NeighborhoodSlice "c9-0" ], nodes = Set.singleton "c9-0" }
                        |> Tuple.first
                        |> (\s -> ( resident s "far-away", isResident (Residency.communityState 9 s) ))
                        |> Expect.equal ( True, False )
            ]
        , describe "re-navigation refetches"
            [ test "an evicted community is not loaded, does not render, and is requested again" <|
                \_ ->
                    let
                        payload =
                            Remote (fourCommunities Residency.noProtection)
                    in
                    ( Payload.renderable payload 1
                    , Payload.requestsFor payload (Community 1)
                    )
                        |> Expect.equal ( False, [ FetchCommunity { community = 1, cursor = Nothing } ] )
            , test "a later page of an evicted community is dropped, not merged as a first page" <|
                \_ ->
                    Residency.empty hash
                        |> Residency.markInFlight (CommunitySlice 5)
                        |> Residency.addCommunityPage (F.syntheticPage hash 5 { from = 500, count = 500, total = 2000 })
                        |> (\s -> ( Residency.communityState 5 s, Residency.residentCount s ))
                        |> Expect.equal ( NotLoaded, 0 )
            ]
        , describe "graph replacement (hash mismatch)"
            [ test "an answer with the current hash merges" <|
                \_ ->
                    Payload.answerFate (Residency.empty hash) { issuedFor = hash, answerHash = hash }
                        |> Expect.equal Merge
            , test "an answer carrying a new hash means the graph was replaced" <|
                \_ ->
                    Payload.answerFate (fourCommunities Residency.noProtection) { issuedFor = hash, answerHash = "h2" }
                        |> Expect.equal Replaced
            , test "after the caches are dropped, answers to earlier requests are ignored" <|
                \_ ->
                    [ { issuedFor = hash, answerHash = hash }, { issuedFor = hash, answerHash = "h2" } ]
                        |> List.map (Payload.answerFate (Residency.empty ""))
                        |> Expect.equal [ Ignore, Ignore ]
            , test "a replacement leaves nothing resident and the position refetches" <|
                \_ ->
                    let
                        dropped =
                            Remote (Residency.empty "h2")
                    in
                    ( Payload.renderable dropped 4
                    , Payload.requestsFor dropped (Node 4 "c4-0")
                    )
                        |> Expect.equal ( False, [ FetchCommunity { community = 4, cursor = Nothing } ] )
            ]
        ]


isResident : CommunityState -> Bool
isResident state =
    case state of
        Partial _ ->
            True

        Complete _ ->
            True

        _ ->
            False
