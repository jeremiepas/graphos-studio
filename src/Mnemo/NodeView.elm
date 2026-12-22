module Mnemo.NodeView exposing (Progress, progress, view)

{-| The node view: what a person sees when they open a node of a run's graph.
It has a head (the step's id, its executor, whether it fans out, and its status
as a text), the list of the step's attempts and items, the sections of the shown
step run (the decision it waits on, Status, Progress, Output and Trace), and the
rail of the actions its state allows.

The module only renders; the state and the messages live in `Mnemo.State`. The
rail's rules live in `Mnemo.NodeActions`, the rerun and control requests in
`Mnemo.RunControl`, and the dependencies a rerun reopens in
`Mnemo.Dependencies`.

-}

import Dict
import Html exposing (Html, a, div, h3, pre, section, span, text)
import Html.Attributes as A
import Html.Events as Ev
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.Decode as Decode
import Mnemo.Dependencies as Dependencies
import Mnemo.Format as Format
import Mnemo.IssueProposalsView as IssueProposalsView
import Mnemo.NodeActions as NodeActions
import Mnemo.Parts exposing (noticeText, statusBadge, viewNotice)
import Mnemo.Proposal as Proposal
import Mnemo.RunControl as RunControl
import Mnemo.State exposing (Model, Msg(..), canWrite, rerunAvailability, shownStepRunKey)
import Mnemo.Status as Status
import Mnemo.Summary as Summary
import Mnemo.Thread as Thread
import Mnemo.TraceLink as TraceLink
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


{-| The node view for the selected node. Escape in it closes it; the key is
handled here and not on the document, so Escape in a text field of a form keeps
its meaning elsewhere.
-}
view : Model -> Html Msg
view model =
    div
        [ A.class "mnemo-inspector panel mnemo-node-view"
        , A.id "mnemo-inspector"
        , A.attribute "role" "region"
        , A.attribute "aria-label" "Node view"
        , Ev.on "keydown" escapeDecoder
        ]
        (viewHeader model
            ++ [ div [ A.class "mnemo-node-layout" ]
                    [ div [ A.class "mnemo-node-main" ]
                        (viewMeta model
                            ++ viewAttempts model
                            ++ viewBody model
                        )
                    , viewRail model
                    , viewWideRetry model
                    ]
               ]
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


viewHeader : Model -> List (Html Msg)
viewHeader model =
    let
        step =
            model.selectedStep
    in
    [ div [ A.class "mnemo-run-head" ]
        [ span [ A.class "mnemo-run-title", A.title (Maybe.withDefault "" step) ]
            [ text (Maybe.withDefault "Step run" step) ]
        , span [ A.class "mnemo-orchestrator-badges" ]
            [ case stepOfModel model of
                Just value ->
                    statusBadge value.status

                Nothing ->
                    text ""
            , UI.iconButton
                { icon = "✕"
                , label = "Close the node view"
                , enabled = True
                , onPress = CloseInspector
                }
            ]
        ]
    ]


{-| What the graph says of the node, and its status as a text so it is never
colour alone.
-}
viewMeta : Model -> List (Html Msg)
viewMeta model =
    case stepOfModel model of
        Nothing ->
            []

        Just step ->
            [ row "status" (Status.label step.status)
            , case nodeOfModel model of
                Just node ->
                    row "executor"
                        (node.executor
                            ++ (if node.foreach then
                                    " · fans out"

                                else
                                    ""
                               )
                        )

                Nothing ->
                    text ""
            ]


{-| The attempts and items of the step, the shown one marked. A step without a
step run says it has not run; the latest attempt is shown by default and any
other can be selected.
-}
viewAttempts : Model -> List (Html Msg)
viewAttempts model =
    case stepOfModel model of
        Nothing ->
            []

        Just step ->
            if List.isEmpty step.stepRuns then
                [ div [ A.class "muted" ] [ text "This step has not run." ] ]

            else
                [ div [ A.class "mnemo-attempts", A.attribute "role" "group", A.attribute "aria-label" "Attempts of the step" ]
                    (List.map (viewAttempt model) step.stepRuns)
                ]


viewAttempt : Model -> Decode.StepRun -> Html Msg
viewAttempt model record =
    let
        shown =
            shownStepRunKey model == Just record.key

        label =
            (case record.item of
                Just item ->
                    "item " ++ String.fromInt item ++ " · "

                Nothing ->
                    ""
            )
                ++ "attempt "
                ++ String.fromInt record.attempt
    in
    div
        [ A.class
            ("mnemo-attempt"
                ++ (if shown then
                        " mnemo-attempt-shown"

                    else
                        ""
                   )
            )
        ]
        [ UI.btn
            { label = label
            , enabled = True
            , onPress = PickStepRun record.key
            }
        , span [ A.class "muted" ] [ text record.status ]
        , if shown then
            span [ A.class "mnemo-attempt-marker" ] [ text "shown" ]

          else
            text ""
        ]


{-| The sections of the shown step run. A read that failed keeps the head, the
attempts and the rail, and shows the notice with its retry.
-}
viewBody : Model -> List (Html Msg)
viewBody model =
    case model.stepRunNotice of
        Just notice ->
            [ viewNotice model notice ]

        Nothing ->
            case stepOfModel model of
                Nothing ->
                    []

                Just step ->
                    if List.isEmpty step.stepRuns then
                        []

                    else
                        case model.stepRun of
                            Nothing ->
                                [ div [ A.class "muted" ] [ text "Loading the step run…" ] ]

                            Just detail ->
                                [ viewDecisionSection model
                                , viewStatus model detail
                                , viewEvidenceChecks detail
                                , viewChanges detail
                                , Html.map IssueMsg (IssueProposalsView.stepRunSection detail.key model.issues)
                                , viewGrants detail
                                , viewProgress model model.selectedStep
                                , viewOutput detail
                                , viewTrace detail
                                ]


{-| The rail of actions on the right of the node view, in the fixed order, each
with a help text. A control already pending disables the actions that post one;
Debug stays reachable.
-}
viewRail : Model -> Html Msg
viewRail model =
    case ( model.runDetail, stepOfModel model ) of
        ( Just detail, Just step ) ->
            let
                actions =
                    NodeActions.actionsFor
                        detail.run
                        step
                        step.stepRuns
                        model.thread.inbox
                        model.decidedSteps
            in
            div
                [ A.class "mnemo-rail"
                , A.attribute "role" "navigation"
                , A.attribute "aria-label" "Actions of the node"
                ]
                (List.map (viewAction model) actions
                    ++ viewRailPanel model detail step
                    ++ (if model.railOpen == Nothing then
                            viewLooseOutcome model detail.run

                        else
                            []
                       )
                )

        _ ->
            text ""


viewAction : Model -> NodeActions.Action -> Html Msg
viewAction model action =
    div [ A.class "mnemo-rail-action" ]
        [ UI.btn
            { label = NodeActions.label action
            , enabled = actionEnabled model action
            , onPress = RailAction action
            }
        , span [ A.class "mnemo-rail-help muted" ] [ text (NodeActions.help action) ]
        ]


{-| Whether an action can be pressed now. A control already sending disables
every action that posts or asks a control, not Debug. Stop, Rerun and Negotiate
open the panel that asks for the name, the reason or the note, so they are
pressed before those are typed: the confirmation inside the panel is what waits
for them. Accept and Answer need the form of the decision to be ready, and are
not offered again once the console answered or refused that write.
-}
actionEnabled : Model -> NodeActions.Action -> Bool
actionEnabled model action =
    let
        sending =
            RunControl.isSending model.runControl

        decision =
            shownStepRunKey model |> Maybe.andThen (\key -> Thread.decisionFor key model.thread.inbox)

        -- A decision already answered is not sent again before a poll brings
        -- the inbox back: one click, one write.
        settled =
            case shownStepRunKey model of
                Just key ->
                    case Thread.writeFor key model.thread of
                        Thread.WriteSending ->
                            True

                        Thread.WriteDone _ ->
                            True

                        Thread.WriteRefused _ ->
                            True

                        _ ->
                            False

                Nothing ->
                    False

        offered target =
            rerunAvailability target model /= RunControl.Absent

        rerunTarget =
            RunControl.RerunStep (Maybe.withDefault "" model.selectedStep)
    in
    case action of
        NodeActions.Debug ->
            True

        NodeActions.Stop ->
            not sending && offered RunControl.CancelRun

        NodeActions.Run ->
            not sending

        NodeActions.Rerun ->
            not sending && offered rerunTarget

        NodeActions.Negotiate ->
            not sending && offered rerunTarget

        NodeActions.Retry ->
            not sending && offered (RunControl.RetryStep (Maybe.withDefault "" model.selectedStep))

        NodeActions.Accept ->
            not sending
                && not settled
                && (case decision of
                        Just item ->
                            item.kind == Decode.Approval && not (String.isEmpty (String.trim model.proposal.by))

                        Nothing ->
                            False
                   )

        NodeActions.Answer ->
            not sending
                && not settled
                && (case decision of
                        Just item ->
                            item.kind
                                == Decode.Question
                                && canWrite model (Thread.answerFields item) (Thread.draftFor item.stepRun model.thread)

                        Nothing ->
                            False
                   )


{-| The answer to a control whose panel is closed: a refusal or a failure
stays in view beside the rail so the person can read the console's reason.
-}
viewLooseOutcome : Model -> Decode.Run -> List (Html Msg)
viewLooseOutcome model run =
    case model.runControl.target of
        Just target ->
            case RunControl.phaseFor run.key target model.runControl of
                RunControl.Answered (RunControl.Refused _) ->
                    viewPhase model run target

                RunControl.Failed _ ->
                    viewPhase model run target

                _ ->
                    []

        Nothing ->
            []


viewRailPanel : Model -> Decode.RunDetail -> Decode.Step -> List (Html Msg)
viewRailPanel model detail step =
    case model.railOpen of
        Just NodeActions.Stop ->
            viewStopPanel model detail

        Just NodeActions.Rerun ->
            viewSendBackPanel model detail step False

        Just NodeActions.Negotiate ->
            viewSendBackPanel model detail step True

        _ ->
            []


{-| The retry panel spans the node view under the content and the rail: its
failure reason and log tail are long, and the narrow rail column wrapped them
into a tall strip.
-}
viewWideRetry : Model -> Html Msg
viewWideRetry model =
    case ( model.railOpen, model.runDetail, stepOfModel model ) of
        ( Just NodeActions.Retry, Just detail, Just step ) ->
            div [ A.class "mnemo-node-wide" ] (viewRetryPanel model detail step)

        _ ->
            text ""


viewStopPanel : Model -> Decode.RunDetail -> List (Html Msg)
viewStopPanel model detail =
    [ div [ A.class "mnemo-rail-panel", A.attribute "role" "group", A.attribute "aria-label" "Cancel the run" ]
        (div [ A.class "mnemo-rail-panel-title" ] [ text "Cancel the whole run" ]
            :: div [ A.class "mnemo-run-meta" ]
                [ text
                    ("This cancels "
                        ++ detail.run.key
                        ++ ", not the step alone. A cancelled run cannot be resumed."
                    )
                ]
            :: UI.field "Your name"
                (UI.textInput
                    { value = model.proposal.by
                    , placeholder = "who cancels"
                    , onInput = SetBy
                    }
                )
            :: [ UI.field "Reason *"
                    (UI.textInput
                        { value = model.stopReason
                        , placeholder = "why the run is cancelled"
                        , onInput = SetStopReason
                        }
                    )
               , div [ A.class "mnemo-rail-actions" ]
                    [ UI.btnPrimary
                        { label = "Cancel the run"
                        , enabled =
                            not (RunControl.isSending model.runControl)
                                && not (String.isEmpty (String.trim model.proposal.by))
                                && not (String.isEmpty (String.trim model.stopReason))
                        , onPress = ConfirmStop
                        }
                    , UI.btn { label = "Keep the run", enabled = True, onPress = DismissRail }
                    ]
               ]
            ++ viewPhase model detail.run RunControl.CancelRun
        )
    ]


{-| Rerun, or Negotiate when `withNote`, on the step of the node: the steps the
rerun reopens are listed before the confirmation, and Negotiate requires the
note that says what to do differently.
-}
viewSendBackPanel : Model -> Decode.RunDetail -> Decode.Step -> Bool -> List (Html Msg)
viewSendBackPanel model detail step withNote =
    let
        target =
            if withNote then
                RunControl.NegotiateStep step.id

            else
                RunControl.RerunStep step.id

        availability =
            rerunAvailability target model

        noteReady =
            not withNote || not (String.isEmpty (String.trim model.runControl.note))

        reopened =
            case model.graph of
                Just graph ->
                    Dependencies.reopened graph step.id

                Nothing ->
                    [ step.id ]

        title =
            if withNote then
                "Send the step back with a note"

            else
                "Rerun the step"
    in
    [ div [ A.class "mnemo-rail-panel", A.attribute "role" "group", A.attribute "aria-label" title ]
        (List.concat
            [ [ div [ A.class "mnemo-rail-panel-title" ] [ text title ]
              , div [ A.class "mnemo-run-meta" ]
                    [ text ("Reopens: " ++ String.join ", " reopened ++ ".") ]
              , UI.field "Your name"
                    (UI.textInput
                        { value = model.proposal.by
                        , placeholder = "who reruns"
                        , onInput = SetBy
                        }
                    )
              , UI.field
                    (if withNote then
                        "Note *"

                     else
                        "Note (optional)"
                    )
                    (UI.textInput
                        { value = model.runControl.note
                        , placeholder =
                            if withNote then
                                "what to do differently"

                            else
                                "why"
                        , onInput = SetRerunNote
                        }
                    )
              , div [ A.class "mnemo-rail-actions" ]
                    [ UI.btnPrimary
                        { label =
                            if withNote then
                                "Send the step back"

                            else
                                "Rerun the step"
                        , enabled =
                            availability
                                == RunControl.Offered
                                && not (RunControl.isSending model.runControl)
                                && noteReady
                        , onPress =
                            if withNote then
                                NegotiateStep step.id

                            else
                                RerunStep step.id
                        }
                    , UI.btn { label = "Dismiss", enabled = True, onPress = DismissRail }
                    ]
              ]
            , case availability of
                RunControl.Absent ->
                    [ div [ A.class "muted" ]
                        [ text
                            "The console no longer offers this rerun: the step or the run changed. Dismiss and reopen the node."
                        ]
                    ]

                RunControl.Disabled why ->
                    [ div [ A.class "muted" ] [ text why ] ]

                RunControl.Offered ->
                    []
            , viewPhase model detail.run target
            ]
        )
    ]


{-| Retry with a note on the failed step of the node: the reason and the last
lines of the failed attempt's log are shown above the note, so the person can
say what went wrong or what to try instead. The note reaches `llm` steps as the
previous note, to command steps as `MNEMO_PREVIOUS_NOTE` and to delegate steps in the prompt.
-}
viewRetryPanel : Model -> Decode.RunDetail -> Decode.Step -> List (Html Msg)
viewRetryPanel model detail step =
    let
        target =
            RunControl.RetryStep step.id

        availability =
            rerunAvailability target model

        shown =
            model.stepRun

        reason =
            case Maybe.andThen .reason shown of
                Just text_ ->
                    Just text_

                Nothing ->
                    step.reason

        tail =
            shown |> Maybe.andThen .log |> Maybe.map logTail |> Maybe.withDefault ""
    in
    [ div [ A.class "mnemo-rail-panel", A.attribute "role" "group", A.attribute "aria-label" "Retry with a note" ]
        (List.concat
            [ [ div [ A.class "mnemo-rail-panel-title" ] [ text "Retry the failed step with a note" ]
              , div [ A.class "mnemo-run-meta" ]
                    [ text ("Gives " ++ step.id ++ " one more attempt that is told your note, then resumes the run from this step. Passed steps are not run again. The note reaches llm, command (MNEMO_PREVIOUS_NOTE) and delegate steps.") ]
              ]
            , case reason of
                Just why ->
                    [ div [ A.class "mnemo-run-meta" ] [ text ("Failure reason: " ++ why) ] ]

                Nothing ->
                    []
            , if String.isEmpty tail then
                []

              else
                [ div [ A.class "mnemo-run-meta" ] [ text "Last lines of the failed attempt's log:" ]
                , pre [ A.class "mnemo-step-output" ] [ text tail ]
                ]
            , [ UI.field "Your name"
                    (UI.textInput
                        { value = model.proposal.by
                        , placeholder = "who retries"
                        , onInput = SetBy
                        }
                    )
              , UI.field "Note for the agent (optional)"
                    (UI.textArea
                        { value = model.runControl.note
                        , placeholder = "what went wrong, what to try instead"
                        , rows = 4
                        , onInput = SetRerunNote
                        }
                    )
              , div [ A.class "mnemo-rail-actions" ]
                    [ UI.btnPrimary
                        { label =
                            if RunControl.phaseFor detail.run.key target model.runControl == RunControl.Sending then
                                "Sending…"

                            else
                                "Retry and resume"
                        , enabled = availability == RunControl.Offered && not (RunControl.isSending model.runControl)
                        , onPress = RetryStep step.id
                        }
                    , UI.btn { label = "Dismiss", enabled = True, onPress = DismissRail }
                    ]
              ]
            , case availability of
                RunControl.Absent ->
                    [ div [ A.class "muted" ]
                        [ text "The console no longer offers this retry: the step or the run changed. Dismiss and reopen the node." ]
                    ]

                RunControl.Disabled why ->
                    [ div [ A.class "muted" ] [ text why ] ]

                RunControl.Offered ->
                    []
            , viewPhase model detail.run target
            ]
        )
    ]


{-| The last lines of a step run's log: standard error when it has any, else
standard output.
-}
logTail : Decode.StepRunLog -> String
logTail log =
    let
        source =
            if String.isEmpty (String.trim log.stderr) then
                log.stdout

            else
                log.stderr
    in
    source
        |> String.trim
        |> String.lines
        |> List.reverse
        |> List.take 12
        |> List.reverse
        |> String.join "\n"


{-| What the console answered to the control of this panel, in words.
-}
viewPhase : Model -> Decode.Run -> RunControl.Target -> List (Html Msg)
viewPhase model run target =
    case RunControl.phaseFor run.key target model.runControl of
        RunControl.Idle ->
            []

        RunControl.Sending ->
            [ div [ A.class "mnemo-notice", A.attribute "role" "status" ] [ text "Sending the control to the console…" ] ]

        RunControl.Answered (RunControl.Accepted answer) ->
            [ div [ A.class "mnemo-notice", A.attribute "role" "status" ]
                [ text
                    ("The console recorded the control: the run is "
                        ++ Status.label (Status.ofRun answer.run.status answer.run.stoppedBy)
                        ++ "."
                    )
                ]
            ]

        RunControl.Answered (RunControl.Refused refusal) ->
            [ noticeText "mnemo-notice-error"
                ("The console refused the "
                    ++ (if isRetryTarget target then
                            "retry"

                        else if isRerunTarget target then
                            "rerun"

                        else
                            "control"
                       )
                    ++ " (HTTP "
                    ++ String.fromInt refusal.status
                    ++ ")"
                    ++ (if String.isEmpty refusal.message then
                            "."

                        else
                            ": " ++ refusal.message
                       )
                )
            ]

        RunControl.Failed message ->
            [ noticeText "mnemo-notice-error" message ]


isRetryTarget : RunControl.Target -> Bool
isRetryTarget target =
    case target of
        RunControl.RetryStep _ ->
            True

        _ ->
            False


isRerunTarget : RunControl.Target -> Bool
isRerunTarget target =
    case target of
        RunControl.RerunStep _ ->
            True

        RunControl.NegotiateStep _ ->
            True

        RunControl.RerunLastFailed ->
            True

        _ ->
            False


stepOfModel : Model -> Maybe Decode.Step
stepOfModel model =
    case ( model.runDetail, model.selectedStep ) of
        ( Just detail, Just id ) ->
            detail.steps
                |> List.filter (\step -> step.id == id)
                |> List.head

        _ ->
            Nothing


nodeOfModel : Model -> Maybe Decode.GraphNode
nodeOfModel model =
    case ( model.graph, model.selectedStep ) of
        ( Just graph, Just id ) ->
            graph.nodes
                |> List.filter (\node -> node.id == id)
                |> List.head

        _ ->
            Nothing


{-| The Decision section: shown only when the shown step run has a pending
decision in the run's inbox. An approval shows what is approved, then the name
field and Approve; a question shows the form of its answer schema, then the name
field and the answer control. The rail's Accept and Answer press the same
write.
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


{-| The grants the step run lists: who asked for it, when, and the note. A
step run with no grant says nothing.
-}
viewGrants : Decode.StepRunDetail -> Html Msg
viewGrants detail =
    case detail.grants of
        [] ->
            text ""

        grants ->
            sectionOf "Grants"
                (List.map
                    (\grant ->
                        row "asked by"
                            (grant.by
                                ++ " at "
                                ++ grant.at
                                ++ (case grant.note of
                                        Just note ->
                                            " · " ++ note

                                        Nothing ->
                                            ""
                                   )
                            )
                    )
                    grants
                )


{-| The checks an evidence failure names (`evidence_checks`, console API v3): each
check, whether a failure of it is transient or permanent, and the console's one
hint for it. A step run that failed no check says nothing.
-}
viewEvidenceChecks : Decode.StepRunDetail -> Html Msg
viewEvidenceChecks detail =
    case detail.evidenceChecks of
        [] ->
            text ""

        checks ->
            sectionOf "Failed checks"
                (List.map
                    (\check ->
                        div [ A.class "mnemo-inspector-row mnemo-failed-check" ]
                            [ span [ A.class "muted" ]
                                [ text (check.check ++ Maybe.withDefault "" (Maybe.map (\c -> " (" ++ c ++ ")") check.class)) ]
                            , span [] [ text (Maybe.withDefault "" check.hint) ]
                            ]
                    )
                    checks
                )


{-| What an interrupted attempt changed (`changes`, console API v3): the paths
and their total, or "unknown" with the reason. A step run that was not
interrupted says nothing.
-}
viewChanges : Decode.StepRunDetail -> Html Msg
viewChanges detail =
    case detail.changes of
        Nothing ->
            text ""

        Just (Decode.ChangesUnknown why) ->
            sectionOf "Interrupted attempt" [ row "changes" ("unknown: " ++ why) ]

        Just (Decode.ChangesKnown known) ->
            sectionOf "Interrupted attempt"
                (row "changes" (plural known.total "changed path")
                    :: List.map (\path -> div [ A.class "mnemo-inspector-row mnemo-changed-path" ] [ span [] [ text path ] ]) known.paths
                    ++ (if known.total > List.length known.paths then
                            [ row "not listed" (String.fromInt (known.total - List.length known.paths)) ]

                        else
                            []
                       )
                )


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


{-| The Trace section (`mnemo-trace-links`). It shows the trace id, copyable,
and, when the console answered a `grafana_url` that is an absolute http(s) URL,
"Open in Grafana" in a new tab; a malformed or relative address is refused with
its reason. The console's step-run page, which shows the recorded transcript,
stays as "Open the transcript". A console older than `console-trace-links`
sends no id: the section then looks as it did before, with the transcript link.
-}
viewTrace : Decode.StepRunDetail -> Html Msg
viewTrace detail =
    div [ A.class "mnemo-step-section mnemo-step-trace" ]
        (span [ A.class "mnemo-run-title" ] [ text "Trace" ]
            :: viewTraceId detail
            ++ viewGrafana detail
            ++ (case detail.page |> Maybe.andThen samePath of
                    Nothing ->
                        [ span [ A.class "muted" ] [ text "Not available: this console does not link the step run's page." ] ]

                    Just page ->
                        [ a
                            [ A.href page
                            , A.target "_blank"
                            , A.rel "noopener noreferrer"
                            , A.class "mnemo-run-pr"
                            , A.attribute "aria-label" "Open the step run's transcript in a new tab"
                            ]
                            [ text "Open the transcript ↗" ]
                        , span [ A.class "mnemo-run-meta" ] [ text (traceText detail.trace) ]
                        ]
               )
        )


viewTraceId : Decode.StepRunDetail -> List (Html Msg)
viewTraceId detail =
    case detail.traceId of
        Nothing ->
            []

        Just traceId ->
            [ div [ A.class "mnemo-step-output-head", A.id "trace-id" ]
                [ span [ A.class "mnemo-run-meta" ] [ text "Trace id " ]
                , span [ A.class "mnemo-config-value" ] [ text traceId ]
                , UI.copyButton
                    { value = traceId
                    , label = "Copy the trace id"
                    , onPress = CopyDetail traceId
                    }
                ]
            ]


viewGrafana : Decode.StepRunDetail -> List (Html Msg)
viewGrafana detail =
    case ( detail.grafanaUrl, detail.traceId ) of
        ( Just url, _ ) ->
            case TraceLink.grafanaLink url of
                Ok link ->
                    [ a
                        [ A.href link
                        , A.target "_blank"
                        , A.rel "noopener noreferrer"
                        , A.class "mnemo-run-pr"
                        , A.id "trace-grafana"
                        , A.attribute "aria-label" "Open the step run's trace in Grafana in a new tab"
                        ]
                        [ text "Open in Grafana ↗" ]
                    ]

                Err why ->
                    [ noticeText "mnemo-notice mnemo-notice-error" ("No Grafana link: " ++ why ++ ".") ]

        ( Nothing, Just _ ) ->
            [ span [ A.class "muted", A.id "trace-grafana-none" ]
                [ text "No Grafana link: this console has no trace.grafana.url_template, or no Lens tracing configured." ]
            ]

        ( Nothing, Nothing ) ->
            []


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
