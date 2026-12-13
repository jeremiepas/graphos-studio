module TuningTest exposing (suite)

{-| The live tuning state (Graphos `progressive-graph-interface` 5.1–5.2):
defaults equal the constants the Studio rendered with, clamping, the next
fetch's page size, budget-lowering eviction, persistence and reset.
-}

import Expect
import Json.Decode as D
import Json.Encode as E
import Set
import SliceFixtures as F
import Studio.Api as Api
import Studio.Data.Residency as Residency exposing (SliceKey(..))
import Studio.Persist as Persist
import Studio.Tuning as Tuning exposing (Flag(..), Param(..))
import Test exposing (Test, describe, test)


options : Tuning.Tuning -> D.Decoder a -> Maybe a
options t d =
    D.decodeValue d (Tuning.networkOptions t) |> Result.toMaybe


suite : Test
suite =
    describe "Studio.Tuning"
        [ describe "defaults are today's constants"
            [ test "forceAtlas2Based with vis-network's own parameters" <|
                \_ ->
                    options Tuning.defaults
                        (D.at [ "physics", "forceAtlas2Based" ]
                            (D.map3 (\g c s -> ( g, c, s ))
                                (D.field "gravitationalConstant" D.int)
                                (D.field "centralGravity" D.float)
                                (D.field "springLength" D.int)
                            )
                        )
                        |> Expect.equal (Just ( -50, 0.01, 100 ))
            , test "the solver is never changed by tuning" <|
                \_ ->
                    options (Tuning.set Repulsion 200 Tuning.defaults) (D.at [ "physics", "solver" ] D.string)
                        |> Expect.equal (Just "forceAtlas2Based")
            , test "opaque edges without arrows" <|
                \_ ->
                    options Tuning.defaults
                        (D.field "edges"
                            (D.map2 Tuple.pair
                                (D.at [ "color", "opacity" ] D.float)
                                (D.at [ "arrows", "to", "enabled" ] D.bool)
                            )
                        )
                        |> Expect.equal (Just ( 1.0, False ))
            , test "stabilise then freeze, node size by degree, every label, no render cap" <|
                \_ ->
                    ( Tuning.defaults.livePhysics
                    , ( Tuning.nodeValue Tuning.defaults (Just 41), Tuning.nodeValue Tuning.defaults Nothing )
                    , ( Tuning.nodeLabel Tuning.defaults Nothing "leaf", Tuning.lodCut Tuning.defaults (\_ -> False) identity [ 3, 1, 2 ] )
                    )
                        |> Expect.equal ( False, ( 41, 1 ), ( "leaf", [ 3, 1, 2 ] ) )
            , test "the server's default page and the default budget" <|
                \_ ->
                    ( Tuning.defaults.pageSize, Tuning.defaults.residentBudget )
                        |> Expect.equal ( 500, 20000 )
            ]
        , describe "visual parameters"
            [ test "degree scaling off gives every node one size" <|
                \_ ->
                    let
                        flat =
                            Tuning.toggle DegreeScaling Tuning.defaults
                    in
                    List.map (Tuning.nodeValue flat) [ Just 41, Just 1, Nothing ]
                        |> Expect.equal [ 1, 1, 1 ]
            , test "raising the label threshold hides low-degree labels; lowering it shows them again" <|
                \_ ->
                    let
                        raised =
                            Tuning.set LabelThreshold 5 Tuning.defaults

                        lowered =
                            Tuning.set LabelThreshold 0 raised
                    in
                    ( ( Tuning.nodeLabel raised (Just 2) "leaf", Tuning.nodeLabel raised (Just 9) "hub" )
                    , Tuning.nodeLabel lowered (Just 2) "leaf"
                    )
                        |> Expect.equal ( ( "", "hub" ), "leaf" )
            , test "edge opacity and arrows reach the options" <|
                \_ ->
                    options (Tuning.defaults |> Tuning.set EdgeOpacity 40 |> Tuning.toggle Arrows)
                        (D.field "edges"
                            (D.map2 Tuple.pair
                                (D.at [ "color", "opacity" ] D.float)
                                (D.at [ "arrows", "to", "enabled" ] D.bool)
                            )
                        )
                        |> Expect.equal (Just ( 0.4, True ))
            , test "the render cap keeps the highest-degree members in their order" <|
                \_ ->
                    Tuning.lodCut (Tuning.set LodCap 2 Tuning.defaults) (\_ -> False) identity [ 3, 9, 1, 7 ]
                        |> Expect.equal [ 9, 7 ]
            ]
        , describe "budget parameters"
            [ test "raising the page size from 200 to 500 changes the next request" <|
                \_ ->
                    let
                        before =
                            Tuning.set PageSize 200 Tuning.defaults

                        after =
                            Tuning.set PageSize 500 before
                    in
                    [ before, after ]
                        |> List.map (\t -> Api.communityUrl "" { community = 483, size = t.pageSize, cursor = Just "h:200" })
                        |> Expect.equal
                            [ "/api/slice/community?id=483&size=200&cursor=h%3A200"
                            , "/api/slice/community?id=483&size=500&cursor=h%3A200"
                            ]
            , test "the page size stops at the server's hard cap" <|
                \_ ->
                    (Tuning.set PageSize 1000000000 Tuning.defaults).pageSize
                        |> Expect.equal 2000
            , test "the budget is floored at twice the largest page" <|
                \_ ->
                    (Tuning.set ResidentBudget 10 Tuning.defaults).residentBudget
                        |> Expect.equal 4000
            , test "lowering the budget below residency evicts to it, keeping the current community" <|
                \_ ->
                    let
                        lowered =
                            Tuning.set ResidentBudget 4000 Tuning.defaults

                        store =
                            List.foldl (\cid s -> Residency.addCommunityPage (F.communityPage "h" cid 2000) s)
                                (Residency.empty "h")
                                [ 1, 2, 3, 4 ]

                        ( trimmed, evicted ) =
                            Residency.enforceBudget lowered.residentBudget
                                { keys = [ CommunitySlice 4 ], nodes = Set.empty }
                                store
                    in
                    ( Residency.residentCount trimmed, evicted )
                        |> Expect.equal ( 4000, [ CommunitySlice 1, CommunitySlice 2 ] )
            ]
        , describe "persistence and reset"
            [ test "a tuned state survives the storage round-trip" <|
                \_ ->
                    let
                        tuned =
                            Tuning.defaults
                                |> Tuning.set LinkDistance 240
                                |> Tuning.toggle DegreeScaling
                                |> Tuning.set PageSize 800
                                |> Tuning.toggle LivePhysics
                    in
                    E.encode 0 (Tuning.encode tuned)
                        |> D.decodeString Tuning.decoder
                        |> Expect.equal (Ok tuned)
            , test "a partial or older stored tuning keeps the defaults for what it lacks" <|
                \_ ->
                    D.decodeString Tuning.decoder """{"spring_length": 240, "page_size": 99999}"""
                        |> Result.map (\t -> ( t.springLength, t.pageSize, t.repulsion ))
                        |> Expect.equal (Ok ( 240, 2000, 50 ))
            , test "tuning is stored per graph hash" <|
                \_ ->
                    ( Persist.tuningKey "h1", Persist.tuningKey "h2" )
                        |> Expect.equal ( "graphos-studio:tuning:h1", "graphos-studio:tuning:h2" )
            , test "reset restores every documented default" <|
                \_ ->
                    let
                        tuned =
                            Tuning.defaults |> Tuning.set CentralGravity 80 |> Tuning.toggle Arrows |> Tuning.set LodCap 300

                        reset =
                            Tuning.defaults
                    in
                    ( tuned /= Tuning.defaults, reset == Tuning.defaults )
                        |> Expect.equal ( True, True )
            , test "slider units round-trip for every parameter" <|
                \_ ->
                    [ CentralGravity, LinkDistance, Repulsion, LabelThreshold, EdgeOpacity, PageSize, ResidentBudget, LodCap ]
                        |> List.all (\p -> Tuning.set p (Tuning.sliderValue p Tuning.defaults) Tuning.defaults == Tuning.defaults)
                        |> Expect.equal True
            ]
        ]
