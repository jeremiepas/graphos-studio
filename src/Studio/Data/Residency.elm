module Studio.Data.Residency exposing
    ( CommunityState(..)
    , Entry
    , Progress
    , Protection
    , SliceKey(..)
    , Store
    , addCommunityPage
    , addNeighborhood
    , clearInFlight
    , communityState
    , empty
    , enforceBudget
    , hasSlice
    , isInFlight
    , keyString
    , markInFlight
    , noProtection
    , residentCount
    , residentNodes
    , toGraph
    , touch
    )

{-| The slices a remote-mode viewer holds (`progressive-graph-viewer`), keyed by
the graph hash they were fetched against. A slice is one community (its pages
accumulate in one entry) or one node's neighbourhood. The resident graph is the
union of the entries; `toGraph` projects it, with the overview aggregates, into
the `Graph` every view already renders, so drill-down, detail, groups and scope
work on resident data unchanged.

Pure and unit-tested: no HTTP, no rendering.

-}

import Dict exposing (Dict)
import Set exposing (Set)
import Studio.Data.Graph as Graph exposing (Graph)
import Studio.Data.Slice as Slice



-- TYPES


type SliceKey
    = CommunitySlice Int
    | NeighborhoodSlice String


keyString : SliceKey -> String
keyString key =
    case key of
        CommunitySlice cid ->
            "c:" ++ String.fromInt cid

        NeighborhoodSlice nid ->
            "n:" ++ nid


{-| How far a community's paging has got, from the latest page's totals. -}
type alias Progress =
    { totalMembers : Int
    , totalInternalEdges : Int
    , loadedThrough : Int
    , nextCursor : Maybe String
    , pages : Int
    , pageSize : Slice.PageSize
    }


type alias Entry =
    { key : SliceKey
    , nodes : Dict String Graph.Node
    , edges : Dict String Graph.Edge
    , lastUsed : Int
    , progress : Maybe Progress
    }


type alias Store =
    { hash : String
    , entries : Dict String Entry
    , retained : Dict String Graph.Node
    , inFlight : Set String
    , clock : Int
    }


empty : String -> Store
empty hash =
    { hash = hash
    , entries = Dict.empty
    , retained = Dict.empty
    , inFlight = Set.empty
    , clock = 0
    }



-- QUERIES


hasSlice : SliceKey -> Store -> Bool
hasSlice key store =
    Dict.member (keyString key) store.entries


isInFlight : SliceKey -> Store -> Bool
isInFlight key store =
    Set.member (keyString key) store.inFlight


{-| What the viewer shows for a community: not loaded (aggregate dot only),
loading, partly resident ("N of M"), or complete.
-}
type CommunityState
    = NotLoaded
    | Loading
    | Partial Progress
    | Complete Progress


communityState : Int -> Store -> CommunityState
communityState cid store =
    let
        key =
            CommunitySlice cid
    in
    case Dict.get (keyString key) store.entries |> Maybe.andThen .progress of
        Just p ->
            if p.nextCursor == Nothing then
                Complete p

            else
                Partial p

        Nothing ->
            if isInFlight key store then
                Loading

            else
                NotLoaded


{-| Every resident node: the union of the entries plus the protected nodes
retained after their slice was evicted.
-}
residentNodes : Store -> Dict String Graph.Node
residentNodes store =
    Dict.foldl (\_ e acc -> Dict.union acc e.nodes) store.retained store.entries


residentCount : Store -> Int
residentCount store =
    Dict.size (residentNodes store)


{-| The resident graph in the shape every view renders: resident nodes, the
edges whose both endpoints are resident, and the overview aggregates.
-}
toGraph : List Graph.Aggregate -> Store -> Graph
toGraph aggregates store =
    let
        nodes =
            residentNodes store

        edges =
            Dict.foldl (\_ e acc -> Dict.union acc e.edges) Dict.empty store.entries
                |> Dict.filter (\_ e -> Dict.member e.source nodes && Dict.member e.target nodes)
    in
    { nodes = nodes
    , edges = edges
    , aggregates = aggregates
    , communityLabels = Dict.fromList (List.map (\a -> ( a.id, a.label )) aggregates)
    }



-- UPDATES


markInFlight : SliceKey -> Store -> Store
markInFlight key store =
    { store | inFlight = Set.insert (keyString key) store.inFlight }


clearInFlight : SliceKey -> Store -> Store
clearInFlight key store =
    { store | inFlight = Set.remove (keyString key) store.inFlight }


{-| Mark a slice as just viewed (the LRU clock). -}
touch : SliceKey -> Store -> Store
touch key store =
    let
        k =
            keyString key
    in
    if Dict.member k store.entries then
        { store
            | clock = store.clock + 1
            , entries = Dict.update k (Maybe.map (\e -> { e | lastUsed = store.clock + 1 })) store.entries
        }

    else
        store


{-| Merge one community page into its entry (created on the first page). A
later page whose community was evicted meanwhile is dropped: its walk restarts
from the first page when the user returns.
-}
addCommunityPage : Slice.CommunityPage -> Store -> Store
addCommunityPage page store =
    if page.offset > 0 && not (hasSlice (CommunitySlice page.community) store) then
        clearInFlight (CommunitySlice page.community) store

    else
        addPage page store


addPage : Slice.CommunityPage -> Store -> Store
addPage page store =
    let
        key =
            CommunitySlice page.community

        k =
            keyString key

        previous =
            Dict.get k store.entries

        pages =
            previous
                |> Maybe.andThen .progress
                |> Maybe.map .pages
                |> Maybe.withDefault 0

        base =
            Maybe.withDefault (newEntry key) previous

        entry =
            { base
                | nodes = Dict.union (byId .id page.nodes) base.nodes
                , edges = Dict.union (byId .id page.edges) base.edges
                , lastUsed = store.clock + 1
                , progress =
                    Just
                        { totalMembers = page.totalMembers
                        , totalInternalEdges = page.totalInternalEdges
                        , loadedThrough = page.loadedThrough
                        , nextCursor = page.nextCursor
                        , pages = pages + 1
                        , pageSize = page.size
                        }
            }
    in
    { store
        | entries = Dict.insert k entry store.entries
        , inFlight = Set.remove k store.inFlight
        , clock = store.clock + 1
    }


addNeighborhood : Slice.Neighborhood -> Store -> Store
addNeighborhood slice store =
    let
        key =
            NeighborhoodSlice slice.focus

        k =
            keyString key

        entry =
            { key = key
            , nodes = byId .id slice.nodes
            , edges = byId .id slice.edges
            , lastUsed = store.clock + 1
            , progress = Nothing
            }
    in
    { store
        | entries = Dict.insert k entry store.entries
        , inFlight = Set.remove k store.inFlight
        , clock = store.clock + 1
    }


newEntry : SliceKey -> Entry
newEntry key =
    { key = key, nodes = Dict.empty, edges = Dict.empty, lastUsed = 0, progress = Nothing }


byId : (a -> String) -> List a -> Dict String a
byId toId xs =
    Dict.fromList (List.map (\x -> ( toId x, x )) xs)



-- BUDGET (LRU, slice-granular)


{-| What eviction must not remove: whole slices (the current community, the
selected node's neighbourhood) and single nodes (the selection, a path
highlight, pinned nodes). A protected node of an evicted slice stays resident
as a retained node until it is no longer protected.
-}
type alias Protection =
    { keys : List SliceKey
    , nodes : Set String
    }


noProtection : Protection
noProtection =
    { keys = [], nodes = Set.empty }


{-| Evict least-recently-viewed slices until the resident nodes fit `budget`
(or only protected slices remain). Returns the evicted keys, oldest first.
Retained nodes that are no longer protected, or that a remaining slice holds
again, are released.
-}
enforceBudget : Int -> Protection -> Store -> ( Store, List SliceKey )
enforceBudget budget protection store =
    let
        protectedKeys =
            Set.fromList (List.map keyString protection.keys)

        candidates =
            Dict.values store.entries
                |> List.filter (\e -> not (Set.member (keyString e.key) protectedKeys))
                |> List.sortBy .lastUsed

        go s evicted remaining =
            if residentCount s <= budget then
                ( s, List.reverse evicted )

            else
                case remaining of
                    [] ->
                        ( s, List.reverse evicted )

                    e :: rest ->
                        go (evict protection e s) (e.key :: evicted) rest

        ( trimmed, evictedKeys ) =
            go (releaseRetained protection store) [] candidates
    in
    ( releaseRetained protection trimmed, evictedKeys )


evict : Protection -> Entry -> Store -> Store
evict protection entry store =
    let
        k =
            keyString entry.key

        remaining =
            Dict.remove k store.entries

        keep =
            Dict.filter (\nid _ -> Set.member nid protection.nodes) entry.nodes
    in
    { store
        | entries = remaining
        , retained = Dict.union store.retained keep
        , inFlight = Set.remove k store.inFlight
    }


releaseRetained : Protection -> Store -> Store
releaseRetained protection store =
    let
        held =
            Dict.foldl (\_ e acc -> Dict.union acc e.nodes) Dict.empty store.entries
    in
    { store
        | retained =
            Dict.filter
                (\nid _ -> Set.member nid protection.nodes && not (Dict.member nid held))
                store.retained
    }
