module PayloadTest exposing (suite)

{-| The payload-source seam (`Studio.Data.Payload`, Graphos
`progressive-graph-interface` 2.1–2.2): embedded mode requests nothing and
renders everything as before; remote mode boots from the aggregates alone,
fetches only the addressed slices, hubs-first pages with "N of M", and never
asks for the whole graph.
-}

import Expect
import Json.Decode as D
import SliceFixtures as F
import Studio.Api as Api
import Studio.Data.Payload as Payload exposing (Payload(..), Request(..))
import Studio.Data.Residency as Residency exposing (CommunityState(..))
import Studio.Navigation exposing (Position(..))
import Test exposing (Test, describe, test)


hash : String
hash =
    "h1"


fresh : Payload
fresh =
    Remote (Residency.empty hash)


withPage : Int -> Int -> Payload -> Payload
withPage cid members =
    Payload.mapStore (Residency.addCommunityPage (F.communityPage hash cid members))


{-| Apply what a position asks for as if every request were in flight.
-}
issue : Position -> Payload -> ( List Request, Payload )
issue pos payload =
    let
        reqs =
            Payload.requestsFor payload pos
    in
    ( reqs
    , Payload.mapStore (\s -> List.foldl (Payload.requestKey >> Residency.markInFlight) s reqs) payload
    )


urlOf : Request -> String
urlOf req =
    case req of
        FetchCommunity r ->
            Api.communityUrl "" { community = r.community, size = Payload.defaultPageSize, cursor = r.cursor }

        FetchNeighborhood nid ->
            Api.neighborhoodUrl "" { node = nid, depth = 1, limit = Payload.defaultNeighborhoodLimit }


suite : Test
suite =
    describe "Studio.Data.Payload"
        [ describe "embedded (today's interned payload)"
            [ test "never requests anything, at any position" <|
                \_ ->
                    [ Overview, Community 483, Node 483 "mod_Auth" ]
                        |> List.concatMap (Payload.requestsFor Embedded)
                        |> Expect.equal []
            , test "every community is resident and renders" <|
                \_ ->
                    ( Payload.communityState Embedded 483, Payload.renderable Embedded 483 )
                        |> Expect.equal ( Nothing, True )
            , test "has no next page" <|
                \_ -> Payload.nextPage Embedded 483 |> Expect.equal Nothing
            ]
        , describe "remote boot from the aggregates"
            [ test "the overview needs no slice" <|
                \_ -> Payload.requestsFor fresh Overview |> Expect.equal []
            , test "drilling into a community fetches its first page only" <|
                \_ ->
                    Payload.requestsFor fresh (Community 483)
                        |> Expect.equal [ FetchCommunity { community = 483, cursor = Nothing } ]
            , test "a slice in flight is not requested twice" <|
                \_ ->
                    let
                        ( _, inFlight ) =
                            issue (Community 483) fresh
                    in
                    ( Payload.requestsFor inFlight (Community 483), Payload.communityState inFlight 483 )
                        |> Expect.equal ( [], Just Loading )
            , test "a loading community does not render (no stale or stray nodes)" <|
                \_ ->
                    Tuple.second (issue (Community 483) fresh)
                        |> (\p -> Payload.renderable p 483)
                        |> Expect.equal False
            , test "a resident community needs nothing more" <|
                \_ ->
                    Payload.requestsFor (withPage 483 10 fresh) (Community 483) |> Expect.equal []
            , test "selecting a node in a resident community fetches its neighbourhood" <|
                \_ ->
                    Payload.requestsFor (withPage 483 10 fresh) (Node 483 "c483-0")
                        |> Expect.equal [ FetchNeighborhood "c483-0" ]
            ]
        , describe "deep-link restore"
            [ test "a fresh tab on community + node fetches the community first, nothing else" <|
                \_ ->
                    Payload.requestsFor fresh (Node 483 "mod_Auth")
                        |> Expect.equal [ FetchCommunity { community = 483, cursor = Nothing } ]
            , test "then, once the community is resident, the node's neighbourhood" <|
                \_ ->
                    let
                        ( first, afterFirst ) =
                            issue (Node 483 "mod_Auth") fresh

                        arrived =
                            withPage 483 500 afterFirst

                        ( second, afterSecond ) =
                            issue (Node 483 "mod_Auth") arrived
                    in
                    ( first ++ second, Payload.requestsFor afterSecond (Node 483 "mod_Auth") )
                        |> Expect.equal
                            ( [ FetchCommunity { community = 483, cursor = Nothing }, FetchNeighborhood "mod_Auth" ]
                            , []
                            )
            , test "no other community is requested along the way" <|
                \_ ->
                    let
                        ( first, afterFirst ) =
                            issue (Node 483 "mod_Auth") fresh

                        ( second, _ ) =
                            issue (Node 483 "mod_Auth") (withPage 483 500 afterFirst)

                        communities =
                            List.filterMap
                                (\r ->
                                    case r of
                                        FetchCommunity c ->
                                            Just c.community

                                        FetchNeighborhood _ ->
                                            Nothing
                                )
                                (first ++ second)
                    in
                    Expect.equal [ 483 ] communities
            ]
        , describe "paging (N of M loaded)"
            [ test "a partial community offers its next page by cursor" <|
                \_ ->
                    let
                        p =
                            Payload.mapStore
                                (Residency.addCommunityPage (F.syntheticPage hash 483 { from = 0, count = 500, total = 2000 }))
                                fresh
                    in
                    ( Payload.nextPage p 483
                    , Payload.communityState p 483 |> Maybe.map stateLabel
                    )
                        |> Expect.equal
                            ( Just (FetchCommunity { community = 483, cursor = Just "h1:500" })
                            , Just "500 of 2000"
                            )
            , test "two of five pages say 800 of 2,000 loaded" <|
                \_ ->
                    fresh
                        |> Payload.mapStore (Residency.addCommunityPage (F.syntheticPage hash 483 { from = 0, count = 400, total = 2000 }))
                        |> Payload.mapStore (Residency.addCommunityPage (F.syntheticPage hash 483 { from = 400, count = 400, total = 2000 }))
                        |> (\p -> Payload.communityState p 483 |> Maybe.map stateLabel)
                        |> Expect.equal (Just "800 of 2000")
            , test "a complete community has no next page" <|
                \_ ->
                    Payload.nextPage (withPage 483 10 fresh) 483 |> Expect.equal Nothing
            , test "the next page is not offered twice while it loads" <|
                \_ ->
                    fresh
                        |> Payload.mapStore (Residency.addCommunityPage (F.syntheticPage hash 483 { from = 0, count = 500, total = 2000 }))
                        |> Payload.mapStore (Residency.markInFlight (Residency.CommunitySlice 483))
                        |> (\p -> Payload.nextPage p 483)
                        |> Expect.equal Nothing
            ]
        , describe "no full-graph request"
            [ test "every request a session can issue is a bounded slice URL" <|
                \_ ->
                    let
                        positions =
                            [ Overview, Community 483, Node 483 "mod_Auth", Community 7, Node 7 "doc_readme" ]

                        walk ( reqs, payload ) pos =
                            let
                                ( more, next ) =
                                    issue pos payload
                            in
                            ( reqs ++ more, Payload.mapStore (\s -> List.foldl addFor s more) next )

                        addFor req s =
                            case req of
                                FetchCommunity r ->
                                    Residency.addCommunityPage (F.communityPage hash r.community 3) s

                                FetchNeighborhood _ ->
                                    s

                        ( all, _ ) =
                            List.foldl (\pos acc -> walk acc pos) ( [], fresh ) (positions ++ positions)

                        urls =
                            List.map urlOf all
                    in
                    Expect.all
                        [ \us -> Expect.equal True (List.all (String.startsWith "/api/slice/") us)
                        , \us -> Expect.equal False (List.any (String.contains "graph.json") us)
                        , \us -> Expect.equal False (List.isEmpty us)
                        ]
                        urls
            , test "the decoded overview carries no node or edge" <|
                \_ ->
                    D.decodeString (D.field "nodes" D.value) F.overviewJson
                        |> Result.toMaybe
                        |> Expect.equal Nothing
            ]
        ]


stateLabel : CommunityState -> String
stateLabel state =
    case state of
        Partial p ->
            String.fromInt p.loadedThrough ++ " of " ++ String.fromInt p.totalMembers

        Complete p ->
            "complete " ++ String.fromInt p.totalMembers

        Loading ->
            "loading"

        NotLoaded ->
            "not loaded"
