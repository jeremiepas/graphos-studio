module Studio.Data.Slice exposing
    ( Bridge
    , CommunityPage
    , Error(..)
    , Neighborhood
    , Overview
    , PageSize
    , communityPageDecoder
    , edgeId
    , errorFromStatus
    , errorMessage
    , neighborhoodDecoder
    , overviewDecoder
    , sliceNodeDecoder
    )

{-| The wire contract of the `graph-slice-api` served by `graphos serve`
(Graphos change `progressive-graph-interface`, `Graphos.UseCase.Query.Slice`):

  - `GET /api/slice/overview` — aggregates, graph totals and the graph hash; no
    node or edge object.
  - `GET /api/slice/community?id=&size=&cursor=` — one community page, members
    degree-descending (hubs first), internal edges served once, bridges as
    target-community counts only, `totals.members`, `page.loaded_through`,
    `page.size.effective`, `truncated.page_size` and `next_cursor` (absent on
    the last page).
  - `GET /api/slice/neighborhood?id=&depth=&limit=` — a capped BFS with
    per-direction truncation flags.

Every response carries `graph_hash`. Errors are JSON objects with an `error`
field: 404 for an unknown community or node, 400 for a bad parameter, 409 for
a cursor issued against a previous graph hash. Pure: decoders and the error
classification only; the requests live in `Studio.Api`.

-}

import Json.Decode as D
import Studio.Data.Graph as Graph



-- OVERVIEW


{-| Aggregates + totals + hash: the only data a remote-mode boot needs.
`derived` is true when the served graph.json had no `community_aggregates`
and the server derived them (no bridge counts).
-}
type alias Overview =
    { graphHash : String
    , nodeCount : Int
    , edgeCount : Int
    , communityCount : Int
    , aggregates : List Graph.Aggregate
    , derived : Bool
    }


overviewDecoder : D.Decoder Overview
overviewDecoder =
    D.map6 Overview
        (D.field "graph_hash" D.string)
        (D.at [ "totals", "nodes" ] D.int)
        (D.at [ "totals", "edges" ] D.int)
        (D.at [ "totals", "communities" ] D.int)
        (D.field "aggregates" (D.list Graph.aggregateDecoder))
        (D.oneOf
            [ D.field "aggregates_source" D.string |> D.map ((==) "derived")
            , D.succeed False
            ]
        )



-- PAGE SIZE


{-| A requested size resolved by the server against its default and hard cap.
`capped` is true when the request exceeded the cap (`truncated.page_size`).
-}
type alias PageSize =
    { requested : Maybe Int
    , effective : Int
    , capped : Bool
    }


pageSizeDecoder : D.Decoder PageSize
pageSizeDecoder =
    D.map3 PageSize
        (D.oneOf [ D.field "requested" (D.nullable D.int), D.succeed Nothing ])
        (D.field "effective" D.int)
        (D.oneOf [ D.field "capped" D.bool, D.succeed False ])



-- NODES AND EDGES


{-| A slice node (`SliceNode`) as a contract node. The slice carries no line
end, signature or extra; `community` and `degree` are always present.
-}
sliceNodeDecoder : D.Decoder Graph.Node
sliceNodeDecoder =
    D.map8
        (\id label ft sf line cid kind ( degree, bridge ) ->
            { id = id
            , label = label
            , fileType = ft
            , sourceFile = sf
            , lineStart = line
            , lineEnd = Nothing
            , signature = Nothing
            , communityId = cid
            , kind = kind
            , degree = Just degree
            , isBridge = Just bridge
            , extra = Nothing
            }
        )
        (D.field "id" D.string)
        (D.field "label" D.string)
        (D.field "file_type" fileTypeDecoder)
        (D.oneOf [ D.field "source_file" D.string, D.succeed "" ])
        (optional "line" D.int)
        (optional "community" D.int)
        (optional "kind" D.string)
        (D.map2 Tuple.pair
            (D.oneOf [ D.field "degree" D.int, D.succeed 0 ])
            (D.oneOf [ D.field "is_bridge" D.bool, D.succeed False ])
        )


fileTypeDecoder : D.Decoder Graph.FileType
fileTypeDecoder =
    D.string
        |> D.andThen
            (\s ->
                case Graph.fileTypeFromString s of
                    Just ft ->
                        D.succeed ft

                    Nothing ->
                        D.fail ("Unknown file type: " ++ s)
            )


{-| Slice edges carry no id: the server keys edges by (source, target), so the
pair plus the relation is a stable identity across pages and slices.
-}
edgeId : String -> String -> String -> String
edgeId source target relation =
    source ++ "|" ++ relation ++ "|" ++ target


sliceEdgeDecoder : D.Decoder Graph.Edge
sliceEdgeDecoder =
    D.map4
        (\s t r w ->
            { id = edgeId s t r
            , source = s
            , target = t
            , relation = r
            , weight = w
            , confidence = Nothing
            , extra = Nothing
            }
        )
        (D.field "source" D.string)
        (D.field "target" D.string)
        (D.field "relation" D.string)
        (optional "weight" D.float)


optional : String -> D.Decoder a -> D.Decoder (Maybe a)
optional name d =
    D.oneOf [ D.field name (D.nullable d), D.succeed Nothing ]



-- COMMUNITY PAGE


{-| Links from a returned member towards another community: the foreign nodes
are not served, only their community and the neighbour count.
-}
type alias Bridge =
    { source : String
    , community : Maybe Int
    , count : Int
    }


type alias CommunityPage =
    { graphHash : String
    , community : Int
    , totalMembers : Int
    , totalInternalEdges : Int
    , offset : Int
    , size : PageSize
    , loadedThrough : Int
    , nodes : List Graph.Node
    , edges : List Graph.Edge
    , bridges : List Bridge
    , nextCursor : Maybe String
    , edgesTruncated : Bool
    }


communityPageDecoder : D.Decoder CommunityPage
communityPageDecoder =
    D.map8
        (\hash cid ( members, internal ) ( offset, size, through ) nodes edges bridges ( next, edgesTrunc ) ->
            { graphHash = hash
            , community = cid
            , totalMembers = members
            , totalInternalEdges = internal
            , offset = offset
            , size = size
            , loadedThrough = through
            , nodes = nodes
            , edges = edges
            , bridges = bridges
            , nextCursor = next
            , edgesTruncated = edgesTrunc
            }
        )
        (D.field "graph_hash" D.string)
        (D.field "community" D.int)
        (D.field "totals"
            (D.map2 Tuple.pair
                (D.field "members" D.int)
                (D.oneOf [ D.field "internal_edges" D.int, D.succeed 0 ])
            )
        )
        (D.field "page"
            (D.map3 (\a b c -> ( a, b, c ))
                (D.oneOf [ D.field "offset" D.int, D.succeed 0 ])
                (D.field "size" pageSizeDecoder)
                (D.field "loaded_through" D.int)
            )
        )
        (D.field "nodes" (D.list sliceNodeDecoder))
        (D.field "edges" (D.list sliceEdgeDecoder))
        (D.oneOf [ D.field "bridges" (D.list bridgeDecoder), D.succeed [] ])
        (D.map2 Tuple.pair
            (optional "next_cursor" D.string)
            (D.oneOf [ D.at [ "truncated", "edges" ] D.bool, D.succeed False ])
        )


bridgeDecoder : D.Decoder Bridge
bridgeDecoder =
    D.map3 Bridge
        (D.field "source" D.string)
        (optional "community" D.int)
        (D.oneOf [ D.field "count" D.int, D.succeed 1 ])



-- NEIGHBORHOOD


type alias Neighborhood =
    { graphHash : String
    , focus : String
    , depth : PageSize
    , nodeCap : PageSize
    , nodes : List Graph.Node
    , edges : List Graph.Edge
    , truncatedOut : Bool
    , truncatedIn : Bool
    , beyondDepth : Bool
    }


neighborhoodDecoder : D.Decoder Neighborhood
neighborhoodDecoder =
    D.map7
        (\hash focus depth cap nodes edges ( tOut, tIn, beyond ) ->
            { graphHash = hash
            , focus = focus
            , depth = depth
            , nodeCap = cap
            , nodes = nodes
            , edges = edges
            , truncatedOut = tOut
            , truncatedIn = tIn
            , beyondDepth = beyond
            }
        )
        (D.field "graph_hash" D.string)
        (D.field "node" D.string)
        (D.field "depth" pageSizeDecoder)
        (D.field "node_cap" pageSizeDecoder)
        (D.field "nodes" (D.list sliceNodeDecoder))
        (D.field "edges" (D.list sliceEdgeDecoder))
        (D.field "truncated"
            (D.map3 (\a b c -> ( a, b, c ))
                (D.oneOf [ D.field "out" D.bool, D.succeed False ])
                (D.oneOf [ D.field "in" D.bool, D.succeed False ])
                (D.oneOf [ D.field "beyond_depth" D.bool, D.succeed False ])
            )
        )



-- ERRORS


{-| Why a slice request failed. `StaleCursor` (409) and `NotFound` (404) are
answers the viewer acts on; the rest become an error toast with a retry.
-}
type Error
    = NotFound String
    | StaleCursor String
    | BadRequest String
    | ServerError Int String
    | Network
    | Timeout
    | BadBody String


{-| Classify a non-2xx answer from its status and body (`{"error": ...}`).
-}
errorFromStatus : Int -> String -> Error
errorFromStatus status body =
    let
        message =
            D.decodeString (D.field "error" D.string) body
                |> Result.withDefault ("HTTP " ++ String.fromInt status)
    in
    if status == 404 then
        NotFound message

    else if status == 409 then
        StaleCursor message

    else if status == 400 then
        BadRequest message

    else
        ServerError status message


errorMessage : Error -> String
errorMessage err =
    case err of
        NotFound m ->
            m

        StaleCursor m ->
            m

        BadRequest m ->
            m

        ServerError status m ->
            m ++ " (HTTP " ++ String.fromInt status ++ ")"

        Network ->
            "network error — is graphos serve running?"

        Timeout ->
            "the server did not answer in time"

        BadBody m ->
            "unexpected answer: " ++ m
