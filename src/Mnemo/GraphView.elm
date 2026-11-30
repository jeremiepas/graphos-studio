module Mnemo.GraphView exposing (viewDetail)

{-| The graph view: the selected run's SVG graph, its legend, and the selected
step run. The run list is its own module (`Mnemo.RunList`); these functions only
render, the state and messages live in `Mnemo.State`.
-}

import Dict
import Html exposing (Html, div, span, text)
import Html.Attributes as A
import Html.Events as Ev
import Json.Decode as D
import Mnemo.Decode as Decode exposing (Graph)
import Mnemo.Format as Format
import Mnemo.Layout as Layout
import Mnemo.Parts exposing (statusBadge, viewNotice)
import Mnemo.State exposing (Model, Msg(..), graphViewportId)
import Mnemo.Status as Status
import Studio.DesignSystem.Components as UI
import Studio.DesignSystem.Tokens as Tokens exposing (Theme)
import Svg
import Svg.Attributes as SA
import Svg.Events as SE


viewDetail : Model -> Html Msg
viewDetail model =
    div [ A.class "mnemo-detail" ] <|
        [ Maybe.map (viewNotice model) model.runDetailNotice
            |> Maybe.withDefault (text "")
        , case model.selectedRun of
            Nothing ->
                UI.emptyState "Select a run to see its graph."

            Just _ ->
                viewSelectedRun model
        ]


viewSelectedRun : Model -> Html Msg
viewSelectedRun model =
    case model.graphNotice of
        Just notice ->
            viewNotice model notice

        Nothing ->
            case model.graph of
                Nothing ->
                    UI.emptyState "Loading the graph…"

                Just graph ->
                    viewGraph model graph


viewGraph : Model -> Graph -> Html Msg
viewGraph model graph =
    let
        result =
            Layout.layout graph

        size =
            Layout.sizeOrDefault model.graphSize

        viewport =
            Maybe.withDefault (Layout.fit size result) model.graphViewport

        positionById =
            Dict.fromList (List.map (\position -> ( position.node.id, position )) result.nodes)

        statusById =
            case model.runDetail of
                Just detail ->
                    Dict.fromList (List.map (\step -> ( step.id, step.status )) detail.steps)

                Nothing ->
                    Dict.empty

        stepRunByStep =
            case model.runDetail of
                Just detail ->
                    Dict.fromList
                        (List.map
                            (\step -> ( step.id, List.head (List.reverse step.stepRuns) ))
                            detail.steps
                        )

                Nothing ->
                    Dict.empty
    in
    div []
        [ div [ A.class "mnemo-detail-title" ] [ text (graph.workflow ++ " · " ++ graph.run) ]
        , div [ A.class "mnemo-graph-layout" ]
            [ div [ A.class "mnemo-graph-main" ]
                [ viewGraphToolbar viewport
                , div [ A.class "mnemo-graph-scroll" ]
                    [ div [ A.id graphViewportId, A.class "mnemo-graph-viewport" ]
                        [ viewSvg model graph result viewport size positionById statusById stepRunByStep ]
                    ]
                , viewLegend model.theme
                ]
            , div [ A.class "mnemo-graph-side" ] [ viewStepRun model ]
            ]
        ]


{-| The zoom controls: zoom out is disabled when the view sits at or below the
25% floor, which a fitted wide workflow does, so the button never looks like it
zooms in.
-}
viewGraphToolbar : Layout.Viewport -> Html Msg
viewGraphToolbar viewport =
    div [ A.class "mnemo-graph-toolbar" ]
        [ UI.iconButton
            { icon = "−"
            , label = "Zoom out"
            , enabled = viewport.scale > Layout.minScale
            , onPress = ZoomBy 0.8
            }
        , UI.iconButton
            { icon = "+"
            , label = "Zoom in"
            , enabled = True
            , onPress = ZoomBy 1.25
            }
        , UI.btn
            { label = "Fit"
            , enabled = True
            , onPress = FitGraph
            }
        ]


viewSvg : Model -> Graph -> Layout.Layout -> Layout.Viewport -> Layout.Size -> Dict.Dict String Layout.NodePosition -> Dict.Dict String String -> Dict.Dict String (Maybe Decode.StepRun) -> Html Msg
viewSvg model graph result viewport size positionById statusById stepRunByStep =
    let
        tokens =
            Tokens.tokens model.theme
    in
    Svg.svg
        [ SA.width (String.fromFloat size.width)
        , SA.height (String.fromFloat size.height)
        , SA.viewBox ("0 0 " ++ String.fromFloat size.width ++ " " ++ String.fromFloat size.height)
        , SA.class "mnemo-graph"
        , A.attribute "role" "img"
        , A.attribute "aria-label" ("Graph of " ++ graph.workflow)
        , A.attribute "tabindex" "0"
        , Ev.custom "wheel"
            (D.map
                (\msg ->
                    { message = msg, stopPropagation = True, preventDefault = True }
                )
                wheelDecoder
            )
        , Ev.on "mousedown" (mousePosition StartDrag)
        , Ev.on "mousemove" (mousePosition DragTo)
        , Ev.on "mouseup" (D.succeed EndDrag)
        , Ev.on "mouseleave" (D.succeed EndDrag)
        , Ev.on "keydown" graphKeyDecoder
        ]
        [ Svg.g [ SA.transform (Layout.transform viewport) ]
            (List.map (viewEdge tokens positionById) graph.edges
                ++ List.map (viewNode tokens statusById stepRunByStep) result.nodes
            )
        ]


mousePosition : (Float -> Float -> Msg) -> D.Decoder Msg
mousePosition toMsg =
    D.map2 toMsg (D.field "clientX" D.float) (D.field "clientY" D.float)


wheelDecoder : D.Decoder Msg
wheelDecoder =
    D.map3 (\ctrl meta delta -> ( ctrl, meta, delta ))
        (D.field "ctrlKey" D.bool)
        (D.field "metaKey" D.bool)
        (D.field "deltaY" D.float)
        |> D.andThen
            (\( ctrl, meta, delta ) ->
                if ctrl || meta then
                    D.succeed (WheelZoom delta)

                else
                    D.fail "a plain wheel scrolls the page"
            )


graphKeyDecoder : D.Decoder Msg
graphKeyDecoder =
    D.field "key" D.string
        |> D.andThen
            (\key ->
                if List.member key [ "ArrowRight", "ArrowLeft", "ArrowUp", "ArrowDown" ] then
                    D.succeed (GraphKey key)

                else
                    D.fail "ignored key"
            )


viewEdge : Tokens.Tokens -> Dict.Dict String Layout.NodePosition -> Decode.GraphEdge -> Svg.Svg Msg
viewEdge tokens positions edge =
    case ( Dict.get edge.from positions, Dict.get edge.to positions ) of
        ( Just source, Just target ) ->
            Svg.line
                ([ SA.x1 (String.fromInt (source.x + Layout.nodeWidth // 2))
                 , SA.y1 (String.fromInt (source.y + Layout.nodeHeight // 2))
                 , SA.x2 (String.fromInt (target.x + Layout.nodeWidth // 2))
                 , SA.y2 (String.fromInt (target.y + Layout.nodeHeight // 2))
                 , SA.stroke
                    (if edge.implied then
                        tokens.canvasEdge

                     else
                        tokens.textMuted
                    )
                 , SA.strokeWidth "1.5"
                 ]
                    ++ (if edge.implied then
                            [ SA.strokeDasharray "5 4" ]

                        else
                            []
                       )
                )
                []

        _ ->
            Svg.g [] []


viewNode : Tokens.Tokens -> Dict.Dict String String -> Dict.Dict String (Maybe Decode.StepRun) -> Layout.NodePosition -> Svg.Svg Msg
viewNode tokens statusById stepRunByStep position =
    let
        status =
            Dict.get position.node.id statusById |> Maybe.withDefault "pending"

        fill =
            toneColor tokens (Status.tone status)

        stepRun =
            Dict.get position.node.id stepRunByStep |> Maybe.withDefault Nothing

        statusText =
            Status.label status
                ++ (if position.node.foreach then
                        " · fans out"

                    else
                        ""
                   )

        baseAttributes =
            [ SA.class
                ("mnemo-node"
                    ++ (if stepRun == Nothing then
                            ""

                        else
                            " mnemo-node-clickable"
                       )
                )
            ]

        interactiveAttributes =
            case stepRun of
                Nothing ->
                    []

                Just record ->
                    [ A.attribute "tabindex" "0"
                    , A.attribute "role" "button"
                    , A.attribute "aria-label"
                        (position.node.id ++ ", " ++ statusText ++ ", open the step run")
                    , SE.onClick (OpenStepRun record.key)
                    , SE.on "keydown" (activationDecoder (OpenStepRun record.key))
                    ]
    in
    Svg.g (baseAttributes ++ interactiveAttributes)
        [ Svg.rect
            [ SA.x (String.fromInt position.x)
            , SA.y (String.fromInt position.y)
            , SA.width (String.fromInt Layout.nodeWidth)
            , SA.height (String.fromInt Layout.nodeHeight)
            , SA.rx "6"
            , SA.ry "6"
            , SA.fill fill
            , SA.stroke tokens.border
            , SA.strokeWidth "1"
            ]
            []
        , Svg.text_
            [ SA.x (String.fromInt (position.x + 10))
            , SA.y (String.fromInt (position.y + 21))
            , SA.fill tokens.accentText
            , SA.fontSize (String.fromInt tokens.fontSm)
            , SA.fontWeight "600"
            ]
            [ Svg.text position.node.id ]
        , Svg.text_
            [ SA.x (String.fromInt (position.x + 10))
            , SA.y (String.fromInt (position.y + 38))
            , SA.fill tokens.accentText
            , SA.fontSize (String.fromInt tokens.fontXs)
            ]
            [ Svg.text statusText ]
        ]


activationDecoder : msg -> D.Decoder msg
activationDecoder msg =
    D.field "key" D.string
        |> D.andThen
            (\key ->
                if key == "Enter" || key == " " then
                    D.succeed msg

                else
                    D.fail "ignored key"
            )


toneColor : Tokens.Tokens -> Status.Tone -> String
toneColor tokens tone =
    case tone of
        Status.Success ->
            tokens.success

        Status.Danger ->
            tokens.danger

        Status.Warning ->
            tokens.warning

        Status.Accent ->
            tokens.accent

        Status.Muted ->
            tokens.textMuted


viewLegend : Theme -> Html Msg
viewLegend theme =
    let
        tokens =
            Tokens.tokens theme

        statusItem status =
            div [ A.class "mnemo-legend-item" ]
                [ span
                    [ A.class "mnemo-swatch"
                    , A.style "background" (toneColor tokens (Status.tone status))
                    ]
                    []
                , span [] [ text (Status.label status) ]
                ]

        edgeItem cls label =
            div [ A.class "mnemo-legend-item" ]
                [ span [ A.class ("mnemo-swatch " ++ cls) ] []
                , span [] [ text label ]
                ]
    in
    div [ A.class "mnemo-legend" ]
        (List.map statusItem
            [ "passed", "failed", "running", "waiting", "pending", "skipped" ]
            ++ [ edgeItem "mnemo-swatch-edge" "dependency"
               , edgeItem "mnemo-swatch-implied" "implied dependency"
               , div [ A.class "mnemo-legend-item" ]
                    [ span [] [ text "· fans out" ] ]
               ]
        )


viewStepRun : Model -> Html Msg
viewStepRun model =
    case model.stepRunNotice of
        Just notice ->
            viewNotice model notice

        Nothing ->
            case model.stepRun of
                Nothing ->
                    div [ A.class "muted" ]
                        [ text "Select a step node with a step run to see its status, attempt and token use." ]

                Just detail ->
                    UI.panel "Step run"
                        [ div [ A.class "mnemo-run-head" ]
                            [ span [ A.class "mnemo-run-title" ] [ text detail.key ]
                            , statusBadge detail.status
                            ]
                        , div [ A.class "mnemo-run-meta" ]
                            [ text ("attempt " ++ String.fromInt detail.attempt) ]
                        , div [ A.class "mnemo-run-tokens" ]
                            [ span [ A.title (String.fromInt detail.cardTokens ++ " card tokens") ]
                                [ text ("card " ++ Format.formatTokens (Just detail.cardTokens)) ]
                            , span [ A.title (String.fromInt detail.promptTokens ++ " prompt tokens") ]
                                [ text ("prompt " ++ Format.formatTokens (Just detail.promptTokens)) ]
                            ]
                        , case detail.reason of
                            Nothing ->
                                text ""

                            Just reason ->
                                div [ A.class "mnemo-run-meta" ] [ text ("reason " ++ reason) ]
                        ]
