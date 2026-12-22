module Mnemo.DebugView exposing (view)

{-| The Debug view of a step: in the place of the run graph, the step, every
step it depends on and every step that depends on it, with the statuses and the
blocking steps named; below it, the dialog the step run had with the model, read
on demand.

The dependencies come from `Mnemo.Dependencies`, the layout from
`Mnemo.Layout`, and the trace from `Mnemo.State`. The module only renders.

-}

import Dict
import Html exposing (Html, div, h3, pre, section, span, strong, text)
import Html.Attributes as A
import Html.Events as Ev
import Json.Decode as D
import Mnemo.Decode as Decode
import Mnemo.Dependencies as Dependencies
import Mnemo.Layout as Layout
import Mnemo.Parts exposing (noticeText)
import Mnemo.State exposing (Model, Msg(..), TraceState(..), shownStepRunKey)
import Mnemo.Status as Status
import Studio.DesignSystem.Components as UI
import Studio.DesignSystem.Tokens as Tokens
import Svg
import Svg.Attributes as SA
import Svg.Events as SE


view : Model -> Decode.Graph -> String -> Html Msg
view model graph step =
    let
        subgraph =
            graphOf graph step

        result =
            Layout.layout subgraph

        size =
            Layout.sizeOrDefault model.graphSize

        viewport =
            Layout.fit size result

        positionById =
            Dict.fromList (List.map (\position -> ( position.node.id, position )) result.nodes)

        statusById =
            case model.runDetail of
                Just detail ->
                    Dict.fromList (List.map (\s -> ( s.id, s.status )) detail.steps)

                Nothing ->
                    Dict.empty
    in
    div
        [ A.class "mnemo-debug"
        , A.attribute "role" "region"
        , A.attribute "aria-label" "Debug view"
        , Ev.on "keydown" escapeDecoder
        ]
        [ div [ A.class "mnemo-debug-head" ]
            [ UI.btn { label = "Back to the run graph", enabled = True, onPress = CloseDebug }
            , span [ A.class "mnemo-run-subtitle" ] [ text ("Debug of " ++ step) ]
            ]
        , div [ A.class "mnemo-debug-body" ]
            [ div [ A.class "mnemo-debug-graph" ]
                [ viewSvg model graph subgraph result viewport size positionById statusById step ]
            , viewBlocking model graph step
            ]
        , viewDialog model
        ]


{-| The subgraph the Debug view draws: the step, its ancestors and its
descendants, and the edges between them. A step that is neither is not drawn.
-}
graphOf : Decode.Graph -> String -> Decode.Graph
graphOf graph step =
    let
        ids =
            Dependencies.debug graph step

        kept id =
            List.member id ids
    in
    { graph
        | nodes = List.filter (\node -> kept node.id) graph.nodes
        , edges = List.filter (\edge -> kept edge.from && kept edge.to) graph.edges
    }


viewSvg : Model -> Decode.Graph -> Decode.Graph -> Layout.Layout -> Layout.Viewport -> Layout.Size -> Dict.Dict String Layout.NodePosition -> Dict.Dict String String -> String -> Html Msg
viewSvg model graph subgraph result viewport size positionById statusById debugged =
    let
        tokens =
            Tokens.tokens model.theme
    in
    Svg.svg
        [ SA.width (String.fromFloat size.width)
        , SA.height (String.fromFloat size.height)
        , SA.viewBox ("0 0 " ++ String.fromFloat size.width ++ " " ++ String.fromFloat size.height)
        , SA.class "mnemo-graph mnemo-debug-graph"
        , A.attribute "role" "img"
        , A.attribute "aria-label" ("Dependencies of " ++ debugged)
        ]
        [ Svg.g [ SA.transform (Layout.transform viewport) ]
            (List.map (viewEdge tokens positionById) subgraph.edges
                ++ List.map (viewNode tokens statusById debugged) result.nodes
            )
        ]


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


viewNode : Tokens.Tokens -> Dict.Dict String String -> String -> Layout.NodePosition -> Svg.Svg Msg
viewNode tokens statusById debugged position =
    let
        status =
            Dict.get position.node.id statusById |> Maybe.withDefault "pending"

        statusText =
            Status.label status
                ++ (if position.node.foreach then
                        " · fans out"

                    else
                        ""
                   )

        selected =
            position.node.id == debugged
    in
    Svg.g
        [ SA.class
            ("mnemo-node mnemo-node-clickable mnemo-debug-node"
                ++ (if selected then
                        " mnemo-node-selected"

                    else
                        ""
                   )
            )
        , A.attribute "tabindex" "0"
        , A.attribute "role" "button"
        , A.attribute "aria-pressed"
            (if selected then
                "true"

             else
                "false"
            )
        , A.attribute "aria-label"
            (position.node.id ++ ", " ++ statusText ++ ", debug this step")
        , SE.onClick (DebugSelect position.node.id)
        , SE.on "keydown" (activationDecoder (DebugSelect position.node.id))
        ]
        [ Svg.rect
            [ SA.x (String.fromInt position.x)
            , SA.y (String.fromInt position.y)
            , SA.width (String.fromInt Layout.nodeWidth)
            , SA.height (String.fromInt Layout.nodeHeight)
            , SA.rx "6"
            , SA.ry "6"
            , SA.fill (toneColor tokens (Status.tone status))
            , SA.stroke
                (if selected then
                    tokens.focus

                 else
                    tokens.border
                )
            , SA.strokeWidth
                (if selected then
                    "3"

                 else
                    "1"
                )
            ]
            []
        , Svg.text_
            [ SA.x (String.fromInt (position.x + 10))
            , SA.y (String.fromInt (position.y + 21))
            , SA.fill tokens.accentText
            , SA.fontSize (String.fromInt tokens.fontSm)
            , SA.fontWeight "600"
            ]
            [ Svg.title [] [ Svg.text position.node.id ]
            , Svg.text (nodeLabel position.node.id)
            ]
        , Svg.text_
            [ SA.x (String.fromInt (position.x + 10))
            , SA.y (String.fromInt (position.y + 38))
            , SA.fill tokens.accentText
            , SA.fontSize (String.fromInt tokens.fontXs)
            ]
            [ Svg.text statusText ]
        ]


{-| The ancestors that block a step that has not finished, each named with its
status. A finished step has no blocking ancestor.
-}
viewBlocking : Model -> Decode.Graph -> String -> Html Msg
viewBlocking model graph step =
    case model.runDetail of
        Nothing ->
            text ""

        Just detail ->
            case Dependencies.blocking graph detail.steps step of
                [] ->
                    text ""

                blockers ->
                    div [ A.class "mnemo-debug-blocking", A.attribute "role" "status" ]
                        (strong [] [ text "Blocking this step" ]
                            :: List.map
                                (\( id, status ) ->
                                    div [ A.class "mnemo-debug-blocker" ]
                                        [ text (id ++ " (" ++ Status.label status ++ ") blocks " ++ step ++ ".") ]
                                )
                                blockers
                        )


{-| The dialog the step run had with the model. Each case where there is no
dialog is said in words: no step run, not read, loading, the console does not
serve the route, a mode that kept no content, a step run that made no call, or a
failed read with its retry.
-}
viewDialog : Model -> Html Msg
viewDialog model =
    section
        [ A.class "mnemo-debug-dialog"
        , A.attribute "aria-label" "Dialog with the model"
        ]
        [ div [ A.class "mnemo-debug-dialog-head" ]
            [ h3 [ A.class "mnemo-inspector-title" ] [ text "Dialog with the model" ]
            , UI.btn { label = "Reload", enabled = True, onPress = ReloadTrace }
            ]
        , case shownStepRunKey model of
            Nothing ->
                div [ A.class "muted" ] [ text "This step has no step run, so it has no dialog." ]

            Just _ ->
                viewTraceState model.trace
        ]


viewTraceState : TraceState -> Html Msg
viewTraceState trace =
    case trace of
        TraceIdle ->
            div [ A.class "muted" ] [ text "The dialog is not read yet." ]

        TraceLoading _ ->
            div [ A.class "muted" ] [ text "Loading the dialog…" ]

        TraceMissing _ ->
            div [ A.class "muted" ] [ text "This console does not serve the dialog of the step run." ]

        TraceFailed _ message ->
            div []
                [ noticeText "mnemo-notice-error" message
                , UI.btn { label = "Retry the dialog", enabled = True, onPress = ReloadTrace }
                ]

        TraceLoaded _ value ->
            if List.isEmpty value.calls then
                div [ A.class "muted" ] [ text (emptyText value) ]

            else
                div [ A.class "mnemo-debug-calls" ]
                    (List.indexedMap (viewCall (List.length value.calls)) value.calls)


emptyText : Decode.Trace -> String
emptyText trace =
    case trace.unavailable of
        Just why ->
            why

        Nothing ->
            case trace.mode of
                Just mode ->
                    "The content of the calls was not recorded in mode " ++ mode ++ "."

                Nothing ->
                    "This step run made no model call."


viewCall : Int -> Int -> Decode.TraceCall -> Html Msg
viewCall total index call =
    let
        last =
            index == total - 1
    in
    Html.details
        (A.class "mnemo-debug-call"
            :: (if last then
                    [ A.attribute "open" "" ]

                else
                    []
               )
        )
        (Html.summary []
            [ text ("Call " ++ String.fromInt call.index) ]
            :: List.map viewMessage call.messages
            ++ [ viewBlock "Response" call.response
               , viewBlock "Reasoning" call.reasoning
               ]
            ++ List.map viewToolCall call.toolCalls
        )


viewMessage : Decode.TraceMessage -> Html Msg
viewMessage message =
    div [ A.class "mnemo-debug-message" ]
        [ div [ A.class "mnemo-debug-role" ] [ text message.role ]
        , pre [ A.class "mnemo-debug-text" ] [ text message.content ]
        ]


viewBlock : String -> Maybe String -> Html Msg
viewBlock name maybeText =
    case maybeText of
        Nothing ->
            text ""

        Just value ->
            div [ A.class "mnemo-debug-block" ]
                [ div [ A.class "mnemo-debug-role" ] [ text name ]
                , pre [ A.class "mnemo-debug-text" ] [ text value ]
                ]


viewToolCall : Decode.TraceToolCall -> Html Msg
viewToolCall call =
    div [ A.class "mnemo-debug-tool" ]
        [ div [ A.class "mnemo-debug-role" ] [ text ("tool " ++ call.name) ]
        , viewBlock "arguments" call.arguments
        , viewBlock "output" call.output
        ]


escapeDecoder : D.Decoder Msg
escapeDecoder =
    D.field "key" D.string
        |> D.andThen
            (\key ->
                if key == "Escape" then
                    D.succeed CloseDebug

                else
                    D.fail "ignored key"
            )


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


nodeLabel : String -> String
nodeLabel id =
    if String.length id > 18 then
        String.left 17 id ++ "…"

    else
        id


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
