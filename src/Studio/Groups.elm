module Studio.Groups exposing
    ( EvalMode(..)
    , Evaluation
    , Group
    , Membership
    , Resolution
    , ResolvedGroup
    , decodeSet
    , encodeGroups
    , encodeSet
    , encodeSetFor
    , evaluationDecoder
    , localMembership
    , matchLocal
    , memberKey
    , memberships
    , membershipsWith
    , newGroup
    , paint
    , presence
    , resolutionDecoder
    , serverMembership
    , validate
    , visibleUnderIsolation
    )

{-| Query+color groups with `query-groups` semantics (`studio-groups`):
first-match-wins precedence by panel order, hide/isolate, the version-1
group-set JSON of the Graphos `query-groups` capability.

Membership is a predicate (`Membership`), so precedence, hide and isolate are
computed the same way whatever answers it:

  - `localMembership` — file mode and servers without group endpoints: a
    case-insensitive substring subset over label, source path and kind.
  - `serverMembership` — remote mode: the resident members of each group as
    `POST /api/groups/resolve` reported them over the whole graph.

-}

import Dict exposing (Dict)
import Json.Decode as D
import Json.Encode as E
import Set exposing (Set)
import Studio.Data.Graph exposing (Graph, Node)



-- TYPES


type alias Group =
    { name : String
    , query : String
    , color : String
    , scope : Maybe String
    , hidden : Bool
    , isolated : Bool
    }


type EvalMode
    = ServerEval
    | LocalEval


newGroup : String -> String -> String -> Group
newGroup name query color =
    { name = name, query = query, color = color, scope = Nothing, hidden = False, isolated = False }


{-| Does a node belong to a group? -}
type alias Membership =
    Group -> Node -> Bool


{-| What identifies a group's membership: its query and scope, not its name,
colour or position — reordering or recolouring never re-evaluates.
-}
memberKey : Group -> String
memberKey g =
    String.toLower (String.trim g.query) ++ "\n" ++ Maybe.withDefault "" g.scope



-- LOCAL EVALUATION (file mode / servers without the endpoint)


{-| Case-insensitive substring match over label, source path and kind — the
documented local subset. Every space-separated term must match somewhere.
-}
matchLocal : String -> Node -> Bool
matchLocal query node =
    let
        haystack =
            String.toLower
                (node.label
                    ++ " "
                    ++ node.sourceFile
                    ++ " "
                    ++ Maybe.withDefault "" node.kind
                )

        terms =
            -- String.words "" yields [""] and contains "" is always True;
            -- drop empties so a blank query matches nothing.
            String.words (String.toLower query)
                |> List.filter (\t -> t /= "")
    in
    not (List.isEmpty terms)
        && List.all (\t -> String.contains t haystack) terms


localMembership : Membership
localMembership g node =
    matchLocal g.query node


{-| Membership from the server: `members` maps a `memberKey` to the resident
node ids the server assigned to that group alone.
-}
serverMembership : Dict String (Set String) -> Membership
serverMembership members g node =
    Dict.get (memberKey g) members
        |> Maybe.map (Set.member node.id)
        |> Maybe.withDefault False



-- PRECEDENCE, HIDE, ISOLATE


{-| First-match-wins membership: nodeId -> index of the first matching group
in panel order (local evaluation).
-}
memberships : List Group -> Graph -> Dict String Int
memberships =
    membershipsWith localMembership


membershipsWith : Membership -> List Group -> Graph -> Dict String Int
membershipsWith member groups graph =
    Dict.foldl
        (\nid node acc ->
            case winner member groups node of
                Just ( i, _ ) ->
                    Dict.insert nid i acc

                Nothing ->
                    acc
        )
        Dict.empty
        graph.nodes


winner : Membership -> List Group -> Node -> Maybe ( Int, Group )
winner member groups node =
    List.indexedMap Tuple.pair groups
        |> List.filter (\( _, g ) -> member g node)
        |> List.head


{-| Isolation semantics: when at least one group is isolated, only members of
isolated groups are visible. Membership here is any-match (isolation is about
belonging), while color stays first-match-wins.
-}
visibleUnderIsolation : List Group -> Graph -> Maybe (Dict String Bool)
visibleUnderIsolation groups graph =
    let
        isolated =
            List.filter .isolated groups
    in
    if List.isEmpty isolated then
        Nothing

    else
        Just
            (Dict.map
                (\_ node ->
                    List.any (\grp -> matchLocal grp.query node) isolated
                )
                graph.nodes
            )


{-| What the canvas draws of a drill-down: the nodes kept by the file-type
facets (empty = all), by isolation (any isolated group's member) and by hide
(a hidden winning group drops its members), each with its winning group.
Nodes come with their file type, the facet key.
-}
paint : Membership -> List Group -> List String -> List ( Node, String ) -> List ( Node, Maybe Group )
paint member groups facets nodes =
    let
        isolated =
            List.filter .isolated groups

        keep ( node, fileType ) =
            (List.isEmpty facets || List.member fileType facets)
                && (List.isEmpty isolated || List.any (\g -> member g node) isolated)
    in
    nodes
        |> List.filter keep
        |> List.filterMap
            (\( node, _ ) ->
                case winner member groups node of
                    Just ( _, g ) ->
                        if g.hidden then
                            Nothing

                        else
                            Just ( node, Just g )

                    Nothing ->
                        Just ( node, Nothing )
            )



-- VALIDATION (the server's `validateGroupSet` rules)


{-| The rules `PUT /api/groups` and `POST /api/groups/resolve` enforce, so a
set the panel holds is one the server accepts: at most 64 groups, a name, a
query with a term longer than two characters, a `#rgb`/`#rrggbb` colour,
unique names.
-}
validate : List Group -> Result String (List Group)
validate groups =
    let
        check i g =
            if String.trim g.name == "" then
                Just ("group " ++ String.fromInt (i + 1) ++ ": empty name")

            else if not (List.any (\t -> String.length t > 2) (String.words g.query)) then
                Just (g.name ++ ": the query needs a term longer than two characters")

            else if not (validColor g.color) then
                Just (g.name ++ ": colour must be #rgb or #rrggbb")

            else
                Nothing

        names =
            List.map .name groups
    in
    if List.length groups > 64 then
        Err "at most 64 groups"

    else
        case List.filterMap identity (List.indexedMap check groups) of
            first :: _ ->
                Err first

            [] ->
                if Set.size (Set.fromList names) /= List.length names then
                    Err "group names must be unique"

                else
                    Ok groups


validColor : String -> Bool
validColor c =
    case String.uncons c of
        Just ( '#', hex ) ->
            List.member (String.length hex) [ 3, 6 ] && String.all Char.isHexDigit hex

        _ ->
            False



-- SET JSON (the version-1 document of Graphos `query-groups`)


encodeGroup : Group -> E.Value
encodeGroup g =
    E.object
        ([ ( "name", E.string g.name )
         , ( "query", E.string g.query )
         , ( "color", E.string g.color )
         , ( "hidden", E.bool g.hidden )
         , ( "isolated", E.bool g.isolated )
         ]
            ++ (case g.scope of
                    Just sc ->
                        [ ( "scope", E.string sc ) ]

                    Nothing ->
                        []
               )
        )


encodeGroups : List Group -> E.Value
encodeGroups =
    E.list encodeGroup


encodeSet : List Group -> E.Value
encodeSet =
    encodeSetFor Nothing


{-| The version-1 group-set document, stamped with the graph hash it was made
against (informational, as the server's).
-}
encodeSetFor : Maybe String -> List Group -> E.Value
encodeSetFor graphHash groups =
    E.object
        (( "version", E.int 1 )
            :: (case graphHash of
                    Just h ->
                        [ ( "graph_hash", E.string h ) ]

                    Nothing ->
                        []
               )
            ++ [ ( "groups", encodeGroups groups ) ]
        )


groupDecoder : D.Decoder Group
groupDecoder =
    D.map6 Group
        (D.field "name" D.string)
        (D.field "query" D.string)
        (D.field "color" D.string)
        (D.oneOf [ D.field "scope" (D.nullable D.string), D.succeed Nothing ])
        (D.oneOf [ D.field "hidden" D.bool, D.succeed False ])
        (D.oneOf [ D.field "isolated" D.bool, D.succeed False ])


{-| Decode a group set; a version other than 1 is refused, as the server does. -}
decodeSet : D.Value -> Result D.Error (List Group)
decodeSet =
    D.decodeValue
        (D.oneOf [ D.field "version" D.int, D.succeed 1 ]
            |> D.andThen
                (\v ->
                    if v == 1 then
                        D.oneOf [ D.field "groups" (D.list groupDecoder), D.succeed [] ]

                    else
                        D.fail ("unsupported group set version " ++ String.fromInt v)
                )
        )



-- SERVER EVALUATION (`/api/groups/evaluate`, `/api/groups/resolve`)


{-| One group's evaluation over the whole graph: raw total and per-community
counts (`GET /api/groups/evaluate?size=1`).
-}
type alias Evaluation =
    { graphHash : String
    , total : Int
    , communities : Dict Int Int
    }


evaluationDecoder : D.Decoder Evaluation
evaluationDecoder =
    D.map3 Evaluation
        (D.field "graph_hash" D.string)
        (D.at [ "totals", "members" ] D.int)
        (D.field "community_counts" countsDecoder)


countsDecoder : D.Decoder (Dict Int Int)
countsDecoder =
    D.list
        (D.map2 Tuple.pair
            (D.field "community" (D.nullable D.int))
            (D.field "count" D.int)
        )
        |> D.map
            (List.filterMap (\( c, n ) -> Maybe.map (\cid -> ( cid, n )) c)
                >> Dict.fromList
            )


type alias ResolvedGroup =
    { index : Int
    , matches : Int
    , effective : Int
    , communities : Dict Int Int
    , evaluated : Bool
    }


{-| `POST /api/groups/resolve`: per group its raw and effective counts (and
effective per-community counts), and the winning group of each submitted id.
-}
type alias Resolution =
    { graphHash : String
    , groups : List ResolvedGroup
    , assignments : Dict String (Maybe Int)
    , unknownIds : List String
    , idsTruncated : Bool
    , budgetHit : Bool
    }


resolutionDecoder : D.Decoder Resolution
resolutionDecoder =
    D.map6 Resolution
        (D.field "graph_hash" D.string)
        (D.field "groups"
            (D.list
                (D.map5 ResolvedGroup
                    (D.field "index" D.int)
                    (D.field "matches" D.int)
                    (D.field "effective" D.int)
                    (D.field "community_counts" countsDecoder)
                    (D.oneOf [ D.field "evaluated" D.bool, D.succeed True ])
                )
            )
        )
        (D.oneOf [ D.field "assignments" (D.dict (D.nullable D.int)), D.succeed Dict.empty ])
        (D.oneOf [ D.field "unknown_ids" (D.list D.string), D.succeed [] ])
        (D.oneOf [ D.at [ "truncated", "node_ids" ] D.bool, D.succeed False ])
        (D.oneOf [ D.at [ "truncated", "match_budget" ] D.bool, D.succeed False ])


{-| The overview presence of groups: for each community, the colour of the
first group (panel order, hidden ones skipped) with members in it. With an
isolated group, only isolated groups count.
-}
presence : List Group -> Dict String Evaluation -> Dict Int String
presence groups evaluations =
    let
        anyIsolated =
            List.any .isolated groups

        counted =
            List.filter (\g -> not g.hidden && (not anyIsolated || g.isolated)) groups
    in
    List.foldr
        (\g acc ->
            case Dict.get (memberKey g) evaluations of
                Just ev ->
                    Dict.foldl
                        (\cid n inner ->
                            if n > 0 then
                                Dict.insert cid g.color inner

                            else
                                inner
                        )
                        acc
                        ev.communities

                Nothing ->
                    acc
        )
        Dict.empty
        counted
