module Mnemo.Layout exposing
    ( Layout
    , NodePosition
    , Size
    , Viewport
    , fit
    , fitMinScale
    , layout
    , maxScale
    , minScale
    , nodeHeight
    , nodeWidth
    , pan
    , panStep
    , sizeOrDefault
    , transform
    , viewportHeight
    , zoomAt
    )

{-| The pure layout of a run's graph: a node's column is its layer, its row is
its order among the nodes of that layer. The page only draws what this returns,
so the layout is tested without a renderer.
-}

import Dict exposing (Dict)
import Mnemo.Decode exposing (Graph, GraphNode)


type alias NodePosition =
    { node : GraphNode
    , x : Int
    , y : Int
    }


type alias Layout =
    { nodes : List NodePosition
    , width : Int
    , height : Int
    }


{-| The box the graph is drawn in, in CSS pixels.
-}
type alias Size =
    { width : Float
    , height : Float
    }


{-| The graph's place in the viewport: one scale and one translation, applied
as a single SVG transform on a `<g>`. Pure values, so pan and zoom are tested
without a browser.
-}
type alias Viewport =
    { scale : Float
    , x : Float
    , y : Float
    }


minScale : Float
minScale =
    0.25


{-| Fit may go below the interactive zoom limit so a wide workflow still shows
every node; the zoom controls and the wheel still stop at `minScale`.
-}
fitMinScale : Float
fitMinScale =
    0.05


maxScale : Float
maxScale =
    4.0


{-| The distance one arrow-key press or one drag step moves the view.
-}
panStep : Float
panStep =
    40.0


{-| A size the graph can be drawn in before the browser reports the real one. A
zero or missing measurement falls back to it, so a first render is never blank.
-}
sizeOrDefault : Maybe Size -> Size
sizeOrDefault maybeSize =
    case maybeSize of
        Just measured ->
            if measured.width > 0 && measured.height > 0 then
                measured

            else
                defaultSize

        Nothing ->
            defaultSize


defaultSize : Size
defaultSize =
    { width = 960, height = 520 }


nodeWidth : Int
nodeWidth =
    168


nodeHeight : Int
nodeHeight =
    52


columnGap : Int
columnGap =
    88


rowGap : Int
rowGap =
    36


margin : Int
margin =
    32


{-| The most columns a band holds before the layers wrap into another band
(`maxColumns`), and the gap between two bands.
-}
maxColumns : Int
maxColumns =
    5


bandGap : Int
bandGap =
    56


{-| A node's column is its layer and its row its order in the layer, as long as
the graph is not much wider than tall. A long chain (more layers than
`maxColumns` and more than twice the widest layer's row count) wraps into
bands of equal width that read like a snake: odd bands run right to left, so
the last column of a band sits above the first of the next and the edge between
them stays short. Edges are drawn between node centres, so they stay correct.
-}
layout : Graph -> Layout
layout graph =
    let
        indexed =
            Tuple.second (List.foldl indexNode ( Dict.empty, [] ) graph.nodes)

        layerCount =
            List.foldl (\node current -> max current (node.layer + 1)) 0 graph.nodes

        rowCounts =
            List.foldl
                (\node counts ->
                    Dict.update node.layer (\held -> Just (Maybe.withDefault 0 held + 1)) counts
                )
                Dict.empty
                graph.nodes

        maxRows =
            Dict.foldl (\_ count current -> max current count) 0 rowCounts

        wraps =
            layerCount > maxColumns && layerCount > 2 * maxRows

        bands =
            if wraps then
                (layerCount + maxColumns - 1) // maxColumns

            else
                1

        perBand =
            if wraps then
                (layerCount + bands - 1) // bands

            else
                max 1 layerCount

        rowsOfLayer layer =
            Dict.get layer rowCounts |> Maybe.withDefault 0

        bandRows band =
            List.range (band * perBand) (band * perBand + perBand - 1)
                |> List.map rowsOfLayer
                |> List.maximum
                |> Maybe.withDefault 0
                |> max 1

        bandHeight band =
            bandRows band * nodeHeight + (bandRows band - 1) * rowGap

        bandTop band =
            margin
                + List.sum (List.map (\earlier -> bandHeight earlier + bandGap) (List.range 0 (band - 1)))

        columnOf layer =
            let
                inBand =
                    modBy perBand layer
            in
            if odd (layer // perBand) then
                perBand - 1 - inBand

            else
                inBand

        odd n =
            modBy 2 n == 1

        positions =
            List.map
                (\( node, row ) ->
                    { node = node
                    , x = margin + columnOf node.layer * (nodeWidth + columnGap)
                    , y = bandTop (node.layer // perBand) + row * (nodeHeight + rowGap)
                    }
                )
                indexed
    in
    { nodes = positions
    , width =
        if List.isEmpty graph.nodes then
            0

        else
            margin * 2 + nodeWidth + (perBand - 1) * (nodeWidth + columnGap)
    , height =
        if List.isEmpty graph.nodes then
            0

        else
            bandTop (bands - 1) + bandHeight (bands - 1) + margin
    }


indexNode : GraphNode -> ( Dict Int Int, List ( GraphNode, Int ) ) -> ( Dict Int Int, List ( GraphNode, Int ) )
indexNode node ( seen, acc ) =
    let
        row =
            Dict.get node.layer seen |> Maybe.withDefault 0
    in
    ( Dict.insert node.layer (row + 1) seen
    , acc ++ [ ( node, row ) ]
    )



-- VIEWPORT


{-| The height, in pixels, the graph's viewport asks for at a given width: what
the layout needs at the scale that fits its width (never above 100%), at least
240 px. The page caps it at 70% of the window height, so the viewport follows
the content instead of keeping a fixed height.
-}
viewportHeight : Float -> Layout -> Float
viewportHeight width box =
    if box.width <= 0 || box.height <= 0 || width <= 0 then
        240

    else
        max 240 (toFloat box.height * min 1 (width / toFloat box.width))


{-| Scale and center the whole graph in the viewport. An empty layout keeps the
identity, so `fit` never divides by zero.
-}
fit : Size -> Layout -> Viewport
fit viewportSize box =
    if box.width <= 0 || box.height <= 0 || viewportSize.width <= 0 || viewportSize.height <= 0 then
        { scale = 1, x = 0, y = 0 }

    else
        let
            scale =
                clamp fitMinScale
                    maxScale
                    (min
                        (viewportSize.width / toFloat box.width)
                        (viewportSize.height / toFloat box.height)
                    )
        in
        { scale = scale
        , x = (viewportSize.width - toFloat box.width * scale) / 2
        , y = (viewportSize.height - toFloat box.height * scale) / 2
        }


{-| Zoom by a factor around a point in viewport coordinates, so the graph stays
under the cursor. The scale stays between 25% and 400%, except that a fitted
view may already sit below 25% so a wide workflow still shows every node: the
floor is then the current scale, so zooming out from a fitted view never snaps
the graph back up to 25%.
-}
zoomAt : Float -> Float -> Float -> Viewport -> Viewport
zoomAt centerX centerY factor viewport =
    let
        floor =
            min minScale viewport.scale

        scale =
            clamp floor maxScale (viewport.scale * factor)

        ratio =
            scale / viewport.scale
    in
    { scale = scale
    , x = centerX - (centerX - viewport.x) * ratio
    , y = centerY - (centerY - viewport.y) * ratio
    }


{-| Move the graph by a number of pixels.
-}
pan : Float -> Float -> Viewport -> Viewport
pan dx dy viewport =
    { viewport | x = viewport.x + dx, y = viewport.y + dy }


{-| The single SVG transform the graph `<g>` carries.
-}
transform : Viewport -> String
transform viewport =
    "translate("
        ++ String.fromFloat viewport.x
        ++ ","
        ++ String.fromFloat viewport.y
        ++ ") scale("
        ++ String.fromFloat viewport.scale
        ++ ")"
