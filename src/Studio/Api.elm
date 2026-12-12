module Studio.Api exposing
    ( Capabilities
    , Overview
    , communityUrl
    , evaluateGroup
    , evaluateGroupUrl
    , fetchCommunityPage
    , fetchGroupSet
    , fetchGraphString
    , fetchNeighborhood
    , fetchOverview
    , groupCount
    , isSliceProbeOk
    , mutate
    , neighborhoodUrl
    , noCapabilities
    , overviewDecoder
    , overviewUrl
    , probeQuery
    , probeSlices
    , resolveBody
    , resolveGroups
    , saveGroupSet
    )

{-| The `graphos serve` client (`studio-data-sources`): capability probing at
connect time, graph fetch for the legacy path, `/api/cypher/mutate` for
connected editing, `/api/query` for server-assisted group counts.

The slice endpoints (`progressive-graph-interface`: `/api/slice/overview`,
`/api/slice/community`, `/api/slice/neighborhood`) are probed at connect time;
a server without them routes through the legacy full-fetch path.

-}

import Http
import Json.Decode as D
import Json.Encode as E
import Studio.Data.Slice as Slice
import Studio.Groups as Groups
import Url
import Url.Builder as Builder



-- CAPABILITIES


type alias Capabilities =
    { query : Bool
    , slices : Bool
    }


noCapabilities : Capabilities
noCapabilities =
    { query = False, slices = False }


{-| Does /api/query answer? (Existing servers: yes under `graphos serve`.) -}
probeQuery : String -> (Bool -> msg) -> Cmd msg
probeQuery origin toMsg =
    Http.get
        { url = origin ++ "/api/query?q=__studio_probe__&budget=1"
        , expect = Http.expectWhatever (\r -> toMsg (isOk r))
        }


{-| Does the slice API exist? The probe is the overview itself, so a server
that has it boots without a second request.
-}
probeSlices : String -> (Maybe Overview -> msg) -> Cmd msg
probeSlices origin toMsg =
    Http.get
        { url = overviewUrl origin
        , expect =
            Http.expectJson
                (\result ->
                    if isSliceProbeOk result then
                        toMsg (Result.toMaybe result)

                    else
                        toMsg Nothing
                )
                overviewDecoder
        }


{-| Did the /api/slice/overview probe report the slice API available? Only a
body that decodes as an Overview counts; both HTTP failures and a malformed
(undecodable) body are `Err`, so they report NOT available. Pure + tested. -}
isSliceProbeOk : Result Http.Error Overview -> Bool
isSliceProbeOk result =
    case result of
        Ok _ ->
            True

        Err _ ->
            False


isOk : Result Http.Error () -> Bool
isOk r =
    case r of
        Ok _ ->
            True

        Err _ ->
            False



-- GRAPH FETCH (legacy connected path)


fetchGraphString : String -> (Result String String -> msg) -> Cmd msg
fetchGraphString origin toMsg =
    Http.get
        { url = origin ++ "/graph.json"
        , expect =
            Http.expectStringResponse toMsg
                (\resp ->
                    case resp of
                        Http.GoodStatus_ _ body ->
                            Ok body

                        Http.BadStatus_ meta _ ->
                            Err ("graph.json: HTTP " ++ String.fromInt meta.statusCode)

                        Http.NetworkError_ ->
                            Err "network error — is graphos serve running?"

                        Http.Timeout_ ->
                            Err "timeout fetching graph.json"

                        Http.BadUrl_ u ->
                            Err ("bad URL: " ++ u)
                )
        }



-- SLICE API (progressive-graph-interface, `graph-slice-api`)


{-| The overview the slice API serves (`Studio.Data.Slice.Overview`). -}
type alias Overview =
    Slice.Overview


overviewDecoder : D.Decoder Overview
overviewDecoder =
    Slice.overviewDecoder


{-| Join an origin and a path without doubling the slash. `""` is the page's
own origin (the Studio served by `graphos serve --frontend-dir`).
-}
endpoint : String -> List String -> List Builder.QueryParameter -> String
endpoint origin path params =
    (if String.endsWith "/" origin then
        String.dropRight 1 origin

     else
        origin
    )
        ++ Builder.absolute path params


overviewUrl : String -> String
overviewUrl origin =
    endpoint origin [ "api", "slice", "overview" ] []


{-| One community page: `size` is the client's page size (the server clamps it
to its hard cap and says so); `cursor` resumes a walk.
-}
communityUrl : String -> { community : Int, size : Int, cursor : Maybe String } -> String
communityUrl origin r =
    endpoint origin
        [ "api", "slice", "community" ]
        ([ Builder.int "id" r.community, Builder.int "size" r.size ]
            ++ (case r.cursor of
                    Just c ->
                        [ Builder.string "cursor" c ]

                    Nothing ->
                        []
               )
        )


neighborhoodUrl : String -> { node : String, depth : Int, limit : Int } -> String
neighborhoodUrl origin r =
    endpoint origin
        [ "api", "slice", "neighborhood" ]
        [ Builder.string "id" r.node, Builder.int "depth" r.depth, Builder.int "limit" r.limit ]


fetchOverview : String -> (Result Slice.Error Overview -> msg) -> Cmd msg
fetchOverview origin toMsg =
    Http.get { url = overviewUrl origin, expect = expectSlice toMsg overviewDecoder }


fetchCommunityPage : String -> { community : Int, size : Int, cursor : Maybe String } -> (Result Slice.Error Slice.CommunityPage -> msg) -> Cmd msg
fetchCommunityPage origin r toMsg =
    Http.get { url = communityUrl origin r, expect = expectSlice toMsg Slice.communityPageDecoder }


fetchNeighborhood : String -> { node : String, depth : Int, limit : Int } -> (Result Slice.Error Slice.Neighborhood -> msg) -> Cmd msg
fetchNeighborhood origin r toMsg =
    Http.get { url = neighborhoodUrl origin r, expect = expectSlice toMsg Slice.neighborhoodDecoder }


{-| Decode a 2xx body; classify everything else (404 unknown id, 409 stale
cursor, ...) from the status and the `error` field.
-}
expectSlice : (Result Slice.Error a -> msg) -> D.Decoder a -> Http.Expect msg
expectSlice toMsg decoder =
    Http.expectStringResponse toMsg
        (\resp ->
            case resp of
                Http.GoodStatus_ _ body ->
                    D.decodeString decoder body
                        |> Result.mapError (D.errorToString >> String.left 160 >> Slice.BadBody)

                Http.BadStatus_ meta body ->
                    Err (Slice.errorFromStatus meta.statusCode body)

                Http.NetworkError_ ->
                    Err Slice.Network

                Http.Timeout_ ->
                    Err Slice.Timeout

                Http.BadUrl_ u ->
                    Err (Slice.BadBody ("bad URL: " ++ u))
        )



-- QUERY GROUPS (progressive-graph-interface `query-groups`)


{-| One group's whole-graph total and per-community counts; `size=1` keeps the
member page to one id (the counts are not paged).
-}
evaluateGroupUrl : String -> Groups.Group -> String
evaluateGroupUrl origin g =
    endpoint origin
        [ "api", "groups", "evaluate" ]
        ([ Builder.string "q" g.query, Builder.int "size" 1 ]
            ++ (case g.scope of
                    Just sc ->
                        [ Builder.string "scope" sc ]

                    Nothing ->
                        []
               )
        )


evaluateGroup : String -> Groups.Group -> (Result Slice.Error Groups.Evaluation -> msg) -> Cmd msg
evaluateGroup origin g toMsg =
    Http.get
        { url = evaluateGroupUrl origin g
        , expect = expectSlice toMsg Groups.evaluationDecoder
        }


{-| The resolve body: the ordered groups and the node ids whose winning group
is wanted (the server keeps at most 5,000 and says so).
-}
resolveBody : List Groups.Group -> List String -> E.Value
resolveBody groups nodeIds =
    E.object
        [ ( "groups", Groups.encodeGroups groups )
        , ( "node_ids", E.list E.string nodeIds )
        ]


{-| `POST /api/groups/resolve`, declared `application/json` as the server
requires.
-}
resolveGroups : String -> List Groups.Group -> List String -> (Result Slice.Error Groups.Resolution -> msg) -> Cmd msg
resolveGroups origin groups nodeIds toMsg =
    Http.post
        { url = endpoint origin [ "api", "groups", "resolve" ] []
        , body = Http.jsonBody (resolveBody groups nodeIds)
        , expect = expectSlice toMsg Groups.resolutionDecoder
        }


{-| The group set saved beside the served graph.json (an empty set when none
was saved).
-}
fetchGroupSet : String -> (Result Slice.Error (List Groups.Group) -> msg) -> Cmd msg
fetchGroupSet origin toMsg =
    Http.get
        { url = endpoint origin [ "api", "groups" ] []
        , expect =
            expectSlice toMsg
                (D.value
                    |> D.andThen
                        (\v ->
                            case Groups.decodeSet v of
                                Ok gs ->
                                    D.succeed gs

                                Err e ->
                                    D.fail (D.errorToString e)
                        )
                )
        }


{-| `PUT /api/groups`: save (import) a set on the server, with the API token
(`X-API-Key`) when one is given. Answers the number of groups saved.
-}
saveGroupSet : String -> String -> List Groups.Group -> (Result Slice.Error Int -> msg) -> Cmd msg
saveGroupSet origin token groups toMsg =
    Http.request
        { method = "PUT"
        , headers =
            if String.trim token == "" then
                []

            else
                [ Http.header "X-API-Key" (String.trim token) ]
        , url = endpoint origin [ "api", "groups" ] []
        , body = Http.jsonBody (Groups.encodeSet groups)
        , expect = expectSlice toMsg (D.field "groups" D.int)
        , timeout = Nothing
        , tracker = Nothing
        }



-- MUTATION


mutate : String -> String -> (Result String () -> msg) -> Cmd msg
mutate origin cypherQuery toMsg =
    Http.post
        { url = origin ++ "/api/cypher/mutate"
        , body =
            Http.jsonBody
                (E.object
                    [ ( "query", E.string cypherQuery )
                    , ( "persist", E.bool True )
                    ]
                )
        , expect =
            Http.expectStringResponse toMsg
                (\resp ->
                    case resp of
                        Http.GoodStatus_ _ body ->
                            case D.decodeString (D.field "error" D.string) body of
                                Ok serverErr ->
                                    Err serverErr

                                Err _ ->
                                    Ok ()

                        Http.BadStatus_ meta body ->
                            case D.decodeString (D.field "error" D.string) body of
                                Ok serverErr ->
                                    Err serverErr

                                Err _ ->
                                    Err ("mutation rejected: HTTP " ++ String.fromInt meta.statusCode)

                        Http.NetworkError_ ->
                            Err "network error during mutation"

                        Http.Timeout_ ->
                            Err "mutation timed out"

                        Http.BadUrl_ u ->
                            Err ("bad URL: " ++ u)
                )
        }



-- SERVER-ASSISTED GROUP COUNTS
--
-- /api/query gives an approximate server-side count for a group query.


groupCount : String -> String -> (Result String Int -> msg) -> Cmd msg
groupCount origin query toMsg =
    Http.get
        { url = origin ++ "/api/query?q=" ++ Url.percentEncode query ++ "&budget=2000"
        , expect =
            Http.expectJson
                (\r -> toMsg (Result.mapError (\_ -> "query failed") r))
                (D.oneOf
                    [ D.field "nodes" (D.list D.value) |> D.map List.length
                    , D.succeed 0
                    ]
                )
        }
