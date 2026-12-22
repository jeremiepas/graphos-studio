module Studio.Persist exposing
    ( Candidate
    , Lineage
    , Migration(..)
    , Settlement(..)
    , candidates
    , carryEntries
    , claimedKey
    , declinedKey
    , editlogKey
    , encodeLineage
    , filterFor
    , groupsKey
    , hasState
    , key
    , lineageDecoder
    , lineageFor
    , lineageKey
    , migrationFor
    , ownEditWrites
    , settle
    , tuningKey
    )

{-| Persistence-key factory and per-graph isolation (`studio-data-sources` graph
identity). Every persisted per-graph artifact is keyed by

    "graphos-studio:" ++ artifact ++ ":" ++ identity

so a change of graph identity never silently mixes data: resident graph data is
dropped and re-fetched, while persisted per-graph state for the previous
identity stays stored under its own key (corpus A/B isolation at the logic
level). `identity` is the server graph hash (connected mode) or the file content
fingerprint (file mode).

-}

import Dict exposing (Dict)
import Json.Decode as D
import Json.Encode as E
import Set
import Studio.Groups as Groups



-- KEY FACTORY


{-| The one key shape. Centralized so file mode and connected mode agree on the
naming and identity-change logic stays in one place.
-}
key : String -> String -> String
key artifact identity =
    "graphos-studio:" ++ artifact ++ ":" ++ identity



-- PER-ARTIFACT KEYS


groupsKey : String -> String
groupsKey identity =
    key "groups" identity


editlogKey : String -> String
editlogKey identity =
    key "editlog" identity


tuningKey : String -> String
tuningKey identity =
    key "tuning" identity



-- A/B ISOLATION


{-| Keep only the keys that belong to `identity`, discarding every other
identity's entries from what is read (their bytes stay stored, just not read).
This is the logic-level corpus A/B guard: reading corpus B never surfaces
corpus A's groups, while A's data remains under A's own key.
-}
filterFor : String -> Dict String D.Value -> Dict String D.Value
filterFor identity stored =
    let
        prefix =
            "graphos-studio:"

        isMine k =
            if String.startsWith prefix k then
                let
                    rest =
                        String.dropLeft (String.length prefix) k
                in
                rest
                    == ("groups:" ++ identity)
                    || rest
                    == ("editlog:" ++ identity)
                    || rest
                    == ("tuning:" ++ identity)

            else
                False
    in
    Dict.filter (\k _ -> isMine k) stored



-- MIGRATION ACROSS GRAPH VERSIONS (#34)


{-| What the Studio last loaded from a source (`origin:<url>` or
`file:<name>`): the identity, whether a successful edit made by the Studio
itself against that identity has moved the graph on since, the identities the
source had before (most recent first, so they stay claimed), and when it was
last loaded (milliseconds since the epoch; 0 when unknown). Stored under
`lineageKey source`.
-}
type alias Lineage =
    { hash : String
    , ownEdit : Bool
    , history : List String
    , seen : Int
    }


lineageKey : String -> String
lineageKey source =
    key "lineage" source


{-| An identity a source has owned (a superseded version) or adopted: never
offered to another source as unclaimed. One key per identity, so no cap ever
lets a claimed identity become unclaimed again.
-}
claimedKey : String -> String
claimedKey identity =
    key "claimed" identity


{-| An identity whose migration offer the user declined: never offered again.
-}
declinedKey : String -> String
declinedKey identity =
    key "declined" identity


historyCap : Int
historyCap =
    50


encodeLineage : Lineage -> E.Value
encodeLineage l =
    E.object
        [ ( "hash", E.string l.hash )
        , ( "own_edit", E.bool l.ownEdit )
        , ( "history", E.list E.string l.history )
        , ( "seen", E.int l.seen )
        ]


lineageDecoder : D.Decoder Lineage
lineageDecoder =
    D.map4 Lineage
        (D.field "hash" D.string)
        (D.oneOf [ D.field "own_edit" D.bool, D.succeed False ])
        (D.oneOf [ D.field "history" (D.list D.string), D.succeed [] ])
        (D.oneOf [ D.field "seen" D.int, D.succeed 0 ])


lineageFor : String -> Dict String D.Value -> Maybe Lineage
lineageFor source stored =
    Dict.get (lineageKey source) stored
        |> Maybe.andThen (D.decodeValue lineageDecoder >> Result.toMaybe)


{-| Whether anything per-graph (groups, tuning or edit log) is stored for an
identity. A stored empty group set counts: the user emptied the panel.
-}
hasState : String -> Dict String D.Value -> Bool
hasState identity stored =
    List.any (\k -> Dict.member k stored) [ groupsKey identity, tuningKey identity, editlogKey identity ]


{-| Whether an identity has something worth carrying (groups or tuning; the
edit log is never carried).
-}
hasCarryable : String -> Dict String D.Value -> Bool
hasCarryable identity stored =
    Dict.member (groupsKey identity) stored || Dict.member (tuningKey identity) stored


isServerOrigin : String -> Bool
isServerOrigin source =
    String.startsWith "origin:" source


{-| What to do with stored state when a graph of `identity` is loaded from
`source`:

  - `NoMigration` — the identity has its own state, or its offer was declined,
    or the source's record already names it, or there is nothing to offer;
  - `Carry from` — the source's previous identity was left by the Studio's own
    successful edit: its groups and tuning follow without asking;
  - `Offer candidates` — the user chooses: the source's previous identity, or,
    for a server origin with no record, the identities with groups or tuning
    that no source claims (keys written before lineage existed). A source's
    record is written once its offer is answered, so each source is asked at
    most once; another source still gets the candidates nobody adopted.

-}
type Migration
    = NoMigration
    | Carry String
    | Offer (List String)


migrationFor : String -> String -> Dict String D.Value -> Migration
migrationFor source identity stored =
    if hasState identity stored || Dict.member (declinedKey identity) stored then
        NoMigration

    else
        case lineageFor source stored of
            Just l ->
                if l.hash == identity || not (hasCarryable l.hash stored) then
                    NoMigration

                else if l.ownEdit then
                    Carry l.hash

                else
                    Offer [ l.hash ]

            Nothing ->
                -- Only a server origin: its hash is what Graphos#379 moved
                -- under keys written before lineage existed. A file's
                -- fingerprint did not change with the upgrade.
                if isServerOrigin source then
                    case unclaimed identity stored of
                        [] ->
                            NoMigration

                        found ->
                            Offer found

                else
                    NoMigration


{-| Identities with stored groups or tuning that no source claims: neither a
lineage's current identity or history, nor a `claimedKey`.
-}
unclaimed : String -> Dict String D.Value -> List String
unclaimed identity stored =
    let
        lineagePrefix =
            key "lineage" ""

        claimedPrefix =
            key "claimed" ""

        claimed =
            Dict.foldl
                (\k v acc ->
                    if String.startsWith claimedPrefix k then
                        Set.insert (String.dropLeft (String.length claimedPrefix) k) acc

                    else if String.startsWith lineagePrefix k then
                        case D.decodeValue lineageDecoder v of
                            Ok l ->
                                Set.union acc (Set.fromList (l.hash :: l.history))

                            Err _ ->
                                acc

                    else
                        acc
                )
                Set.empty
                stored

        identityOf k =
            List.filterMap
                (\artifact ->
                    let
                        prefix =
                            key artifact ""
                    in
                    if String.startsWith prefix k then
                        Just (String.dropLeft (String.length prefix) k)

                    else
                        Nothing
                )
                [ "groups", "tuning" ]
    in
    Dict.keys stored
        |> List.concatMap identityOf
        |> Set.fromList
        |> Set.remove identity
        |> (\ids -> Set.diff ids claimed)
        |> Set.toList


{-| The groups and tuning stored for `from`, re-keyed for `to`, leaving out
any key `to` already has (another tab may have written it). The edit log is
never carried: its pending edits were made against `from`'s graph.
-}
carryEntries : String -> String -> Dict String D.Value -> List ( String, D.Value )
carryEntries from to stored =
    List.filterMap
        (\( fromKey, toKey ) ->
            if Dict.member toKey stored then
                Nothing

            else
                Dict.get fromKey stored |> Maybe.map (\v -> ( toKey, v ))
        )
        [ ( groupsKey from, groupsKey to ), ( tuningKey from, tuningKey to ) ]


{-| How a migration decision ended: nothing to carry (`Settled`), state
carried or adopted from an identity, or the offer declined.
-}
type Settlement
    = Settled
    | Adopted String
    | Declined


{-| Every write that settles a load of `identity` from `source` at `now`: the
carried entries (never over state the identity already has), the declined
mark, the advanced lineage (the previous identity, and an adopted one, join
its history and are claimed), and the claims. Loading the identity the lineage
already names clears its own-edit mark: the graph came back to that version
(an undo, a no-op edit), so a later change is not the Studio's. Nothing is
written while an offer waits for its answer.
-}
settle : { source : String, identity : String, now : Int } -> Settlement -> Dict String D.Value -> List ( String, D.Value )
settle r settlement stored =
    let
        carried =
            case settlement of
                Adopted from ->
                    if hasState r.identity stored then
                        []

                    else
                        carryEntries from r.identity stored

                _ ->
                    []

        declined =
            case settlement of
                Declined ->
                    [ ( declinedKey r.identity, E.bool True ) ]

                _ ->
                    []

        adopted =
            case settlement of
                Adopted from ->
                    [ from ]

                _ ->
                    []

        previous =
            lineageFor r.source stored

        superseded =
            case previous of
                Just l ->
                    if l.hash == r.identity then
                        []

                    else
                        [ l.hash ]

                Nothing ->
                    []

        newClaims =
            List.filter (\h -> h /= r.identity) (adopted ++ superseded)

        advanced =
            case previous of
                Just l ->
                    { hash = r.identity
                    , ownEdit = False
                    , history =
                        List.take historyCap
                            (newClaims ++ List.filter (\h -> h /= r.identity && not (List.member h newClaims)) l.history)
                    , seen = r.now
                    }

                Nothing ->
                    { hash = r.identity, ownEdit = False, history = newClaims, seen = r.now }

        claims =
            List.map (\h -> ( claimedKey h, E.bool True )) newClaims
    in
    carried ++ declined ++ claims ++ [ ( lineageKey r.source, encodeLineage advanced ) ]


{-| The write recording that the Studio's own edit, made against `base` on
`source`, succeeded. A late answer for an identity the source has already
moved past writes nothing, so it never marks another version as edited.
-}
ownEditWrites : { source : String, base : String } -> Dict String D.Value -> List ( String, D.Value )
ownEditWrites r stored =
    case lineageFor r.source stored of
        Just l ->
            if l.hash == r.base && not l.ownEdit then
                [ ( lineageKey r.source, encodeLineage { l | ownEdit = True } ) ]

            else
                []

        Nothing ->
            -- The load's decision is still pending (an offer not answered):
            -- writing a lineage now would settle it without an answer and
            -- hide the offer, so nothing is recorded.
            []


{-| What the adopt dialog says about a candidate identity.
-}
type alias Candidate =
    { identity : String
    , groupNames : List String
    , tuning : Bool
    , seen : Maybe Int
    }


{-| The offered identities, described, most recently seen first (an identity
a lineage names, current or past, carries that lineage's time; keys from
before lineage have none and come last).
-}
candidates : Dict String D.Value -> List String -> List Candidate
candidates stored ids =
    let
        lineagePrefix =
            key "lineage" ""

        seenOf identity =
            Dict.foldl
                (\k v acc ->
                    if String.startsWith lineagePrefix k then
                        case D.decodeValue lineageDecoder v of
                            Ok l ->
                                if l.seen > 0 && (l.hash == identity || List.member identity l.history) then
                                    Just (max l.seen (Maybe.withDefault 0 acc))

                                else
                                    acc

                            Err _ ->
                                acc

                    else
                        acc
                )
                Nothing
                stored

        describe identity =
            { identity = identity
            , groupNames =
                Dict.get (groupsKey identity) stored
                    |> Maybe.andThen (Groups.decodeSet >> Result.toMaybe)
                    |> Maybe.map (List.map .name)
                    |> Maybe.withDefault []
            , tuning = Dict.member (tuningKey identity) stored
            , seen = seenOf identity
            }
    in
    ids
        |> List.map describe
        |> List.sortBy (\c -> negate (Maybe.withDefault -1 c.seen))
