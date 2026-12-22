module SliceFixtures exposing
    ( communityPage
    , communityPageJson
    , lastCommunityPageJson
    , neighborhoodJson
    , node
    , notFoundBody
    , overviewJson
    , staleCursorBody
    , syntheticPage
    )

{-| Slice API bodies in the shapes `graphos serve` emits. They follow the
`ToJSON` instances of `Graphos.UseCase.Query.Slice` (`OverviewSlice`,
`CommunityPage`, `NeighborhoodSlice`, `SliceNode`, `SliceEdge`, `Bridge`,
`PageSize`) and `CommunityAggregate` on Graphos `origin/main` (6f19a714, #328):
aggregate ids are JSON strings, `community` is an int, `line`/`kind`/
`community` may be null, `next_cursor` is absent on the last page.
-}

import Studio.Data.Graph as Graph
import Studio.Data.Slice as Slice


overviewJson : String
overviewJson =
    """
{
  "graph_hash": "9f2c4e7a1b3d5f60aa",
  "totals": { "nodes": 1200000, "edges": 4000000, "communities": 8000 },
  "aggregates": [
    { "id": "483", "member_count": 2000, "cohesion": 0.82, "bridge_count": 1,
      "color": "hsl(210,62%,52%)", "label": "Authentication",
      "representative_labels": ["verifyToken", "Auth"],
      "inter_community_edges": [], "dominant_kind": "Function",
      "mixed_ratio": 0, "code_doc_edges": 0 },
    { "id": "7", "member_count": 12, "cohesion": 0.5, "bridge_count": 0,
      "color": "hsl(10,62%,52%)", "label": "Community 7",
      "representative_labels": [], "inter_community_edges": [],
      "dominant_kind": null, "mixed_ratio": 0, "code_doc_edges": 0 }
  ],
  "aggregates_source": "graph.json"
}
"""


communityPageJson : String
communityPageJson =
    """
{
  "graph_hash": "9f2c4e7a1b3d5f60aa",
  "community": 483,
  "totals": { "members": 2000, "internal_edges": 5100 },
  "page": { "offset": 0, "size": { "requested": 500, "effective": 500, "capped": false },
            "returned": 2, "loaded_through": 2 },
  "nodes": [
    { "id": "mod_Auth", "label": "Auth", "community": 483, "degree": 41, "kind": "Module",
      "file_type": "code", "source_file": "src/Auth.hs", "line": 1, "is_bridge": true },
    { "id": "fn_verifyToken", "label": "verifyToken", "community": 483, "degree": 9, "kind": null,
      "file_type": "code", "source_file": "src/Auth.hs", "line": null, "is_bridge": false }
  ],
  "edges": [
    { "source": "mod_Auth", "target": "fn_verifyToken", "relation": "contains", "weight": 1.0 }
  ],
  "bridges": [ { "source": "mod_Auth", "community": 7, "count": 3 } ],
  "truncated": { "page_size": false, "more_pages": true, "edges": false, "bridges": false },
  "next_cursor": "9f2c4e7a1b3d5f60:2"
}
"""


lastCommunityPageJson : String
lastCommunityPageJson =
    """
{
  "graph_hash": "9f2c4e7a1b3d5f60aa",
  "community": 7,
  "totals": { "members": 12, "internal_edges": 0 },
  "page": { "offset": 0, "size": { "requested": 1000000000, "effective": 2000, "capped": true },
            "returned": 1, "loaded_through": 12 },
  "nodes": [
    { "id": "doc_readme", "label": "README", "community": 7, "degree": 0, "kind": null,
      "file_type": "doc", "source_file": "README.md", "line": null, "is_bridge": false }
  ],
  "edges": [],
  "bridges": [],
  "truncated": { "page_size": true, "more_pages": false, "edges": false, "bridges": false }
}
"""


neighborhoodJson : String
neighborhoodJson =
    """
{
  "graph_hash": "9f2c4e7a1b3d5f60aa",
  "node": "mod_Auth",
  "depth": { "requested": 2, "effective": 2, "capped": false },
  "node_cap": { "requested": 200, "effective": 200, "capped": false },
  "totals": { "nodes": 2, "edges": 1, "focus_degree": 41 },
  "nodes": [
    { "id": "mod_Auth", "label": "Auth", "community": 483, "degree": 41, "kind": "Module",
      "file_type": "code", "source_file": "src/Auth.hs", "line": 1, "is_bridge": true, "depth": 0 },
    { "id": "doc_readme", "label": "README", "community": 7, "degree": 1, "kind": null,
      "file_type": "doc", "source_file": "README.md", "line": null, "is_bridge": false, "depth": 1 }
  ],
  "edges": [ { "source": "doc_readme", "target": "mod_Auth", "relation": "references", "weight": 0.5 } ],
  "truncated": { "out": true, "in": false, "beyond_depth": true, "depth": false,
                 "node_cap": false, "edges": false }
}
"""


notFoundBody : String
notFoundBody =
    """{"error":"node not found: nope","kind":"node","ids":["nope"]}"""


staleCursorBody : String
staleCursorBody =
    """{"error":"cursor was issued for a previous graph; restart paging"}"""


{-| A contract node of a community, for synthetic slices.
-}
node : Int -> String -> Graph.Node
node cid nid =
    { id = nid
    , label = nid
    , fileType = Graph.CodeFile
    , sourceFile = "src/" ++ nid
    , lineStart = Nothing
    , lineEnd = Nothing
    , signature = Nothing
    , communityId = Just cid
    , kind = Nothing
    , degree = Just 1
    , isBridge = Just False
    , extra = Nothing
    }


{-| A synthetic page of community `cid`: members `c<cid>-<i>` for i in
[from, from + count), a chain of internal edges, and a next cursor while
members remain.
-}
syntheticPage : String -> Int -> { from : Int, count : Int, total : Int } -> Slice.CommunityPage
syntheticPage hash cid r =
    let
        ids =
            List.range r.from (r.from + r.count - 1)
                |> List.map (\i -> "c" ++ String.fromInt cid ++ "-" ++ String.fromInt i)

        edges =
            List.map2
                (\a b ->
                    { id = Slice.edgeId a b "calls"
                    , source = a
                    , target = b
                    , relation = "calls"
                    , weight = Just 1
                    , confidence = Nothing
                    , extra = Nothing
                    }
                )
                ids
                (List.drop 1 ids)

        through =
            r.from + r.count
    in
    { graphHash = hash
    , community = cid
    , totalMembers = r.total
    , totalInternalEdges = r.total - 1
    , offset = r.from
    , size = { requested = Just r.count, effective = r.count, capped = False }
    , loadedThrough = through
    , nodes = List.map (node cid) ids
    , edges = edges
    , bridges = []
    , nextCursor =
        if through < r.total then
            Just (hash ++ ":" ++ String.fromInt through)

        else
            Nothing
    , edgesTruncated = False
    }


{-| A whole community delivered as one page.
-}
communityPage : String -> Int -> Int -> Slice.CommunityPage
communityPage hash cid members =
    syntheticPage hash cid { from = 0, count = members, total = members }
