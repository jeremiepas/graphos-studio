module Studio.Data.Payload exposing
    ( Fate(..)
    , Payload(..)
    , Request(..)
    , answerFate
    , communityState
    , defaultNeighborhoodLimit
    , defaultPageSize
    , defaultResidentBudget
    , isRemote
    , mapStore
    , nextPage
    , renderable
    , requestKey
    , requestsFor
    )

{-| The payload-source seam of the viewer (`progressive-graph-viewer`, Graphos
`progressive-graph-interface` task 2.1): the reads a position needs —
aggregates, a community page, a neighbourhood — answered by one of two
implementations.

  - `Embedded` — today's path: the whole graph is in memory (a dropped file or
    a legacy full `/graph.json` fetch). Every community is resident, nothing is
    ever requested, and the views read `model.graph` exactly as before.
  - `Remote` — slice-backed: the viewer booted from `/api/slice/overview` and
    holds only the slices in its `Residency.Store`, keyed by the graph hash.
    A position names what it needs; `requestsFor` turns that into bounded
    slice requests, never a full-graph request.

-}

import Studio.Data.Residency as Residency exposing (CommunityState(..), SliceKey(..), Store)
import Studio.Navigation exposing (Position(..))


type Payload
    = Embedded
    | Remote Store


{-| A bounded slice request. There is no request for the whole graph. -}
type Request
    = FetchCommunity { community : Int, cursor : Maybe String }
    | FetchNeighborhood String


{-| The server's default community page size (`slDefaultPageNodes`), used
until the tuning panel says otherwise.
-}
defaultPageSize : Int
defaultPageSize =
    500


{-| Resident nodes the viewer keeps before evicting least-recently-viewed
slices: ten pages at the server's page cap (2,000), so a whole large community
plus its neighbours fits, and the `progressive-graph-viewer` floor (twice the
largest page) holds.
-}
defaultResidentBudget : Int
defaultResidentBudget =
    20000


{-| The server's default neighbourhood node cap (`slDefaultNeighborhoodNodes`). -}
defaultNeighborhoodLimit : Int
defaultNeighborhoodLimit =
    200


isRemote : Payload -> Bool
isRemote payload =
    case payload of
        Embedded ->
            False

        Remote _ ->
            True


mapStore : (Store -> Store) -> Payload -> Payload
mapStore fn payload =
    case payload of
        Embedded ->
            Embedded

        Remote store ->
            Remote (fn store)


requestKey : Request -> SliceKey
requestKey req =
    case req of
        FetchCommunity r ->
            CommunitySlice r.community

        FetchNeighborhood nid ->
            NeighborhoodSlice nid


{-| The residency of a community; `Nothing` in embedded mode, where every
community is resident.
-}
communityState : Payload -> Int -> Maybe CommunityState
communityState payload cid =
    case payload of
        Embedded ->
            Nothing

        Remote store ->
            Just (Residency.communityState cid store)


{-| Whether a community's members may be drawn: always when embedded; in
remote mode only once a page of the current graph hash has arrived, so an
evicted or loading community never renders from stale data.
-}
renderable : Payload -> Int -> Bool
renderable payload cid =
    case communityState payload cid of
        Nothing ->
            True

        Just (Partial _) ->
            True

        Just (Complete _) ->
            True

        Just _ ->
            False


{-| The slices a position needs and does not hold (nor waits for):

  - Overview: nothing — the aggregates are the boot payload.
  - Community: its first page.
  - Node: its community's first page, then (once the community is resident)
    the node's neighbourhood — which also restores a deep-linked node that
    lies outside the first pages.

-}
requestsFor : Payload -> Position -> List Request
requestsFor payload pos =
    case payload of
        Embedded ->
            []

        Remote store ->
            let
                missing key =
                    not (Residency.hasSlice key store) && not (Residency.isInFlight key store)

                community cid =
                    if missing (CommunitySlice cid) then
                        [ FetchCommunity { community = cid, cursor = Nothing } ]

                    else
                        []
            in
            case pos of
                Overview ->
                    []

                Community cid ->
                    community cid

                Node cid nid ->
                    case community cid of
                        [] ->
                            if Residency.hasSlice (CommunitySlice cid) store && missing (NeighborhoodSlice nid) then
                                [ FetchNeighborhood nid ]

                            else
                                []

                        first ->
                            first


{-| What to do with a slice answer, from the hash the request was issued under
and the hash the answer carries:

  - `Merge` — both equal the store's hash.
  - `Ignore` — the request predates the store (its caches were dropped since).
  - `Replaced` — the server's graph changed: drop the slices and reload.

A 409 on a cursor is `Replaced` too; `Main` maps it before asking.

-}
type Fate
    = Merge
    | Ignore
    | Replaced


answerFate : Store -> { issuedFor : String, answerHash : String } -> Fate
answerFate store r =
    if r.issuedFor /= store.hash then
        Ignore

    else if r.answerHash /= store.hash then
        Replaced

    else
        Merge


{-| The "load the next page" request of a partly resident community. -}
nextPage : Payload -> Int -> Maybe Request
nextPage payload cid =
    case communityState payload cid of
        Just (Partial p) ->
            case payload of
                Remote store ->
                    if Residency.isInFlight (CommunitySlice cid) store then
                        Nothing

                    else
                        Maybe.map (\c -> FetchCommunity { community = cid, cursor = Just c }) p.nextCursor

                Embedded ->
                    Nothing

        _ ->
            Nothing
