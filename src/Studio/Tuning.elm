module Studio.Tuning exposing
    ( Effects
    , Flag(..)
    , Param(..)
    , Tuning
    , bounds
    , decoder
    , defaults
    , effects
    , encode
    , forLoadedGraph
    , lodCut
    , networkOptions
    , nodeLabel
    , nodeValue
    , set
    , sliderValue
    , toggle
    )

{-| The live tuning state (`live-render-tuning`, Graphos
`progressive-graph-interface` 5.1–5.2): one record, one defaults table, applied
to the running network through `setOptions` and in-place dataset updates.

The defaults are the constants the Studio rendered with before this panel
(`public/ports.js`: forceAtlas2Based with vis-network's own parameters,
stabilised then frozen, node size by degree, every label, opaque edges without
arrows; every member of a drill-down drawn) and the slice API's defaults (page
of 500), so an untouched panel changes nothing.

-}

import Json.Decode as D
import Json.Encode as E
import Studio.Data.Payload as Payload



-- STATE


type alias Tuning =
    { livePhysics : Bool
    , centralGravity : Float
    , springLength : Int
    , repulsion : Int
    , degreeScaling : Bool
    , labelThreshold : Int
    , edgeOpacity : Float
    , arrows : Bool
    , pageSize : Int
    , residentBudget : Int
    , lodCap : Int
    }


{-| The documented defaults — the single table the panel, reset and the
first render share.

| Parameter | Default | Was |
|---|---|---|
| live physics | off | stabilise (150 iterations), then freeze |
| central gravity | 0.01 | vis-network forceAtlas2Based default |
| link distance | 100 | idem (`springLength`) |
| repulsion | 50 | idem (`gravitationalConstant` −50) |
| node size by degree | on | `value` = degree, scaling 8–42 |
| label threshold (min degree) | 0 | every label |
| edge opacity | 1.0 | opaque |
| arrows | off | `arrows: {}` |
| page size | 500 | the server's default page |
| resident budget | 20,000 nodes | (new in remote mode) |
| drill-down render cap | 0 = none | every member drawn |

-}
defaults : Tuning
defaults =
    { livePhysics = False
    , centralGravity = 0.01
    , springLength = 100
    , repulsion = 50
    , degreeScaling = True
    , labelThreshold = 0
    , edgeOpacity = 1.0
    , arrows = False
    , pageSize = Payload.defaultPageSize
    , residentBudget = Payload.defaultResidentBudget
    , lodCap = 0
    }



-- PARAMETERS


type Param
    = CentralGravity
    | LinkDistance
    | Repulsion
    | LabelThreshold
    | EdgeOpacity
    | PageSize
    | ResidentBudget
    | LodCap


type Flag
    = LivePhysics
    | DegreeScaling
    | Arrows


{-| Slider bounds of each parameter, in slider units (gravity in thousandths,
opacity in percent). The page size stops at the server's hard cap (2,000);
the resident budget is floored at twice the largest page, so one community
page never evicts the community it belongs to.
-}
bounds : Param -> { min : Int, max : Int }
bounds param =
    case param of
        CentralGravity ->
            { min = 0, max = 100 }

        LinkDistance ->
            { min = 10, max = 500 }

        Repulsion ->
            { min = 1, max = 300 }

        LabelThreshold ->
            { min = 0, max = 50 }

        EdgeOpacity ->
            { min = 5, max = 100 }

        PageSize ->
            { min = 50, max = 2000 }

        ResidentBudget ->
            { min = 4000, max = 200000 }

        LodCap ->
            { min = 0, max = 20000 }


{-| A parameter's value in slider units.
-}
sliderValue : Param -> Tuning -> Int
sliderValue param t =
    case param of
        CentralGravity ->
            round (t.centralGravity * 1000)

        LinkDistance ->
            t.springLength

        Repulsion ->
            t.repulsion

        LabelThreshold ->
            t.labelThreshold

        EdgeOpacity ->
            round (t.edgeOpacity * 100)

        PageSize ->
            t.pageSize

        ResidentBudget ->
            t.residentBudget

        LodCap ->
            t.lodCap


{-| Set a parameter from slider units, clamped to its bounds.
-}
set : Param -> Int -> Tuning -> Tuning
set param raw t =
    let
        b =
            bounds param

        v =
            clamp b.min b.max raw
    in
    case param of
        CentralGravity ->
            { t | centralGravity = toFloat v / 1000 }

        LinkDistance ->
            { t | springLength = v }

        Repulsion ->
            { t | repulsion = v }

        LabelThreshold ->
            { t | labelThreshold = v }

        EdgeOpacity ->
            { t | edgeOpacity = toFloat v / 100 }

        PageSize ->
            { t | pageSize = v }

        ResidentBudget ->
            { t | residentBudget = v }

        LodCap ->
            { t | lodCap = v }


toggle : Flag -> Tuning -> Tuning
toggle flag t =
    case flag of
        LivePhysics ->
            { t | livePhysics = not t.livePhysics }

        DegreeScaling ->
            { t | degreeScaling = not t.degreeScaling }

        Arrows ->
            { t | arrows = not t.arrows }



-- APPLICATION


{-| The vis-network options the tuning sets on the running network. The
solver stays forceAtlas2Based (tuning adjusts its parameters, not the solver).
-}
networkOptions : Tuning -> E.Value
networkOptions t =
    E.object
        [ ( "physics"
          , E.object
                [ ( "solver", E.string "forceAtlas2Based" )
                , ( "forceAtlas2Based"
                  , E.object
                        [ ( "gravitationalConstant", E.int (negate t.repulsion) )
                        , ( "centralGravity", E.float t.centralGravity )
                        , ( "springLength", E.int t.springLength )
                        ]
                  )
                ]
          )
        , ( "edges"
          , E.object
                [ ( "color", E.object [ ( "opacity", E.float t.edgeOpacity ) ] )
                , ( "arrows", E.object [ ( "to", E.object [ ( "enabled", E.bool t.arrows ) ] ) ] )
                ]
          )
        ]


{-| A drill-down node's size value: its degree, or one size for all.
-}
nodeValue : Tuning -> Maybe Int -> Int
nodeValue t degree =
    if t.degreeScaling then
        Maybe.withDefault 1 degree

    else
        1


{-| A node's label under the threshold: shown when its degree reaches it. A
node without a degree (older graph.json files) keeps its label: the threshold
cannot judge it.
-}
nodeLabel : Tuning -> Maybe Int -> String -> String
nodeLabel t degree label =
    case degree of
        Just d ->
            if d >= t.labelThreshold then
                label

            else
                ""

        Nothing ->
            label


{-| The drill-down render cap: keep the `lodCap` highest-degree members
(all when the cap is 0 or not reached), in their original order. Members
`always` names (the selection, pinned nodes) are drawn whatever the cap; they
take their place in it first.
-}
lodCut : Tuning -> (a -> Bool) -> (a -> Int) -> List a -> List a
lodCut t always degreeOf members =
    if t.lodCap <= 0 || List.length members <= t.lodCap then
        members

    else
        let
            kept =
                members
                    |> List.indexedMap Tuple.pair
                    |> List.sortBy
                        (\( i, m ) ->
                            ( if always m then
                                0

                              else
                                1
                            , negate (degreeOf m)
                            , i
                            )
                        )
                    |> List.indexedMap (\rank ( i, m ) -> ( rank, i, m ))
                    |> List.filter (\( rank, _, m ) -> rank < t.lodCap || always m)
                    |> List.map (\( _, i, _ ) -> i)
                    |> List.sort
        in
        List.indexedMap Tuple.pair members
            |> keepIndexes kept
            |> List.map Tuple.second


keepIndexes : List Int -> List ( Int, a ) -> List ( Int, a )
keepIndexes wanted items =
    case ( wanted, items ) of
        ( w :: ws, ( i, x ) :: rest ) ->
            if w == i then
                ( i, x ) :: keepIndexes ws rest

            else
                keepIndexes wanted rest

        _ ->
            []



-- CHANGES AND GRAPH CHANGES


{-| What a tuning change asks of the canvas:

  - `restabilize` — a physics parameter moved (the layout re-settles);
  - `redraw` — the render cap changed (which nodes are drawn changes);
  - `evictTo` — the resident budget was lowered (eviction runs now);
  - `freeze` — live physics was turned off (positions freeze at once, even
    while a stabilisation runs).

Everything else is an in-place restyle.

-}
type alias Effects =
    { restabilize : Bool
    , redraw : Bool
    , evictTo : Maybe Int
    , freeze : Bool
    }


effects : Tuning -> Tuning -> Effects
effects old new =
    { restabilize =
        ( old.centralGravity, old.springLength, old.repulsion ) /= ( new.centralGravity, new.springLength, new.repulsion )
    , redraw = old.lodCap /= new.lodCap
    , evictTo =
        if new.residentBudget < old.residentBudget then
            Just new.residentBudget

        else
            Nothing
    , freeze = old.livePhysics && not new.livePhysics
    }


{-| The tuning a newly loaded graph starts with — the rule of the group set:
the current tuning when the same server's graph was replaced mid-session,
otherwise the tuning stored for that graph, or the defaults.
-}
forLoadedGraph : { carryOver : Bool, current : Tuning, stored : Maybe Tuning } -> Tuning
forLoadedGraph r =
    if r.carryOver then
        r.current

    else
        Maybe.withDefault defaults r.stored



-- PERSISTENCE


encode : Tuning -> E.Value
encode t =
    E.object
        [ ( "live_physics", E.bool t.livePhysics )
        , ( "central_gravity", E.float t.centralGravity )
        , ( "spring_length", E.int t.springLength )
        , ( "repulsion", E.int t.repulsion )
        , ( "degree_scaling", E.bool t.degreeScaling )
        , ( "label_threshold", E.int t.labelThreshold )
        , ( "edge_opacity", E.float t.edgeOpacity )
        , ( "arrows", E.bool t.arrows )
        , ( "page_size", E.int t.pageSize )
        , ( "resident_budget", E.int t.residentBudget )
        , ( "lod_cap", E.int t.lodCap )
        ]


{-| Decode a stored tuning; a missing or malformed field keeps its default, so
a tuning stored by an older Studio still loads.
-}
decoder : D.Decoder Tuning
decoder =
    let
        field name d fallback =
            D.oneOf [ D.field name d, D.succeed fallback ]
    in
    D.map8
        (\live g s r deg lbl op ar ->
            { defaults
                | livePhysics = live
                , centralGravity = g
                , springLength = s
                , repulsion = r
                , degreeScaling = deg
                , labelThreshold = lbl
                , edgeOpacity = op
                , arrows = ar
            }
        )
        (field "live_physics" D.bool defaults.livePhysics)
        (field "central_gravity" D.float defaults.centralGravity)
        (field "spring_length" D.int defaults.springLength)
        (field "repulsion" D.int defaults.repulsion)
        (field "degree_scaling" D.bool defaults.degreeScaling)
        (field "label_threshold" D.int defaults.labelThreshold)
        (field "edge_opacity" D.float defaults.edgeOpacity)
        (field "arrows" D.bool defaults.arrows)
        |> D.andThen
            (\t ->
                D.map3
                    (\p b c ->
                        t
                            |> set PageSize p
                            |> set ResidentBudget b
                            |> set LodCap c
                    )
                    (field "page_size" D.int defaults.pageSize)
                    (field "resident_budget" D.int defaults.residentBudget)
                    (field "lod_cap" D.int defaults.lodCap)
            )
