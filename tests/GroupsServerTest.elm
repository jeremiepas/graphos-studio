module GroupsServerTest exposing (suite)

{-| Groups over the server's evaluation (Graphos `progressive-graph-interface`
4.2–4.3): precedence and reorder with server membership, isolate ∧ facet,
hide, counts and presence for regions never loaded, the group endpoints' wire
format, validation, and the group-set round-trips.
-}

import Dict
import Expect
import Json.Decode as D
import Json.Encode as E
import ServerFixtures as Server
import Set
import SliceFixtures as F
import Studio.Api as Api
import Studio.Data.Graph as Graph
import Studio.Groups as Groups exposing (Group)
import Test exposing (Test, describe, test)


orange : String
orange =
    "#ff8800"


grey : String
grey =
    "#888888"


auth : Group
auth =
    Groups.newGroup "auth" "auth token" orange


tests : Group
tests =
    Groups.newGroup "tests" "spec test" grey


{-| Resident membership as the per-group resolves reported it. -}
members : Groups.Membership
members =
    Groups.serverMembership
        (Dict.fromList
            [ ( Groups.memberKey auth, Set.fromList [ "fn_verifyToken", "mod_Auth", "doc_auth" ] )
            , ( Groups.memberKey tests, Set.fromList [ "fn_verifyToken", "spec_Auth" ] )
            ]
        )


codeNode : String -> ( Graph.Node, String )
codeNode nid =
    ( F.node 483 nid, "code" )


docNode : String -> ( Graph.Node, String )
docNode nid =
    let
        n =
            F.node 483 nid
    in
    ( { n | fileType = Graph.DocFile }, "doc" )


drillDown : List ( Graph.Node, String )
drillDown =
    [ codeNode "fn_verifyToken", codeNode "mod_Auth", docNode "doc_auth", codeNode "spec_Auth", codeNode "fn_other" ]


colours : List Group -> List String -> List ( String, Maybe String )
colours groups facets =
    Groups.paint members groups facets drillDown
        |> List.map (\( n, g ) -> ( n.id, Maybe.map .color g ))


colourOf : String -> List ( String, Maybe String ) -> Maybe (Maybe String)
colourOf nid =
    List.filter (\( id, _ ) -> id == nid) >> List.head >> Maybe.map Tuple.second


resolveJson : String
resolveJson =
    """
{
  "graph_hash": "9f2c4e7a1b3d5f60aa",
  "groups": [
    { "index": 0, "name": "auth", "color": "#ff8800", "query": "auth token",
      "matches": 3000, "effective": 3000,
      "community_counts": [ { "community": 483, "count": 2800 }, { "community": 9, "count": 200 } ],
      "evaluated": true },
    { "index": 1, "name": "tests", "color": "#888888", "query": "spec test",
      "matches": 41, "effective": 0, "community_counts": [], "evaluated": true }
  ],
  "assignments": { "fn_verifyToken": 0, "fn_other": null },
  "unknown_ids": [ "gone" ],
  "truncated": { "node_ids": false, "match_budget": false }
}
"""


evaluateJson : String
evaluateJson =
    """
{
  "graph_hash": "9f2c4e7a1b3d5f60aa",
  "query": "auth token",
  "scope": null,
  "totals": { "members": 3000, "communities": 3 },
  "community_counts": [ { "community": 483, "count": 2800 }, { "community": 9, "count": 199 },
                        { "community": null, "count": 1 } ],
  "page": { "offset": 0, "size": { "requested": 1, "effective": 1, "capped": false }, "returned": 1 },
  "members": [ { "id": "mod_Auth", "community": 483, "score": 2.5 } ],
  "truncated": { "page_size": false, "more_pages": true },
  "next_cursor": "9f2c4e7a1b3d5f60:1"
}
"""


suite : Test
suite =
    describe "groups over server evaluation"
        [ describe "first match wins (server membership)"
            [ test "a node in two groups takes the first group's colour" <|
                \_ ->
                    colours [ auth, tests ] []
                        |> colourOf "fn_verifyToken"
                        |> Expect.equal (Just (Just orange))
            , test "moving the second group up re-colours it at once" <|
                \_ ->
                    colours [ tests, auth ] []
                        |> colourOf "fn_verifyToken"
                        |> Expect.equal (Just (Just grey))
            , test "a node in no group keeps the community colour" <|
                \_ ->
                    colours [ auth, tests ] []
                        |> colourOf "fn_other"
                        |> Expect.equal (Just Nothing)
            ]
        , describe "hide and isolate"
            [ test "hide drops the members a group wins, not those another group wins" <|
                \_ ->
                    colours [ { auth | hidden = True }, tests ] []
                        |> List.map Tuple.first
                        |> Expect.equal [ "spec_Auth", "fn_other" ]
            , test "isolate keeps only the members of isolated groups" <|
                \_ ->
                    colours [ { auth | isolated = True }, tests ] []
                        |> List.map Tuple.first
                        |> Expect.equal [ "fn_verifyToken", "mod_Auth", "doc_auth" ]
            , test "isolate ∧ code facet: only members that are code" <|
                \_ ->
                    colours [ { auth | isolated = True }, tests ] [ "code" ]
                        |> List.map Tuple.first
                        |> Expect.equal [ "fn_verifyToken", "mod_Auth" ]
            , test "local membership paints exactly as before for a file graph" <|
                \_ ->
                    Groups.paint Groups.localMembership
                        [ Groups.newGroup "a" "verify" orange ]
                        []
                        [ codeNode "fn_verifyToken", codeNode "fn_other" ]
                        |> List.map (\( n, g ) -> ( n.id, Maybe.map .name g ))
                        |> Expect.equal [ ( "fn_verifyToken", Just "a" ), ( "fn_other", Nothing ) ]
            ]
        , describe "counts for unloaded regions"
            [ test "evaluate gives the whole-graph total, not the resident count" <|
                \_ ->
                    D.decodeString Groups.evaluationDecoder evaluateJson
                        |> Result.map (\ev -> ( ev.total, Dict.toList ev.communities ))
                        |> Expect.equal (Ok ( 3000, [ ( 9, 199 ), ( 483, 2800 ) ] ))
            , test "the overview marks every community with members, loaded or not" <|
                \_ ->
                    D.decodeString Groups.evaluationDecoder evaluateJson
                        |> Result.map (\ev -> Groups.presence [ auth ] (Dict.singleton (Groups.memberKey auth) ev))
                        |> Expect.equal (Ok (Dict.fromList [ ( 9, orange ), ( 483, orange ) ]))
            , test "presence follows panel order and skips hidden groups" <|
                \_ ->
                    let
                        evals =
                            Dict.fromList
                                [ ( Groups.memberKey auth, { graphHash = "h", total = 2, communities = Dict.fromList [ ( 1, 1 ), ( 2, 1 ) ] } )
                                , ( Groups.memberKey tests, { graphHash = "h", total = 1, communities = Dict.fromList [ ( 2, 1 ) ] } )
                                ]
                    in
                    ( Groups.presence [ tests, auth ] evals
                    , Groups.presence [ { tests | hidden = True }, auth ] evals
                    )
                        |> Expect.equal
                            ( Dict.fromList [ ( 1, orange ), ( 2, grey ) ]
                            , Dict.fromList [ ( 1, orange ), ( 2, orange ) ]
                            )
            , test "while a group is isolated, only isolated groups mark the overview" <|
                \_ ->
                    let
                        evals =
                            Dict.fromList
                                [ ( Groups.memberKey auth, { graphHash = "h", total = 1, communities = Dict.fromList [ ( 1, 1 ) ] } )
                                , ( Groups.memberKey tests, { graphHash = "h", total = 1, communities = Dict.fromList [ ( 2, 1 ) ] } )
                                ]
                    in
                    Groups.presence [ { auth | isolated = True }, tests ] evals
                        |> Expect.equal (Dict.fromList [ ( 1, orange ) ])
            ]
        , describe "resolve (POST /api/groups/resolve)"
            [ test "decodes raw and effective counts, assignments and unknown ids" <|
                \_ ->
                    D.decodeString Groups.resolutionDecoder resolveJson
                        |> Result.map
                            (\r ->
                                ( List.map (\g -> ( g.matches, g.effective )) r.groups
                                , Dict.toList r.assignments
                                , r.unknownIds
                                )
                            )
                        |> Expect.equal
                            (Ok
                                ( [ ( 3000, 3000 ), ( 41, 0 ) ]
                                , [ ( "fn_other", Nothing ), ( "fn_verifyToken", Just 0 ) ]
                                , [ "gone" ]
                                )
                            )
            , test "the request body carries the ordered groups and the node ids" <|
                \_ ->
                    Api.resolveBody [ auth ] [ "a", "b" ]
                        |> E.encode 0
                        |> Expect.equal
                            """{"groups":[{"name":"auth","query":"auth token","color":"#ff8800","hidden":false,"isolated":false}],"node_ids":["a","b"]}"""
            , test "evaluate asks for one member and carries the scope" <|
                \_ ->
                    Api.evaluateGroupUrl "http://h:1" { auth | scope = Just "src/**" }
                        |> Expect.equal "http://h:1/api/groups/evaluate?q=auth%20token&size=1&scope=src%2F**"
            ]
        , describe "bodies emitted by graphos serve (origin/main)"
            [ test "evaluate: whole-graph total and per-community counts" <|
                \_ ->
                    D.decodeString Groups.evaluationDecoder Server.groupEvaluate
                        |> Result.map (\ev -> ( ev.total, Dict.get 0 ev.communities, Dict.size ev.communities ))
                        |> Expect.equal (Ok ( 320, Just 120, 44 ))
            , test "resolve: raw and effective counts, winners, unknown ids" <|
                \_ ->
                    D.decodeString Groups.resolutionDecoder Server.groupResolve
                        |> Result.map
                            (\r ->
                                ( List.map (\g -> ( g.matches, g.effective )) r.groups
                                , Dict.toList r.assignments
                                , ( r.unknownIds, r.idsTruncated, r.budgetHit )
                                )
                            )
                        |> Expect.equal
                            (Ok
                                ( [ ( 320, 320 ), ( 496, 177 ) ]
                                , [ ( "n4_0", Just 0 ), ( "n4_1", Nothing ), ( "n4_70", Just 1 ) ]
                                , ( [ "gone" ], False, False )
                                )
                            )
            ]
        , describe "validation (the server's rules)"
            [ test "a valid set passes" <|
                \_ -> Groups.validate [ auth, tests ] |> Expect.equal (Ok [ auth, tests ])
            , test "a non-hex colour is refused" <|
                \_ ->
                    Groups.validate [ { auth | color = "orange" } ]
                        |> Result.toMaybe
                        |> Expect.equal Nothing
            , test "duplicate names are refused" <|
                \_ ->
                    Groups.validate [ auth, { tests | name = "auth" } ]
                        |> Expect.equal (Err "group names must be unique")
            , test "a query without a term longer than two characters is refused" <|
                \_ ->
                    Groups.validate [ { auth | query = "a an" } ]
                        |> Result.toMaybe
                        |> Expect.equal Nothing
            , test "#rgb is accepted" <|
                \_ ->
                    Groups.validate [ { auth | color = "#f80" } ]
                        |> Result.map (List.map .color)
                        |> Expect.equal (Ok [ "#f80" ])
            ]
        , describe "persistence and portability"
            [ test "reload: three groups come back in order with colours and flags" <|
                \_ ->
                    let
                        three =
                            [ auth, { tests | hidden = True }, { auth | name = "auth2", isolated = True, scope = Just "src/**" } ]
                    in
                    Groups.encodeSet three
                        |> E.encode 0
                        |> D.decodeString D.value
                        |> Result.mapError D.errorToString
                        |> Result.andThen (Groups.decodeSet >> Result.mapError D.errorToString)
                        |> Expect.equal (Ok three)
            , test "an export is a version-1 document stamped with the graph hash" <|
                \_ ->
                    Groups.encodeSetFor (Just "9f2c") [ auth ]
                        |> D.decodeValue (D.map2 Tuple.pair (D.field "version" D.int) (D.field "graph_hash" D.string))
                        |> Expect.equal (Ok ( 1, "9f2c" ))
            , test "a set exported by the server imports with the same order and colours" <|
                \_ ->
                    """{"version":1,"graph_hash":"9f2c","groups":[
                        {"name":"tests","query":"spec test","color":"#888888","hidden":false,"isolated":false},
                        {"name":"auth","query":"auth token","color":"#ff8800","hidden":true,"isolated":false,"scope":"src/**"}]}"""
                        |> D.decodeString D.value
                        |> Result.mapError D.errorToString
                        |> Result.andThen (Groups.decodeSet >> Result.mapError D.errorToString)
                        |> Result.map (List.map (\g -> ( g.name, g.color, g.scope )))
                        |> Expect.equal (Ok [ ( "tests", grey, Nothing ), ( "auth", orange, Just "src/**" ) ])
            , test "a document of another version is refused" <|
                \_ ->
                    E.object [ ( "version", E.int 2 ), ( "groups", E.list identity [] ) ]
                        |> Groups.decodeSet
                        |> Result.toMaybe
                        |> Expect.equal Nothing
            , test "membership keys ignore name, colour and order" <|
                \_ ->
                    Groups.memberKey { auth | name = "x", color = grey, hidden = True }
                        |> Expect.equal (Groups.memberKey auth)
            ]
        ]
