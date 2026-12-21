module Mnemo.Inspector exposing (Progress, progress, view)

{-| The node inspector: what a person sees when they open a node of a run's
graph. It has a header (step, status badge, close control) and sections:
Status, Progress, the step run's actions and output, and Trace. The module only
renders; the state and the messages live in `Mnemo.State`.

The rerun control is passed in by the caller, because it shares its form with
the "Put back in queue" control of the graph header, which lives in
`Mnemo.GraphView`.

-}

import Dict
import Html exposing (Html, a, div, h3, pre, section, span, text)
import Html.Attributes as A
import Html.Events as Ev
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.Decode as Decode
import Mnemo.Format as Format
import Mnemo.Parts exposing (noticeText, statusBadge, viewNotice)
import Mnemo.Proposal as Proposal
import Mnemo.State exposing (Model, Msg(..), canWrite, shownStepRunKey)
import Mnemo.Status as Status
import Mnemo.Summary as Summary
import Mnemo.Thread as Thread
import Studio.DesignSystem.Components as UI


{-| The run's board counted by status bucket, with the position of one step in
the workflow order. The buckets follow `Mnemo.Status.tone`: a success is
passed, a danger failed, an accent running, a warning (waiting, queued) waiting,
and every other status not started.
-}
type alias Progress =
    { passed : Int
    , failed : Int
    , running : Int
    , waiting : Int
    , notStarted : Int
    , total : Int
    , position : Maybe Int
    }


progress : List Decode.Step -> Maybe String -> Progress
progress steps maybeStep =
    let
        count tone =
            List.length (List.filter (\step -> Status.tone step.status == tone) steps)

        position =
            maybeStep
                |> Maybe.andThen
                    (\id ->
                        steps
                            |> List.indexedMap Tuple.pair
                            |> List.filter (\( _, step ) -> step.id == id)
                            |> List.head
                            |> Maybe.map (\( index, _ ) -> index + 1)
                    )
    in
    { passed = count Status.Success
    , failed = count Status.Danger
    , running = count Status.Accent
    , waiting = count Status.Warning
    , notStarted = count Status.Muted
    , total = List.length steps
    , position = position
    }


{-| The inspector for the open step run. `rerun` is the rerun control of the
step. Escape in the inspector closes it; the key is handled here and not on the
document, so Escape in a text field of a form keeps its meaning elsewhere.
-}
view : Model -> Html Msg -> Html Msg
view model rerun =
    let
        step =
            model.selectedStep
    in
    div
        [ A.class "mnemo-inspector panel"
        , A.id "mnemo-inspector"
        , A.attribute "role" "region"
        , A.attribute "aria-label" "Node inspector"
        , Ev.on "keydown" escapeDecoder
        ]
        (viewHeader model step
            :: (case model.stepRunNotice of
                    Just notice ->
                        [ viewNotice model notice ]

                    Nothing ->
                        case model.stepRun of
                            Nothing ->
                                [ div [ A.class "muted" ] [ text "Loading the step run…" ] ]

                            Just detail ->
                                [ viewDecisionSection model
                                , viewStatus model detail
                                , viewProgress model step
                                , rerun
                                , viewOutput detail
                                , viewTrace detail
                                ]
               )
        )


escapeDecoder : D.Decoder Msg
escapeDecoder =
    D.field "key" D.string
        |> D.andThen
            (\key ->
                if key == "Escape" then
                    D.succeed CloseInspector

                else
                    D.fail "ignored key"
            )


viewHeader : Model -> Maybe String -> Html Msg
viewHeader model step =
    div [ A.class "mnemo-run-head" ]
        [ span [ A.class "mnemo-run-title", A.title (Maybe.withDefault "" (shownStepRunKey model)) ]
            [ text (Maybe.withDefault (Maybe.withDefault "Step run" (shownStepRunKey model)) step) ]
        , span [ A.class "mnemo-orchestrator-badges" ]
            [ case model.stepRun of
                Just detail ->
                    statusBadge detail.status

                Nothing ->
                    text ""
            , UI.iconButton
                { icon = "✕"
                , label = "Close the node inspector"
                , enabled = True
                , onPress = CloseInspector
                }
            ]
        ]


{-| The Decision section: shown only when the open step run has a pending
decision in the run's inbox (`mnemo-inspector-decisions`). An approval shows what
is approved, then the name field and Approve; a question shows the form of its
answer schema, then the name field and the answer control.
-}
viewDecisionSection : Model -> Html Msg
viewDecisionSection model =
    case shownStepRunKey model |> Maybe.andThen (\key -> Thread.decisionFor key model.thread.inbox) of
        Nothing ->
            text ""

        Just decision ->
            sectionOf "Decision"
                [ div [ A.class "mnemo-thread-ask" ]
                    [ div [ A.class "mnemo-run-meta" ] [ text (Thread.decisionKindText decision.kind) ]
                    , div [ A.class "mnemo-thread-ask-text" ] [ text decision.prompt ]
                    ]
                , viewDecision model decision
                ]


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

        ready =
            canWrite model fields draft && state /= Thread.WriteSending

        nameField =
            UI.field "Your name"
                (UI.textInput
                    { value = model.proposal.by
                    , placeholder = "who decides"
                    , onInput = SetBy
                    }
                )
    in
    case decision.kind of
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
                ++ [ nameField
                   , div [ A.class "mnemo-thread-action" ]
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
            , nameField
            , div [ A.class "mnemo-thread-action" ]
                [ UI.btnPrimary
                    { label = "Approve"
                    , enabled = ready
                    , onPress = Approve decision.stepRun
                    }
                ]
            ]


sectionOf : String -> List (Html Msg) -> Html Msg
sectionOf title body =
    section [ A.class "mnemo-step-section mnemo-inspector-section", A.attribute "aria-label" title ]
        (h3 [ A.class "mnemo-inspector-title" ] [ text title ] :: body)


row : String -> String -> Html Msg
row name value =
    div [ A.class "mnemo-inspector-row" ]
        [ span [ A.class "muted" ] [ text name ]
        , span [] [ text value ]
        ]


viewStatus : Model -> Decode.StepRunDetail -> Html Msg
viewStatus model detail =
    sectionOf "Status"
        (row "status" detail.status
            :: (case detail.reason of
                    Just reason ->
                        [ row "reason" reason ]

                    Nothing ->
                        []
               )
            ++ [ row "attempt" (String.fromInt detail.attempt) ]
            ++ (case detail.started of
                    Just started ->
                        [ row "started" started
                        , case detail.ended of
                            Just ended ->
                                row "ended" ended

                            Nothing ->
                                text ""
                        , case detail.ended of
                            Just _ ->
                                row "duration" (Format.duration model.now started detail.ended)

                            Nothing ->
                                row (openLabel detail.status) (Format.duration model.now started Nothing)
                        ]

                    Nothing ->
                        []
               )
            ++ [ div [ A.class "mnemo-run-tokens" ]
                    [ span [ A.title (String.fromInt detail.cardTokens ++ " card tokens") ]
                        [ text ("card " ++ Format.formatTokens (Just detail.cardTokens)) ]
                    , span [ A.title (String.fromInt detail.promptTokens ++ " prompt tokens") ]
                        [ text ("prompt " ++ Format.formatTokens (Just detail.promptTokens)) ]
                    ]
               , row "calls" (callsText detail.trace)
               ]
        )


{-| What the time since `started` is called when the step run has no end: a step
waiting on a person or a slot is waiting, not running.
-}
openLabel : String -> String
openLabel status =
    if status == "waiting" || status == "queued" then
        "waiting for"

    else
        "running for"


callsText : Maybe Decode.TraceSummary -> String
callsText maybeTrace =
    case maybeTrace of
        Nothing ->
            "no trace recorded"

        Just trace ->
            plural trace.modelCalls "model call" ++ " · " ++ plural trace.toolCalls "tool call"


plural : Int -> String -> String
plural count noun =
    String.fromInt count
        ++ " "
        ++ noun
        ++ (if count == 1 then
                ""

            else
                "s"
           )


viewProgress : Model -> Maybe String -> Html Msg
viewProgress model step =
    case model.runDetail of
        Nothing ->
            text ""

        Just detail ->
            let
                p =
                    progress detail.steps step

                segments =
                    [ ( "passed", "passed", p.passed )
                    , ( "failed", "failed", p.failed )
                    , ( "running", "running", p.running )
                    , ( "waiting", "waiting", p.waiting )
                    , ( "not-started", "not started", p.notStarted )
                    ]

                summary =
                    String.join ", "
                        (List.map (\( _, name, n ) -> String.fromInt n ++ " " ++ name) segments)
                        ++ " of "
                        ++ String.fromInt p.total
            in
            sectionOf "Progress"
                [ div
                    [ A.class "mnemo-progress-bar"
                    , A.attribute "role" "img"
                    , A.attribute "aria-label" summary
                    ]
                    (List.filterMap
                        (\( cls, name, n ) ->
                            if n == 0 then
                                Nothing

                            else
                                Just
                                    (span
                                        [ A.class ("mnemo-progress-seg mnemo-progress-" ++ cls)
                                        , A.style "flex-grow" (String.fromInt n)
                                        , A.title (String.fromInt n ++ " " ++ name)
                                        ]
                                        [ text (String.fromInt n) ]
                                    )
                        )
                        segments
                    )
                , div [ A.class "mnemo-run-meta" ] [ text summary ]
                , case p.position of
                    Just position ->
                        div [ A.class "mnemo-run-meta" ]
                            [ text ("step " ++ String.fromInt position ++ " of " ++ String.fromInt p.total) ]

                    Nothing ->
                        text ""
                ]


{-| The step run's output, read-only: a string as its text, any other value
pretty-printed, in a block that scrolls instead of growing the page, with a
copy action. A step run with no output says so.
-}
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


{-| The Trace section. Until the trace route is read here (`mnemo-node-inspector`
part 2), it keeps the link to the console's step-run page, which shows the model
calls, opened in a new tab so the Mnemo page stays where it is. Without a `page`
(an older console) it says the trace is not available and shows no link.
-}
viewTrace : Decode.StepRunDetail -> Html Msg
viewTrace detail =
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
                ++ plural trace.modelCalls "model call"
                ++ (if trace.content then
                        " · content recorded"

                    else
                        case trace.unavailable of
                            Just why ->
                                " · " ++ why

                            Nothing ->
                                ""
                   )
