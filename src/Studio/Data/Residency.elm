module Studio.Data.Residency exposing
    ( CommunityState(..)
    , Entry
    , Progress
    , Protection
    , SliceKey(..)
    , Store
    , addCommunityPage
    , acceptsPage
    , addNeighborhood
    , clearInFlight
    , communityState
    , empty
    , enforceBudget
    , hasSlice
    , inFlightCount
    , isCurrentRequest
    , isInFlight
    , keyString
    , markInFlight
    , noProtection
    , requestToken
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
    , inFlight : Dict String Int
    , requests : Int
    , clock : Int
    }


empty : String -> Store
empty hash =
    { hash = hash
    , entries = Dict.empty
    , retained = Dict.empty
    , inFlight = Dict.empty
    , requests = 0
    , clock = 0
    }



-- QUERIES


hasSlice : SliceKey -> Store -> Bool
hasSlice key store =
    Dict.member (keyString key) store.entries


isInFlight : SliceKey -> Store -> Bool
isInFlight key store =
    Dict.member (keyString key) store.inFlight


inFlightCount : Store -> Int
inFlightCount store =
    Dict.size store.inFlight


{-| The token of the request in flight for a slice. Each request gets a new
token, so an answer to a superseded request (a retry, a request from before an
eviction or from a previous session on the same graph) is told apart from the
answer the viewer waits for.
-}
requestToken : SliceKey -> Store -> Maybe Int
requestToken key store =
    Dict.get (keyString key) store.inFlight


isCurrentRequest : SliceKey -> Int -> Store -> Bool
isCurrentRequest key token store =
    requestToken key store == Just token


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


{-| Mark a slice requested, with a fresh token (`requestToken`). -}
markInFlight : SliceKey -> Store -> Store
markInFlight key store =
    { store
        | inFlight = Dict.insert (keyString key) (store.requests + 1) store.inFlight
        , requests = store.requests + 1
    }


clearInFlight : SliceKey -> Store -> Store
clearInFlight key store =
    { store | inFlight = Dict.remove (keyString key) store.inFlight }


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


{-| Whether a page continues its community's walk: a first page (offset 0)
for a community with no entry, or, for a resident one, the page its cursor
asked for and further than what is loaded. Anything else — a page of an
evicted walk, a duplicate, a stale retry — would skip or rewind members.
-}
acceptsPage : Slice.CommunityPage -> Store -> Bool
acceptsPage page store =
    case Dict.get (keyString (CommunitySlice page.community)) store.entries |> Maybe.andThen .progress of
        Nothing ->
            page.offset == 0

        Just p ->
            case p.nextCursor of
                Nothing ->
                    False

                Just cursor ->
                    page.offset == cursorOffset cursor p.loadedThrough && page.loadedThrough > p.loadedThrough


{-| The member offset a cursor resumes at (`<hash prefix>:<offset>[:<skip>]`,
Graphos `encodeCursorAt`); the loaded count when it does not parse.
-}
cursorOffset : String -> Int -> Int
cursorOffset cursor fallback =
    case String.split ":" cursor of
        _ :: off :: _ ->
            String.toInt off |> Maybe.withDefault fallback

        _ ->
            fallback


{-| Merge one community page into its entry (created on the first page). A
page that does not continue the walk (`acceptsPage`) only clears the in-flight
mark.
-}
addCommunityPage : Slice.CommunityPage -> Store -> Store
addCommunityPage page store =
    if acceptsPage page store then
        addPage page store

    else
        clearInFlight (CommunitySlice page.community) store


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
        , inFlight = Dict.remove k store.inFlight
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
        , inFlight = Dict.remove k store.inFlight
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
    -- the in-flight mark stays: the answer still on the wire is the current
    -- request, refused by `acceptsPage` (no entry, offset > 0) when it lands
    { store
        | entries = remaining
        , retained = Dict.union store.retained keep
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
