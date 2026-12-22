module Mnemo.LayoutTest exposing (suite)

import Expect
import Json.Decode as D
import Mnemo.Decode as Decode exposing (Graph, GraphEdge, GraphNode)
import Mnemo.Fixtures as Fixtures
import Mnemo.Layout as Layout
import Mnemo.Status as Status
import Set
import Test exposing (Test, describe, test)


decodeGraph : String -> Graph
decodeGraph raw =
    case D.decodeString Decode.graphDecoder raw of
        Ok graph ->
            graph

        Err _ ->
            Graph "" "" [] []


xOf : String -> Layout.Layout -> Int
xOf id result =
    result.nodes
        |> List.filter (\position -> position.node.id == id)
        |> List.head
        |> Maybe.map .x
        |> Maybe.withDefault -1


yOf : String -> Layout.Layout -> Int
yOf id result =
    result.nodes
        |> List.filter (\position -> position.node.id == id)
        |> List.head
        |> Maybe.map .y
        |> Maybe.withDefault -1


chain : Int -> Graph
chain count =
    Graph "r"
        "w"
        (List.map (\n -> GraphNode ("s" ++ String.fromInt (n + 1)) "llm" n False) (List.range 0 (count - 1)))
        []


suite : Test
suite =
    describe "Mnemo.Layout"
        [ test "the fixture graph places four nodes in three layers" <|
            \_ ->
                let
                    result =
                        Layout.layout (decodeGraph Fixtures.graphJson)
                in
                Expect.all
                    [ \_ -> Expect.equal 4 (List.length result.nodes)
                    , \_ -> Expect.equal [ 0, 1, 1, 2 ] (List.map (\position -> position.node.layer) result.nodes)
                    , \_ -> Expect.equal True (xOf "plan" result < xOf "code" result)
                    , \_ -> Expect.equal (xOf "code" result) (xOf "docs" result)
                    , \_ -> Expect.equal True (xOf "code" result < xOf "gate" result)
                    ]
                    ()
        , test "a chain is one node per layer" <|
            \_ ->
                let
                    graph =
                        Graph "r"
                            "w"
                            [ GraphNode "a" "llm" 0 False
                            , GraphNode "b" "llm" 1 False
                            , GraphNode "c" "llm" 2 False
                            ]
                            [ GraphEdge "a" "b" False, GraphEdge "b" "c" False ]

                    result =
                        Layout.layout graph
                in
                Expect.equal [ 0, 1, 2 ] (List.map (\position -> position.node.layer) result.nodes)
        , test "a branch and a join share a column and split a row" <|
            \_ ->
                let
                    graph =
                        Graph "r"
                            "w"
                            [ GraphNode "a" "llm" 0 False
                            , GraphNode "b" "llm" 1 False
                            , GraphNode "c" "llm" 1 False
                            , GraphNode "d" "llm" 2 False
                            ]
                            [ GraphEdge "a" "b" False
                            , GraphEdge "a" "c" False
                            , GraphEdge "b" "d" False
                            , GraphEdge "c" "d" False
                            ]

                    result =
                        Layout.layout graph
                in
                Expect.all
                    [ \_ -> Expect.equal (xOf "b" result) (xOf "c" result)
                    , \_ -> Expect.notEqual (yOf "b" result) (yOf "c" result)
                    , \_ -> Expect.equal True (xOf "a" result < xOf "b" result && xOf "b" result < xOf "d" result)
                    ]
                    ()
        , test "a single node is at the margin" <|
            \_ ->
                Layout.layout (Graph "r" "w" [ GraphNode "only" "human" 0 False ] [])
                    |> .nodes
                    |> List.head
                    |> Maybe.map (\position -> ( position.x, position.y ))
                    |> Expect.equal (Just ( 32, 32 ))
        , test "an implied edge stays in the graph" <|
            \_ ->
                decodeGraph Fixtures.graphJson
                    |> .edges
                    |> List.filter .implied
                    |> List.length
                    |> Expect.equal 1
        , test "every status maps to a token role and a text label" <|
            \_ ->
                Expect.equal
                    [ ( "passed", Status.Success, "passed" )
                    , ( "failed", Status.Danger, "failed" )
                    , ( "running", Status.Accent, "running" )
                    , ( "waiting", Status.Warning, "waiting" )
                    , ( "pending", Status.Muted, "pending" )
                    , ( "skipped", Status.Muted, "skipped" )
                    ]
                    (List.map (\status -> ( status, Status.tone status, Status.label status ))
                        [ "passed", "failed", "running", "waiting", "pending", "skipped" ]
                    )
        , test "fitting a 16-node layout keeps every node in the viewport" <|
            \_ ->
                let
                    graph =
                        Graph "r"
                            "w"
                            (List.indexedMap
                                (\index _ ->
                                    GraphNode ("n" ++ String.fromInt index) "llm" (modBy 9 index) False
                                )
                                (List.range 0 15)
                            )
                            []

                    result =
                        Layout.layout graph

                    size =
                        { width = 1000, height = 600 }

                    viewport =
                        Layout.fit size result

                    inside position =
                        toFloat position.x
                            * viewport.scale
                            + viewport.x
                            >= 0
                            && toFloat position.y
                            * viewport.scale
                            + viewport.y
                            >= 0
                            && (toFloat position.x + toFloat Layout.nodeWidth)
                            * viewport.scale
                            + viewport.x
                            <= size.width
                            && (toFloat position.y + toFloat Layout.nodeHeight)
                            * viewport.scale
                            + viewport.y
                            <= size.height
                in
                Expect.all
                    [ \_ -> Expect.equal 16 (List.length result.nodes)
                    , \_ -> Expect.equal True (List.all inside result.nodes)
                    , \_ -> Expect.equal True (viewport.scale <= Layout.maxScale)
                    , \_ -> Expect.equal True (viewport.scale >= Layout.fitMinScale)
                    , \_ -> Expect.equal True (viewport.x >= 0 && viewport.y >= 0)
                    ]
                    ()
        , test "zoom stays between 25% and 400%" <|
            \_ ->
                let
                    start =
                        { scale = 1, x = 0, y = 0 }

                    zoomedIn =
                        Layout.zoomAt 500 300 10 start

                    zoomedOut =
                        Layout.zoomAt 500 300 0.0001 start
                in
                Expect.all
                    [ \_ -> Expect.within (Expect.Absolute 0.0001) Layout.maxScale zoomedIn.scale
                    , \_ -> Expect.within (Expect.Absolute 0.0001) Layout.minScale zoomedOut.scale
                    ]
                    ()
        , test "zooming out of a fitted view never zooms in" <|
            \_ ->
                let
                    fitted =
                        { scale = 0.09, x = 0, y = 0 }
                in
                Expect.all
                    [ \_ -> Expect.atMost 0.09 (Layout.zoomAt 500 300 0.8 fitted).scale
                    , \_ -> Expect.within (Expect.Absolute 0.0001) 0.1125 (Layout.zoomAt 500 300 1.25 fitted).scale
                    ]
                    ()
        , test "panning by the step moves the view by that many pixels" <|
            \_ ->
                let
                    moved =
                        Layout.pan Layout.panStep 0 { scale = 1, x = 0, y = 0 }
                in
                Expect.all
                    [ \_ -> Expect.within (Expect.Absolute 0.0001) Layout.panStep moved.x
                    , \_ -> Expect.within (Expect.Absolute 0.0001) 0 moved.y
                    , \_ -> Expect.within (Expect.Absolute 0.0001) 1 moved.scale
                    ]
                    ()
        , test "the transform carries the translation and the scale" <|
            \_ ->
                Layout.transform { scale = 2, x = 10, y = 20 }
                    |> Expect.equal "translate(10,20) scale(2)"
        , test "a 14-step chain wraps into bands and fits at 70% or more in 1000 x 500" <|
            \_ ->
                let
                    graph =
                        chain 14

                    result =
                        Layout.layout graph

                    viewport =
                        Layout.fit { width = 1000, height = 500 } result
                in
                Expect.all
                    [ \_ -> Expect.atLeast 0.7 viewport.scale
                    , \_ -> Expect.equal 14 (List.length result.nodes)
                    , \_ -> Expect.equal 3 (Set.size (Set.fromList (List.map .y result.nodes)))
                    ]
                    ()
        , test "a wrapped chain snakes: the node after a band's last column sits right below it" <|
            \_ ->
                let
                    result =
                        Layout.layout (chain 14)
                in
                Expect.all
                    [ \_ -> Expect.equal (xOf "s5" result) (xOf "s6" result)
                    , \_ -> Expect.equal True (yOf "s5" result < yOf "s6" result)
                    , \_ -> Expect.equal (xOf "s10" result) (xOf "s11" result)
                    ]
                    ()
        , test "no two nodes of a wrapped chain overlap" <|
            \_ ->
                let
                    spots =
                        List.map (\position -> ( position.x, position.y )) (Layout.layout (chain 14)).nodes
                in
                Expect.equal 14 (Set.size (Set.fromList spots))
        , test "a chain of five layers does not wrap" <|
            \_ ->
                Expect.equal 1 (Set.size (Set.fromList (List.map .y (Layout.layout (chain 5)).nodes)))
        , test "the viewport height follows the content and never drops under 240" <|
            \_ ->
                Expect.all
                    [ \_ -> Expect.equal 240 (Layout.viewportHeight 1000 (Layout.layout (chain 2)))
                    , \_ -> Expect.atLeast 240 (Layout.viewportHeight 1000 (Layout.layout (chain 14)))
                    , \_ -> Expect.equal 240 (Layout.viewportHeight 0 (Layout.layout (chain 14)))
                    ]
                    ()
        ]
