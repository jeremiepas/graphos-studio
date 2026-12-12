module SliceTest exposing (suite)

{-| `Studio.Data.Slice` and the slice URLs of `Studio.Api` against the
`graph-slice-api` wire contract (Graphos `progressive-graph-interface`).
-}

import Expect
import Json.Decode as D
import ServerFixtures as Server
import SliceFixtures as F
import Studio.Api as Api
import Studio.Data.Slice as Slice
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Studio.Data.Slice"
        [ describe "overview (/api/slice/overview)"
            [ test "decodes the hash, the totals and string aggregate ids" <|
                \_ ->
                    D.decodeString Slice.overviewDecoder F.overviewJson
                        |> Result.map
                            (\o ->
                                ( ( o.graphHash, o.nodeCount, o.edgeCount )
                                , ( o.communityCount, List.map .id o.aggregates, o.derived )
                                )
                            )
                        |> Expect.equal
                            (Ok ( ( "9f2c4e7a1b3d5f60aa", 1200000, 4000000 ), ( 8000, [ 483, 7 ], False ) ))
            , test "derived aggregates are flagged" <|
                \_ ->
                    D.decodeString Slice.overviewDecoder
                        (String.replace "\"aggregates_source\": \"graph.json\"" "\"aggregates_source\": \"derived\"" F.overviewJson)
                        |> Result.map .derived
                        |> Expect.equal (Ok True)
            , test "an overview without a graph hash does not decode" <|
                \_ ->
                    D.decodeString Slice.overviewDecoder (String.replace "\"graph_hash\"" "\"hash\"" F.overviewJson)
                        |> Result.toMaybe
                        |> Expect.equal Nothing
            ]
        , describe "community page (/api/slice/community)"
            [ test "decodes totals, loaded_through, effective size and the cursor" <|
                \_ ->
                    D.decodeString Slice.communityPageDecoder F.communityPageJson
                        |> Result.map
                            (\p ->
                                ( ( p.community, p.totalMembers, p.totalInternalEdges )
                                , ( p.loadedThrough, p.size.effective, p.size.capped )
                                , p.nextCursor
                                )
                            )
                        |> Expect.equal
                            (Ok ( ( 483, 2000, 5100 ), ( 2, 500, False ), Just "9f2c4e7a1b3d5f60:2" ))
            , test "slice nodes become contract nodes with community, degree and kind" <|
                \_ ->
                    D.decodeString Slice.communityPageDecoder F.communityPageJson
                        |> Result.map (.nodes >> List.map (\n -> ( n.id, ( n.communityId, n.degree, n.kind ) )))
                        |> Expect.equal
                            (Ok
                                [ ( "mod_Auth", ( Just 483, Just 41, Just "Module" ) )
                                , ( "fn_verifyToken", ( Just 483, Just 9, Nothing ) )
                                ]
                            )
            , test "slice edges get a stable id from source, relation and target" <|
                \_ ->
                    D.decodeString Slice.communityPageDecoder F.communityPageJson
                        |> Result.map (.edges >> List.map .id)
                        |> Expect.equal (Ok [ "mod_Auth|contains|fn_verifyToken" ])
            , test "bridges name the target community only" <|
                \_ ->
                    D.decodeString Slice.communityPageDecoder F.communityPageJson
                        |> Result.map .bridges
                        |> Expect.equal (Ok [ { source = "mod_Auth", community = Just 7, count = 3 } ])
            , test "the last page has no cursor and reports a capped page size" <|
                \_ ->
                    D.decodeString Slice.communityPageDecoder F.lastCommunityPageJson
                        |> Result.map (\p -> ( p.nextCursor, p.size.capped, p.size.effective ))
                        |> Expect.equal (Ok ( Nothing, True, 2000 ))
            ]
        , describe "neighbourhood (/api/slice/neighborhood)"
            [ test "decodes the focus, the nodes with their communities and the truncation flags" <|
                \_ ->
                    D.decodeString Slice.neighborhoodDecoder F.neighborhoodJson
                        |> Result.map
                            (\s ->
                                ( s.focus
                                , List.map .communityId s.nodes
                                , ( s.truncatedOut, s.truncatedIn, s.beyondDepth )
                                )
                            )
                        |> Expect.equal (Ok ( "mod_Auth", [ Just 483, Just 7 ], ( True, False, True ) ))
            ]
        , describe "errors"
            [ test "404 names the unknown id" <|
                \_ ->
                    Slice.errorFromStatus 404 F.notFoundBody
                        |> Expect.equal (Slice.NotFound "node not found: nope")
            , test "409 is a stale cursor" <|
                \_ ->
                    Slice.errorFromStatus 409 F.staleCursorBody
                        |> Expect.equal (Slice.StaleCursor "cursor was issued for a previous graph; restart paging")
            , test "a body without an error field still classifies by status" <|
                \_ ->
                    Slice.errorFromStatus 500 "oops"
                        |> Expect.equal (Slice.ServerError 500 "HTTP 500")
            ]
        , describe "bodies emitted by graphos serve (origin/main)"
            [ test "overview: totals, 44 derived aggregates, hash" <|
                \_ ->
                    D.decodeString Slice.overviewDecoder Server.overview
                        |> Result.map (\o -> ( ( o.nodeCount, o.edgeCount, o.communityCount ), ( List.length o.aggregates, o.derived ), o.graphHash ))
                        |> Expect.equal (Ok ( ( 16001, 37760, 44 ), ( 44, True ), "876a7e7d" ))
            , test "first community page: hubs first, N of M, cursor under the same hash" <|
                \_ ->
                    D.decodeString Slice.communityPageDecoder Server.communityFirst
                        |> Result.map
                            (\p ->
                                ( ( p.totalMembers, p.loadedThrough, p.nextCursor )
                                , List.map .id p.nodes
                                , ( List.length p.edges, p.graphHash )
                                )
                            )
                        |> Expect.equal (Ok ( ( 100, 3, Just "876a7e7d:3" ), [ "n4_0", "n4_47", "n4_93" ], ( 3, "876a7e7d" ) ))
            , test "last community page: no cursor, every member loaded" <|
                \_ ->
                    D.decodeString Slice.communityPageDecoder Server.communityLast
                        |> Result.map (\p -> ( p.nextCursor, p.loadedThrough, p.offset ))
                        |> Expect.equal (Ok ( Nothing, 100, 99 ))
            , test "a page size of 10^9 comes back capped at 2,000 and says so" <|
                \_ ->
                    D.decodeString Slice.communityPageDecoder Server.communityCapped
                        |> Result.map (\p -> ( p.size.requested, p.size.effective, p.size.capped ))
                        |> Expect.equal (Ok ( Just 1000000000, 2000, True ))
            , test "neighbourhood: focus first, node cap and per-direction flags" <|
                \_ ->
                    D.decodeString Slice.neighborhoodDecoder Server.neighborhood
                        |> Result.map (\s -> ( List.map .id s.nodes, s.nodeCap.effective, ( s.truncatedOut, s.truncatedIn ) ))
                        |> Expect.equal (Ok ( [ "mod_Auth", "n1_1", "n1_10" ], 3, ( True, True ) ))
            , test "404 body names the unknown node" <|
                \_ ->
                    Slice.errorFromStatus 404 Server.notFound
                        |> Expect.equal (Slice.NotFound "node not found: nope")
            , test "409 body is a stale cursor" <|
                \_ ->
                    Slice.errorFromStatus 409 Server.staleCursor
                        |> Expect.equal (Slice.StaleCursor "cursor was issued for a previous graph; restart paging")
            ]
        , describe "slice URLs"
            [ test "overview" <|
                \_ ->
                    Api.overviewUrl "http://localhost:8080/"
                        |> Expect.equal "http://localhost:8080/api/slice/overview"
            , test "same-origin overview" <|
                \_ -> Api.overviewUrl "" |> Expect.equal "/api/slice/overview"
            , test "community page with size and an encoded cursor" <|
                \_ ->
                    Api.communityUrl "http://h:1" { community = 483, size = 500, cursor = Just "ab:500:3" }
                        |> Expect.equal "http://h:1/api/slice/community?id=483&size=500&cursor=ab%3A500%3A3"
            , test "first community page has no cursor" <|
                \_ ->
                    Api.communityUrl "http://h:1" { community = 7, size = 200, cursor = Nothing }
                        |> Expect.equal "http://h:1/api/slice/community?id=7&size=200"
            , test "neighbourhood with an encoded node id" <|
                \_ ->
                    Api.neighborhoodUrl "http://h:1" { node = "src/a b.hs", depth = 1, limit = 200 }
                        |> Expect.equal "http://h:1/api/slice/neighborhood?id=src%2Fa%20b.hs&depth=1&limit=200"
            ]
        ]
