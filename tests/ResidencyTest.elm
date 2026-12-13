module ResidencyTest exposing (suite)

{-| `Studio.Data.Residency`: pages accumulate per community, the resident
graph is the union of the slices, and only edges between resident nodes are
projected.
-}

import Dict
import Expect
import Json.Decode as D
import SliceFixtures as F
import Studio.Data.Residency as Residency exposing (CommunityState(..), SliceKey(..))
import Studio.Data.Slice as Slice
import Test exposing (Test, describe, test)


hash : String
hash =
    "h1"


walk : Int -> Int -> Int -> Residency.Store
walk cid total size =
    let
        step from store =
            if from >= total then
                store

            else
                step (from + size)
                    (Residency.addCommunityPage
                        (F.syntheticPage hash cid { from = from, count = min size (total - from), total = total })
                        store
                    )
    in
    step 0 (Residency.empty hash)


suite : Test
suite =
    describe "Studio.Data.Residency"
        [ describe "community pages"
            [ test "walking 1,200 members by pages of 500 takes 3 pages and holds 1,200 distinct nodes" <|
                \_ ->
                    let
                        store =
                            walk 483 1200 500
                    in
                    ( Residency.residentCount store
                    , case Residency.communityState 483 store of
                        Complete p ->
                            Just p.pages

                        _ ->
                            Nothing
                    )
                        |> Expect.equal ( 1200, Just 3 )
            , test "a community with pages left is partial" <|
                \_ ->
                    Residency.addCommunityPage (F.syntheticPage hash 483 { from = 0, count = 500, total = 1200 }) (Residency.empty hash)
                        |> Residency.communityState 483
                        |> (\s ->
                                case s of
                                    Partial p ->
                                        Just ( p.loadedThrough, p.totalMembers, p.nextCursor )

                                    _ ->
                                        Nothing
                           )
                        |> Expect.equal (Just ( 500, 1200, Just "h1:500" ))
            , test "an unknown community is not loaded" <|
                \_ ->
                    Residency.communityState 9 (Residency.empty hash) |> Expect.equal NotLoaded
            , test "arriving pages clear the in-flight mark" <|
                \_ ->
                    Residency.empty hash
                        |> Residency.markInFlight (CommunitySlice 483)
                        |> Residency.addCommunityPage (F.communityPage hash 483 3)
                        |> Residency.isInFlight (CommunitySlice 483)
                        |> Expect.equal False
            ]
        , describe "resident graph"
            [ test "edges are projected only between resident nodes" <|
                \_ ->
                    case D.decodeString Slice.neighborhoodDecoder F.neighborhoodJson of
                        Ok slice ->
                            let
                                store =
                                    Residency.addNeighborhood slice (Residency.empty "9f2c4e7a1b3d5f60aa")

                                g =
                                    Residency.toGraph [] store
                            in
                            ( Dict.keys g.nodes, Dict.keys g.edges )
                                |> Expect.equal ( [ "doc_readme", "mod_Auth" ], [ "doc_readme|references|mod_Auth" ] )

                        Err e ->
                            Expect.fail (D.errorToString e)
            , test "a neighbourhood brings foreign nodes without making their community resident" <|
                \_ ->
                    case D.decodeString Slice.neighborhoodDecoder F.neighborhoodJson of
                        Ok slice ->
                            Residency.addNeighborhood slice (Residency.empty "9f2c4e7a1b3d5f60aa")
                                |> Residency.communityState 7
                                |> Expect.equal NotLoaded

                        Err e ->
                            Expect.fail (D.errorToString e)
            , test "community labels come from the aggregates" <|
                \_ ->
                    Residency.toGraph [ { id = 7, memberCount = 1, cohesion = 0, bridgeCount = 0, color = "x", label = "Docs", representativeLabels = [] } ]
                        (Residency.empty hash)
                        |> .communityLabels
                        |> Dict.get 7
                        |> Expect.equal (Just "Docs")
            ]
        , describe "LRU clock"
            [ test "touching a slice makes it the most recently used" <|
                \_ ->
                    Residency.empty hash
                        |> Residency.addCommunityPage (F.communityPage hash 1 2)
                        |> Residency.addCommunityPage (F.communityPage hash 2 2)
                        |> Residency.touch (CommunitySlice 1)
                        |> (\s -> Dict.values s.entries)
                        |> List.sortBy .lastUsed
                        |> List.map (.key >> Residency.keyString)
                        |> Expect.equal [ "c:2", "c:1" ]
            ]
        ]
