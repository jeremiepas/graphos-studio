module Mnemo.GraphView exposing (viewDetail)

{-| The graph view: the selected run's SVG graph, its legend, and the selected
step run. The run list is its own module (`Mnemo.RunList`); these functions only
render, the state and messages live in `Mnemo.State`.
-}

import Dict
import Html exposing (Html, a, code, div, pre, span, text)
import Html.Attributes as A
import Html.Events as Ev
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.Decode as Decode exposing (Graph)
import Mnemo.Format as Format
import Mnemo.Layout as Layout
import Mnemo.Parts exposing (noticeText, statusBadge, viewNotice)
import Mnemo.Proposal as Proposal
import Mnemo.RunControl as RunControl
import Mnemo.State exposing (Model, Msg(..), canWrite, graphViewportId, rerunAvailability, stepOfOpenStepRun)
import Mnemo.Status as Status
import Mnemo.Summary as Summary
import Mnemo.Thread as Thread
import Studio.DesignSystem.Components as UI
import Studio.DesignSystem.Tokens as Tokens exposing (Theme)
import Svg
import Svg.Attributes as SA
import Svg.Events as SE
import Time


viewDetail : Model -> Html Msg
viewDetail model =
    div [ A.class "mnemo-detail" ] <|
        [ Maybe.map (viewNotice model) model.runDetailNotice
            |> Maybe.withDefault (text "")
        , case model.selectedRun of
            Nothing ->
                UI.emptyState "Select a run to see its graph."

            Just _ ->
                div []
                    [ viewSelectedRun model
                    , viewThread model
                    ]
        ]


viewSelectedRun : Model -> Html Msg
viewSelectedRun model =
    div [ A.class "mnemo-detail-grid" ] <|
        viewGraphArea model
            :: viewProposal model


viewGraphArea : Model -> Html Msg
viewGraphArea model =
    case model.graphNotice of
        Just notice ->
            viewNotice model notice

        Nothing ->
            case model.graph of
                Nothing ->
                    UI.emptyState "Loading the graph…"

                Just graph ->
                    viewGraph model graph


{-| The selected run's title in the conversation and its decisions: the same
name as the list and the graph header, with the workflow and the short id
beside it in secondary text. With no detail yet, the section keeps its plain
label so a person still sees what the panel holds.
-}
viewThreadTitle : Model -> List (Html Msg)
viewThreadTitle model =
    case model.runDetail of
        Just detail ->
            let
                name =
                    Format.runName detail.run.workflow detail.run.key detail.run.params

                secondary =
                    detail.run.workflow ++ " · " ++ Format.shortRunId detail.run.key
            in
            span [ A.class "mnemo-run-title", A.title detail.run.key ] [ text name ]
                :: (if name == secondary then
                        []

                    else
                        [ span [ A.class "mnemo-run-subtitle" ] [ text secondary ] ]
                   )

        Nothing ->
            [ text "Conversation" ]


{-| The conversation of the selected run (design decisions 4 and 5): its steps
in workflow order with their status, a text for the step that waits on a
person, the question or gate of that step, and the brainstorm and proposal
texts a step output names. The texts are read-only; the page never edits one.
-}
viewThread : Model -> Html Msg
viewThread model =
    div [ A.class "mnemo-thread" ]
        [ div [ A.class "mnemo-detail-title" ] (viewThreadTitle model)
        , case ( model.selectedRun, model.runDetail ) of
            ( Just run, Just detail ) ->
                div []
                    ((case model.thread.notice of
                        Nothing ->
                            []

                        Just message ->
                            [ noticeText "mnemo-notice" message ]
                     )
                        ++ viewThreadSteps model run detail.steps model.thread.inbox
                        ++ viewThreadTexts model.thread.stepRuns
                    )

            ( Just _, Nothing ) ->
                UI.emptyState "Loading the run's thread…"

            ( Nothing, _ ) ->
                text ""
        ]


viewThreadSteps : Model -> String -> List Decode.Step -> List Decode.Decision -> List (Html Msg)
viewThreadSteps model run steps inbox =
    let
        threadSteps =
            Thread.stepsOf steps (Thread.inboxFor run inbox)
    in
    if List.isEmpty threadSteps then
        [ UI.emptyState "The run has no step yet." ]

    else
        [ div [ A.class "mnemo-thread-steps" ]
            (List.map (viewThreadStep model) threadSteps)
        ]


viewThreadStep : Model -> Thread.ThreadStep -> Html Msg
viewThreadStep model item =
    div [ A.class "mnemo-thread-step" ]
        ([ span [ A.class "mnemo-thread-step-id" ] [ text item.id ]
         , span [ A.class "mnemo-thread-status" ] [ text (" · " ++ item.status) ]
         ]
            ++ (if item.waiting then
                    [ span [ A.class "mnemo-thread-waiting" ] [ text " · waiting for a person" ] ]

                else
                    []
               )
            ++ (case item.reason of
                    Nothing ->
                        []

                    Just reason ->
                        [ div [ A.class "mnemo-run-meta" ] [ text reason ] ]
               )
            ++ (case item.decision of
                    Nothing ->
                        []

                    Just decision ->
                        div [ A.class "mnemo-thread-ask" ]
                            [ div [ A.class "mnemo-run-meta" ] [ text (Thread.decisionKindText decision.kind) ]
                            , div [ A.class "mnemo-thread-ask-text" ] [ text decision.prompt ]
                            , viewDecision model decision
                            ]
                            :: (if Proposal.isAcceptProposalGate decision then
                                    List.map
                                        (\section ->
                                            div [ A.class "mnemo-gate-proposal" ] [ section ]
                                        )
                                        (viewProposal model)

                                else
                                    []
                               )
               )
        )


viewDecision : Model -> Decode.Decision -> Html Msg
viewDecision model decision =
    let
        state =
            Thread.writeFor decision.stepRun model.thread
    in
    div [ A.class "mnemo-thread-controls" ]
        (viewWriteState decision state
            ++ (case state of
                    Thread.WriteDone _ ->
                        []

                    Thread.WriteRefused _ ->
                        []

                    _ ->
                        viewDecisionForm model decision state
               )
        )


viewWriteState : Decode.Decision -> Thread.WriteState -> List (Html Msg)
viewWriteState decision state =
    case state of
        Thread.WriteIdle ->
            []

        Thread.WriteSending ->
            [ div [ A.class "mnemo-notice" ]
                [ text
                    (if decision.kind == Decode.Question then
                        "Sending the answer…"

                     else
                        "Sending the approval…"
                    )
                ]
            ]

        Thread.WriteDone write ->
            [ div [ A.class "mnemo-notice" ] [ text (recordedText decision.kind write) ] ]

        Thread.WriteRefused write ->
            [ noticeText "mnemo-notice-error" (wonText write) ]

        Thread.WriteFailed message ->
            [ noticeText "mnemo-notice-error" message ]


recordedText : Decode.DecisionKind -> Api.WriteResult -> String
recordedText kind write =
    (case kind of
        Decode.Question ->
            "The console recorded the answer"

        Decode.Approval ->
            "The console recorded the approval"
    )
        ++ (case write.author of
                Nothing ->
                    "."

                Just author ->
                    " of " ++ author
           )
        ++ (case write.time of
                Nothing ->
                    "."

                Just time ->
                    " at " ++ time ++ "."
           )


wonText : Api.WriteResult -> String
wonText write =
    "Another decision won (HTTP 409)"
        ++ (case write.author of
                Nothing ->
                    "."

                Just author ->
                    ", of " ++ author ++ "."
           )
        ++ (if String.isEmpty write.message then
                ""

            else
                " " ++ write.message
           )


viewDecisionForm : Model -> Decode.Decision -> Thread.WriteState -> List (Html Msg)
viewDecisionForm model decision state =
    let
        fields =
            Thread.answerFields decision

        draft =
            Thread.draftFor decision.stepRun model.thread

        sending =
            state == Thread.WriteSending

        ready =
            canWrite model fields draft && not sending
    in
    (case decision.kind of
        Decode.Question ->
            List.map
                (\field ->
                    UI.field
                        (field.label
                            ++ (if field.required then
                                    " *"

                                else
                                    ""
                               )
                        )
                        (UI.textInput
                            { value = Maybe.withDefault "" (Dict.get field.name draft)
                            , placeholder = field.name
                            , onInput = SetAnswer decision.stepRun field.name
                            }
                        )
                )
                fields
                ++ [ div [ A.class "mnemo-thread-action" ]
                        [ UI.btnPrimary
                            { label = "Send the answer"
                            , enabled = ready
                            , onPress = Answer decision.stepRun
                            }
                        ]
                   ]

        Decode.Approval ->
            -- The Approve control is drawn only after the summary of what is
            -- approved (graphos-studio #23).
            [ Summary.viewSummary
                (Summary.gateSummary decision
                    (if Maybe.map (.run >> .key) model.runDetail == Just decision.run then
                        model.runDetail

                     else
                        Nothing
                    )
                    (if model.selectedRun == Just decision.run then
                        Proposal.proposal model.runProposal

                     else
                        Nothing
                    )
                )
            , div [ A.class "mnemo-thread-action" ]
                [ UI.btnPrimary
                    { label = "Approve"
                    , enabled = ready
                    , onPress = Approve decision.stepRun
                    }
                ]
            ]
    )
        ++ (if String.isEmpty model.proposal.by then
                [ div [ A.class "muted" ] [ text "Type your name in the New proposal panel to answer." ] ]

            else
                []
           )


viewThreadTexts : Dict.Dict String Decode.StepRunDetail -> List (Html Msg)
viewThreadTexts stepRuns =
    let
        found =
            Thread.texts stepRuns
    in
    [ viewThreadText "Brainstorm" "The brainstorm is not written yet." found.brainstorm
    , viewThreadText "Proposal" "The proposal is not written yet." found.proposal
    ]


viewThreadText : String -> String -> Maybe Thread.TextItem -> Html Msg
viewThreadText label missing item =
    div [ A.class "mnemo-thread-text" ] <|
        div [ A.class "mnemo-run-title" ]
            [ text
                (case item of
                    Nothing ->
                        label

                    Just found ->
                        label ++ " · " ++ found.path
                )
            ]
            :: (case item of
                    Nothing ->
                        [ div [ A.class "muted" ] [ text missing ] ]

                    Just found ->
                        [ div [ A.class "mnemo-thread-body" ] [ text found.body ] ]
               )


{-| The proposal section of the run view. A `404` shows no section at all, an
error shows the console's message, and a loaded proposal shows the summary, the
Why, the What Changes, the new and modified capabilities, the task counts and
the source path, as the console gave them. A later failed read keeps the last
proposal and offers a retry. The section reads the proposal and writes nothing.
-}
viewProposal : Model -> List (Html Msg)
viewProposal model =
    case model.runProposal of
        Proposal.NotFound ->
            []

        Proposal.Loading ->
            [ proposalSection [ UI.emptyState "Loading the proposal…" ] ]

        Proposal.Error error ->
            [ proposalSection
                ((case error.last of
                    Nothing ->
                        []

                    Just proposal ->
                        viewProposalBody proposal
                 )
                    ++ [ noticeText "mnemo-notice-error" error.message
                       , div [ A.class "mnemo-run-meta" ]
                            [ text
                                ("Last read "
                                    ++ Format.isoFromMillis (Time.posixToMillis error.readAt)
                                    ++ (if error.last == Nothing then
                                            "."

                                        else
                                            ". The last proposal stays; retry to read it again."
                                       )
                                )
                            ]
                       , UI.btn
                            { label = "Retry the proposal"
                            , enabled = True
                            , onPress = Retry
                            }
                       ]
                )
            ]

        Proposal.Loaded loaded ->
            [ proposalSection (viewProposalBody loaded.proposal) ]


{-| The panel of the section, focusable as one group so a keyboard reader can
reach the whole proposal, with a label that names it.
-}
proposalSection : List (Html Msg) -> Html Msg
proposalSection children =
    div
        [ A.class "mnemo-proposal-section"
        , A.tabindex 0
        , A.attribute "role" "group"
        , A.attribute "aria-label" "Proposal of the selected run"
        ]
        [ UI.panel "Proposal" children ]


viewProposalBody : Decode.Proposal -> List (Html Msg)
viewProposalBody proposal =
    [ UI.field "Summary" (text proposal.summary)
    , UI.field "Why" (text proposal.why)
    , UI.field "What Changes" (viewChanges proposal.whatChanges)
    , UI.field "New capabilities" (viewCaps proposal.newCapabilities)
    , UI.field "Modified capabilities" (viewCaps proposal.modifiedCapabilities)
    , UI.field "Tasks"
        (text
            (String.fromInt proposal.tasksDone
                ++ " done, "
                ++ String.fromInt proposal.tasksOpen
                ++ " open"
            )
        )
    , UI.field "Source"
        (div [ A.class "mnemo-proposal-source" ]
            [ code
                [ A.class "mnemo-copy"
                , A.tabindex 0
                , A.attribute "aria-label" "Proposal source path"
                ]
                [ text proposal.sourcePath ]
            , UI.copyButton
                { value = proposal.sourcePath
                , label = "Copy the proposal source path"
                , onPress = CopyDetail proposal.sourcePath
                }
            ]
        )
    ]


viewChanges : List String -> Html Msg
viewChanges changes =
    div [ A.class "mnemo-proposal-changes" ]
        (List.map
            (\change ->
                div [ A.class "mnemo-proposal-change" ] [ text change ]
            )
            changes
        )


viewCaps : List String -> Html Msg
viewCaps caps =
    div [ A.class "mnemo-proposal-caps" ]
        (List.map
            (\cap ->
                div [ A.class "mnemo-proposal-cap" ] [ text cap ]
            )
            caps
        )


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
        [ div [ A.class "mnemo-detail-title" ]
            (viewRunTitle model graph)
        , viewRequeue model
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


{-| The selected run's title in the graph header: its name, with the workflow
and short id beside it in secondary text, and the pull request link when a
settled step run named one. The full key stays as a tooltip. With no detail yet,
the graph header keeps the workflow and key until the detail is read.
-}
viewRunTitle : Model -> Graph -> List (Html Msg)
viewRunTitle model graph =
    case model.runDetail of
        Just detail ->
            let
                name =
                    Format.runName detail.run.workflow detail.run.key detail.run.params

                secondary =
                    detail.run.workflow ++ " · " ++ Format.shortRunId detail.run.key
            in
            [ span [ A.class "mnemo-run-title" ] [ text name ]
            , (if name == secondary then
                text ""

              else
                span [ A.class "mnemo-run-subtitle", A.title detail.run.key ] [ text secondary ]
              )
            , viewPullRequestLink (Format.pullRequest (Dict.values model.thread.stepRuns))
            ]

        Nothing ->
            [ span [ A.class "mnemo-run-title", A.title graph.run ] [ text (graph.workflow ++ " · " ++ graph.run) ] ]


{-| The pull request the selected run links to, `#<number>` beside the name, or
no link when it has none.
-}
viewPullRequestLink : Maybe ( Int, String ) -> Html Msg
viewPullRequestLink maybeRequest =
    case maybeRequest of
        Just ( number, url ) ->
            a [ A.href url, A.class "mnemo-run-pr" ] [ text ("#" ++ String.fromInt number) ]

        Nothing ->
            text ""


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
                        , viewStepRerun model
                        , viewTraceLink detail
                        , viewOutput detail
                        ]


{-| The step run's output, read-only: a string as its text, any other value
pretty-printed, in a block that scrolls instead of growing the page, with a
copy action. A step run with no output says so. -}
viewOutput : Decode.StepRunDetail -> Html Msg
viewOutput detail =
    div [ A.class "mnemo-step-section" ]
        (case detail.outputText of
            Nothing ->
                [ div [ A.class "mnemo-run-title" ] [ text "Output" ]
                , div [ A.class "muted" ] [ text "This step run recorded no output." ]
                ]

            Just output ->
                [ div [ A.class "mnemo-step-output-head" ]
                    [ span [ A.class "mnemo-run-title" ] [ text "Output" ]
                    , UI.copyButton
                        { value = output
                        , label = "Copy the output"
                        , onPress = CopyDetail output
                        }
                    ]
                , pre
                    [ A.class "mnemo-step-output"
                    , A.tabindex 0
                    , A.attribute "role" "region"
                    , A.attribute "aria-label" "Output of the step run"
                    ]
                    [ text output ]
                ]
        )


{-| The link to the console's step-run page, which shows the model calls of the
trace, opened in a new tab so the Mnemo page stays where it is. Without a
`page` (an older console) the panel says the trace is not available and shows
no link. -}
viewTraceLink : Decode.StepRunDetail -> Html Msg
viewTraceLink detail =
    div [ A.class "mnemo-step-section mnemo-step-trace" ]
        (span [ A.class "mnemo-run-title" ] [ text "Trace" ]
            :: (case detail.page |> Maybe.andThen samePath of
                    Nothing ->
                        [ span [ A.class "muted" ] [ text "Not available: this console does not link the step run's page." ] ]

                    Just page ->
                        [ a
                            [ A.href page
                            , A.target "_blank"
                            , A.rel "noopener noreferrer"
                            , A.class "mnemo-run-pr"
                            , A.attribute "aria-label" "Open the step run's trace in a new tab"
                            ]
                            [ text "Open the trace ↗" ]
                        , span [ A.class "mnemo-run-meta" ] [ text (traceText detail.trace) ]
                        ]
               )
        )


{-| A `page` is used as a link only when it is a path on the console's own
origin: it starts with one `/`. Anything else is shown as not available.
-}
samePath : String -> Maybe String
samePath page =
    if String.startsWith "/" page && not (String.startsWith "//" page) then
        Just page

    else
        Nothing


traceText : Maybe Decode.TraceSummary -> String
traceText maybeTrace =
    case maybeTrace of
        Nothing ->
            "no trace was recorded; the page shows the card and the output"

        Just trace ->
            trace.mode
                ++ " · "
                ++ String.fromInt trace.modelCalls
                ++ (if trace.modelCalls == 1 then
                        " model call"

                    else
                        " model calls"
                   )
                ++ (if trace.content then
                        " · content recorded"

                    else
                        case trace.unavailable of
                            Just why ->
                                " · " ++ why

                            Nothing ->
                                ""
                   )


{-| Rerun step, for the step run open in the panel: absent for a step that never
ran, runs or waits; disabled with the reason for a cancelled or held run or a
missing name. -}
viewStepRerun : Model -> Html Msg
viewStepRerun model =
    case ( model.selectedRun, stepOfOpenStepRun model ) of
        ( Just run, Just step ) ->
            let
                target =
                    RunControl.RerunStep step
            in
            viewRerunControl model
                run
                target
                { label = "Rerun step"
                , inputs = rerunAvailability RunControl.RerunLastFailed model == RunControl.Absent
                , explain = "Reopens " ++ step ++ " and the steps after it, then launches the run."
                , onPress = RerunStep step
                }

        _ ->
            text ""


{-| Put back in queue, in the header of a failed run, with what it does said
next to it. -}
viewRequeue : Model -> Html Msg
viewRequeue model =
    case model.selectedRun of
        Just run ->
            case ( rerunAvailability RunControl.RerunLastFailed model, RunControl.phaseFor run RunControl.RerunLastFailed model.runControl ) of
                ( RunControl.Absent, RunControl.Idle ) ->
                    text ""

                _ ->
                    div [ A.class "mnemo-run-controls" ]
                        [ viewRerunControl model
                            run
                            RunControl.RerunLastFailed
                            { label = "Put back in queue"
                            , inputs = True
                            , explain = RunControl.requeueSemantics
                            , onPress = RequeueRun
                            }
                        ]

        Nothing ->
            text ""


viewRerunControl : Model -> String -> RunControl.Target -> { label : String, inputs : Bool, explain : String, onPress : Msg } -> Html Msg
viewRerunControl model run target config =
    let
        phase =
            RunControl.phaseFor run target model.runControl

        sending =
            RunControl.isSending model.runControl

        availability =
            rerunAvailability target model
    in
    case availability of
        RunControl.Absent ->
            -- The console's answer stays in view after the stored run stopped offering the control.
            case viewRerunPhase phase of
                [] ->
                    text ""

                shown ->
                    div [ A.class "mnemo-rerun" ] shown

        _ ->
            div [ A.class "mnemo-rerun" ]
                (div [ A.class "mnemo-run-meta" ] [ text config.explain ]
                    :: (if config.inputs then
                            [ UI.field "Your name"
                                (UI.textInput
                                    { value = model.proposal.by
                                    , placeholder = "who reruns"
                                    , onInput = SetBy
                                    }
                                )
                            , UI.field "Note (optional)"
                                (UI.textInput
                                    { value = model.runControl.note
                                    , placeholder = "why"
                                    , onInput = SetRerunNote
                                    }
                                )
                            ]

                        else
                            [ div [ A.class "muted" ] [ text "Your name and note are the ones above the graph." ] ]
                       )
                    ++ [ div [ A.class "mnemo-thread-action" ]
                            [ UI.btnPrimary
                                { label =
                                    if phase == RunControl.Sending then
                                        "Sending…"

                                    else
                                        config.label
                                , enabled = availability == RunControl.Offered && not sending
                                , onPress = config.onPress
                                }
                            ]
                       ]
                    ++ (case availability of
                            RunControl.Disabled why ->
                                [ div [ A.class "muted" ] [ text why ] ]

                            _ ->
                                []
                       )
                    ++ viewRerunPhase phase
                )


viewRerunPhase : RunControl.Phase -> List (Html Msg)
viewRerunPhase phase =
    case phase of
        RunControl.Idle ->
            []

        RunControl.Sending ->
            [ div [ A.class "mnemo-notice", A.attribute "role" "status" ] [ text "Sending the rerun to the console…" ] ]

        RunControl.Answered (RunControl.Accepted answer) ->
            [ div [ A.class "mnemo-notice", A.attribute "role" "status" ]
                [ text
                    ("The console reopened the run: it is "
                        ++ Status.label (Status.ofRun answer.run.status answer.run.stoppedBy)
                        ++ (case answer.run.stoppedBy of
                                Just reason ->
                                    " (stopped by " ++ reason ++ ")"

                                Nothing ->
                                    ""
                           )
                        ++ (case answer.launch of
                                Just launch ->
                                    ", launched as pid "
                                        ++ String.fromInt launch.pid
                                        ++ (case launch.log of
                                                Just log ->
                                                    ", log " ++ log ++ "."

                                                Nothing ->
                                                    "."
                                           )

                                Nothing ->
                                    "; no launch was started."
                           )
                    )
                ]
            ]

        RunControl.Answered (RunControl.Refused refusal) ->
            [ noticeText "mnemo-notice-error"
                ("The console refused the rerun (HTTP "
                    ++ String.fromInt refusal.status
                    ++ ")"
                    ++ (if String.isEmpty refusal.message then
                            "."

                        else
                            ": " ++ refusal.message
                       )
                    ++ (if refusal.status == 404 then
                            " " ++ RunControl.writeSpaceHint

                        else
                            ""
                       )
                )
            ]

        RunControl.Failed message ->
            [ noticeText "mnemo-notice-error" message ]
