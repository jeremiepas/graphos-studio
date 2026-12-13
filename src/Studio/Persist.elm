module Studio.Persist exposing
    ( Candidate
    , Lineage
    , Migration(..)
    , candidate
    , carryEntries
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
naming and identity-change logic stays in one place. -}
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
corpus A's groups, while A's data remains under A's own key. -}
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
                rest == ("groups:" ++ identity)
                    || rest == ("editlog:" ++ identity)
                    || rest == ("tuning:" ++ identity)

            else
                False
    in
    Dict.filter (\k _ -> isMine k) stored



-- MIGRATION ACROSS GRAPH VERSIONS (#34)


{-| What the Studio last loaded from a source (`origin:<url>` or
`file:<name>`): the identity, and whether a successful edit made by the Studio
itself has moved the graph on since. Stored under `lineageKey source`.
-}
type alias Lineage =
    { hash : String
    , ownEdit : Bool
    }


lineageKey : String -> String
lineageKey source =
    key "lineage" source


encodeLineage : Lineage -> E.Value
encodeLineage l =
    E.object [ ( "hash", E.string l.hash ), ( "own_edit", E.bool l.ownEdit ) ]


lineageDecoder : D.Decoder Lineage
lineageDecoder =
    D.map2 Lineage
        (D.field "hash" D.string)
        (D.oneOf [ D.field "own_edit" D.bool, D.succeed False ])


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


{-| What to do with stored state when a graph of `identity` is loaded from
`source`:

  - `NoMigration` — the identity has its own state, or the source's record
    already names it (an offer declined earlier), or there is nothing to offer;
  - `Carry from` — the source's previous identity was left by the Studio's own
    successful edit: its groups and tuning follow without asking;
  - `Offer candidates` — the user chooses: the source's previous identity, or,
    for a source with no record (keys written before lineage existed), every
    identity with groups or tuning that no source claims.

-}
type Migration
    = NoMigration
    | Carry String
    | Offer (List String)


migrationFor : String -> String -> Dict String D.Value -> Migration
migrationFor source identity stored =
    if hasState identity stored then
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
                if String.startsWith "origin:" source then
                    case unclaimed identity stored of
                        [] ->
                            NoMigration

                        candidates ->
                            Offer candidates

                else
                    NoMigration


{-| Identities with stored groups or tuning that no lineage record names. -}
unclaimed : String -> Dict String D.Value -> List String
unclaimed identity stored =
    let
        claimed =
            Dict.foldl
                (\k v acc ->
                    if String.startsWith (key "lineage" "") k then
                        case D.decodeValue lineageDecoder v of
                            Ok l ->
                                Set.insert l.hash acc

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


{-| The groups and tuning stored for `from`, re-keyed for `to`. The edit log
is not carried: its pending edits were made against `from`'s graph.
-}
carryEntries : String -> String -> Dict String D.Value -> List ( String, D.Value )
carryEntries from to stored =
    List.filterMap
        (\( fromKey, toKey ) -> Dict.get fromKey stored |> Maybe.map (\v -> ( toKey, v )))
        [ ( groupsKey from, groupsKey to ), ( tuningKey from, tuningKey to ) ]


{-| What the adopt dialog says about a candidate identity. -}
type alias Candidate =
    { identity : String
    , groups : Int
    , tuning : Bool
    }


candidate : Dict String D.Value -> String -> Candidate
candidate stored identity =
    { identity = identity
    , groups =
        Dict.get (groupsKey identity) stored
            |> Maybe.andThen (Groups.decodeSet >> Result.toMaybe)
            |> Maybe.map List.length
            |> Maybe.withDefault 0
    , tuning = Dict.member (tuningKey identity) stored
    }
