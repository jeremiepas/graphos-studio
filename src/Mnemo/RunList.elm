module Mnemo.RunList exposing (countStatus, filterRuns, viewDeliveryDetail, viewRuns)

{-| The run list: the space's note, the orchestrator view, and the workflows
with their runs. The graph view is its own module (`Mnemo.GraphView`); these
functions only render, the state and messages live in `Mnemo.State`.
-}

import Dict
import Html exposing (Html, button, code, div, span, table, tbody, td, text, th, thead, tr)
import Html.Attributes as A
import Html.Events as Ev
import Json.Decode as D
import Mnemo.ApprovalsView as ApprovalsView
import Mnemo.BacklogView as BacklogView
import Mnemo.Decode as Decode exposing (Orchestrator, Run)
import Mnemo.Deliveries as Deliveries
import Mnemo.Format as Format
import Mnemo.Grouping as Grouping
import Mnemo.Heartbeats as Heartbeats
import Mnemo.NewProposal as NewProposal
import Mnemo.Orchestrator as Orchestrator
import Mnemo.Parts exposing (inlineNotice, noticeText, statusBadge, viewNotice)
import Mnemo.State exposing (Model, Msg(..), runRowId)
import Mnemo.Status as Status
import Mnemo.Summary as Summary
import Studio.DesignSystem.Components as UI
import Time


viewNote : Model -> Html Msg
viewNote model =
    UI.panel "Note" (viewNoteBody model)


viewNoteBody : Model -> List (Html Msg)
viewNoteBody model =
    case model.session of
        Nothing ->
            [ text "" ]

        Just session ->
            let
                noteValue =
                    Maybe.withDefault "" model.note

                noteOnInput value =
                    SelectNote value model.tags

                tagValue =
                    String.join ", " model.tags

                tagOnInput value =
                    SelectNote (Maybe.withDefault "" model.note) (String.split ", " value)

                saveOnPress =
                    SelectNote (Maybe.withDefault "" model.note) (String.split ", " (String.join ", " model.tags))
            in
            [ div [ A.class "mnemo-note" ]
                [ UI.field "A note for this space."
                    (UI.textInput
                        { value = noteValue
                        , placeholder = "A note for the space."
                        , onInput = noteOnInput
                        }
                    )
                , UI.field "Tags"
                    (UI.textInput
                        { value = tagValue
                        , placeholder = "review, draft"
                        , onInput = tagOnInput
                        }
                    )
                , div [ A.class "mnemo-note-actions" ]
                    [ UI.btn
                        { label = "Save the note"
                        , enabled = True
                        , onPress = saveOnPress
                        }
                    ]
                ]
            , Maybe.map (inlineNotice "mnemo-notice") model.noteNotice
                |> Maybe.withDefault (text "")
            ]


viewNewProposal : Model -> Html Msg
viewNewProposal model =
    div [ A.class "mnemo-new-proposal" ]
        [ UI.panel "New proposal" (viewNewProposalBody model) ]


viewNewProposalBody : Model -> List (Html Msg)
viewNewProposalBody model =
    case model.session of
        Nothing ->
            [ text "" ]

        Just _ ->
            if model.sessionExpired then
                [ text "" ]

            else
                viewNameField model.proposal
                    :: (if model.proposal.notServed then
                            [ div [ A.class "muted" ]
                                [ text "This console does not list startable workflows (GET /api/workflows)." ]
                            ]

                        else
                            let
                                proposal =
                                    model.proposal
                            in
                            (case proposal.notice of
                                Nothing ->
                                    []

                                Just message ->
                                    [ noticeText "mnemo-notice" message ]
                            )
                                ++ (if not proposal.loaded then
                                        [ UI.emptyState "Loading the startable workflows…" ]

                                    else if List.isEmpty proposal.workflows then
                                        [ UI.emptyState "No workflow can be started from here." ]

                                    else
                                        viewProposalForm proposal
                                   )
                       )


{-| The person's name is typed once, in the panel, for every start, answer and
approval (design decision 9). It stays visible when the console does not list
startable workflows, so a gate of a run can still be answered from the thread.
-}
viewNameField : NewProposal.State -> Html Msg
viewNameField proposal =
    UI.field "Your name"
        (UI.textInput
            { value = proposal.by
            , placeholder = "ana"
            , onInput = SetBy
            }
        )


viewProposalForm : NewProposal.State -> List (Html Msg)
viewProposalForm proposal =
    [ UI.field "The prompt"
        (UI.textInput
            { value = proposal.prompt
            , placeholder = "What should the run do?"
            , onInput = SetPrompt
            }
        )
    , div [ A.class "mnemo-workflow-list" ]
        (List.map viewWorkflowChoice (NewProposal.orderedWorkflows proposal.workflows))
    ]
        ++ (case NewProposal.chosenEntry proposal of
                Nothing ->
                    []

                Just entry ->
                    List.map (viewParamField proposal) entry.params
                        ++ [ div [ A.class "mnemo-proposal-actions" ]
                                [ UI.btnPrimary
                                    { label = "Start the run"
                                    , enabled = NewProposal.startReady proposal
                                    , onPress = StartRun
                                    }
                                ]
                           ]
                        ++ viewStartAnswer proposal.start
           )


viewWorkflowChoice : Decode.WorkflowEntry -> Html Msg
viewWorkflowChoice entry =
    if entry.available then
        div [ A.class "mnemo-workflow-choice" ]
            (UI.navItem
                { label = entry.workflow
                , selected = False
                , onPress = PickWorkflow entry.workflow
                }
                :: (case entry.description of
                        Nothing ->
                            []

                        Just description ->
                            [ div [ A.class "mnemo-run-meta" ] [ text description ] ]
                   )
            )

    else
        div [ A.class "mnemo-workflow-choice mnemo-workflow-unavailable" ]
            [ span [ A.class "mnemo-run-title" ] [ text entry.workflow ]
            , UI.badge "muted" "not available"
            , div [ A.class "mnemo-run-meta" ]
                [ text (Maybe.withDefault "The console does not say why." entry.reason) ]
            ]


viewParamField : NewProposal.State -> String -> Html Msg
viewParamField proposal name =
    UI.field (name ++ " *")
        (UI.textInput
            { value = Maybe.withDefault "" (Dict.get name proposal.params)
            , placeholder = name
            , onInput = SetParam name
            }
        )


viewStartAnswer : NewProposal.StartState -> List (Html Msg)
viewStartAnswer start =
    case start of
        NewProposal.Idle ->
            []

        NewProposal.Sending ->
            [ div [ A.class "mnemo-notice" ] [ text "Starting the run…" ] ]

        NewProposal.Accepted answer ->
            [ div [ A.class "mnemo-notice" ]
                [ text
                    ("The console accepted the run "
                        ++ answer.run.key
                        ++ " ("
                        ++ answer.run.status
                        ++ ")."
                    )
                , text
                    (" Launched by process "
                        ++ String.fromInt answer.launch.pid
                        ++ (case answer.launch.log of
                                Nothing ->
                                    "."

                                Just log ->
                                    ", writing " ++ log ++ "."
                           )
                    )
                , text " The thread opens on it."
                ]
            ]

        NewProposal.Refused refusal ->
            noticeText "mnemo-notice-error"
                ("The console refused the start (HTTP "
                    ++ String.fromInt refusal.status
                    ++ "): "
                    ++ (if String.isEmpty refusal.message then
                            "it gave no message."

                        else
                            refusal.message
                       )
                )
                :: (case refusal.run of
                        Nothing ->
                            []

                        Just stored ->
                            [ div [ A.class "mnemo-notice" ]
                                [ text
                                    ("The run "
                                        ++ stored.key
                                        ++ " is stored and still queued; the console could not launch it."
                                    )
                                ]
                            ]
                   )

        NewProposal.Failed message ->
            [ noticeText "mnemo-notice-error" ("The start did not reach the console: " ++ message) ]


viewRuns : Model -> Html Msg
viewRuns model =
    div [ A.class "mnemo-runs" ] <|
        viewListViewSwitch model
            :: (if model.listView == "deliveries" then
                    [ viewDeliveries model ]

                else if model.listView == "config" then
                    [ UI.emptyState "The configuration is open on the right." ]

                else if model.listView == "backlog" then
                    [ UI.emptyState "The backlog is open on the right." ]

                else if model.listView == "approvals" then
                    [ UI.emptyState "The approvals are open on the right." ]

                else
                    viewRunsContent model
               )


{-| The one control above the list column: the runs and the deliveries of the
selected space. The choice stays in the page while it is open and is kept when
the space changes; it is never stored elsewhere.
-}
viewListViewSwitch : Model -> Html Msg
viewListViewSwitch model =
    div [ A.class "mnemo-list-switch" ]
        [ UI.segmented
            { value = model.listView
            , options = [ ( "runs", "Runs" ), ( "deliveries", "Deliveries" ), ( "approvals", ApprovalsView.navLabel model ), ( "backlog", BacklogView.navLabel model ), ( "config", "Configuration" ) ]
            , onSelect = SelectListView
            }
        ]


viewRunsContent : Model -> List (Html Msg)
viewRunsContent model =
    viewNote model
        :: viewOrchestrator model
        :: viewHeartbeats model
        :: viewNewProposal model
        :: (Maybe.map (viewNotice model) model.runsNotice
                |> Maybe.withDefault (text "")
           )
        :: viewFilter model
        :: (if List.isEmpty model.runs then
                [ if model.session == Nothing then
                    UI.emptyState "No session."

                  else if model.sessionExpired then
                    text ""

                  else if model.runsLoading then
                    UI.emptyState "Loading runs…"

                  else if model.runsNotice == Nothing then
                    UI.emptyState "This space has no run."

                  else
                    text ""
                ]

            else
                let
                    words =
                        runListWords model

                    visible =
                        filterRuns model.runFilter model.runs
                in
                if List.isEmpty visible then
                    [ text "" ]

                else
                    List.map (viewGroup model.now model.selectedRun words) (Grouping.groupRuns visible)
           )


{-| The status filter: all, running, waiting, queued, failed and passed, each
with the number of runs it would show. `queued` is a run stopped by `queued`,
waiting for a worker or a slot (`Status.ofRun`). It hides rows only, so it never changes what is
fetched, and the choice stays in the model while the page is open.
-}
viewFilter : Model -> Html Msg
viewFilter model =
    div [ A.class "mnemo-run-filter" ]
        [ UI.segmented
            { value = model.runFilter
            , options =
                [ filterOption "all" (List.length model.runs)
                , filterOption "running" (countStatus "running" model.runs)
                , filterOption "waiting" (countStatus "waiting" model.runs)
                , filterOption "queued" (countStatus "queued" model.runs)
                , filterOption "failed" (countStatus "failed" model.runs)
                , filterOption "passed" (countStatus "passed" model.runs)
                ]
            , onSelect = SelectFilter
            }
        ]


filterOption : String -> Int -> ( String, String )
filterOption key count =
    ( key, key ++ " (" ++ String.fromInt count ++ ")" )


countStatus : String -> List Run -> Int
countStatus status runs =
    List.length (List.filter (\run -> shownStatus run == status) runs)


{-| The status a run row shows and filters on: `queued` for a run stopped by
`queued`, its own status otherwise.
-}
shownStatus : Run -> String
shownStatus run =
    Status.ofRun run.status run.stoppedBy


{-| The runs a filter would show: every run under `all`, only the runs of the
chosen status otherwise, and every run whose name, workflow or key contains the
filter when it is neither. The list stays what was fetched, so polling is
unchanged.
-}
filterRuns : String -> List Run -> List Run
filterRuns filter runs =
    List.filter
        (\run ->
            filter
                == "all"
                || shownStatus run
                == filter
                || matchesFolded filter run.workflow
                || matchesFolded filter (Format.runName run.workflow run.key run.params)
                || matchesFolded filter run.key
        )
        runs


{-| Case-insensitive substring match, so a filter matches its target whatever
case a person types.
-}
matchesFolded : String -> String -> Bool
matchesFolded needle haystack =
    String.contains (String.toLower needle) (String.toLower haystack)


{-| The run list shows a word only from a served, decoded answer: a console
without the route, and a failed read, leave every row as it was.
-}
runListWords : Model -> List Decode.OrchestratorRun
runListWords model =
    case model.orchestrator of
        Orchestrator.Loaded loaded ->
            loaded.report.runs

        _ ->
            []


viewOrchestrator : Model -> Html Msg
viewOrchestrator model =
    div [ A.class "mnemo-orchestrator" ]
        [ UI.panel "Orchestrator" (viewOrchestratorBody model) ]


viewOrchestratorBody : Model -> List (Html Msg)
viewOrchestratorBody model =
    case model.session of
        Nothing ->
            [ text "" ]

        Just _ ->
            if model.sessionExpired then
                [ text "" ]

            else
                case model.orchestrator of
                    Orchestrator.Loading ->
                        [ UI.emptyState "Loading the orchestrator's state…" ]

                    Orchestrator.NotServed ->
                        [ div [ A.class "mnemo-orchestrator-state" ]
                            [ text "This console does not serve the orchestrator's state (GET /api/orchestrator)." ]
                        ]

                    Orchestrator.Stale stale ->
                        viewNotice model
                            { level = "warning"
                            , route = "/api/orchestrator"
                            , title = "/api/orchestrator could not be read"
                            , detail = stale.notice
                            }
                            :: (case stale.report of
                                    Nothing ->
                                        []

                                    Just report ->
                                        viewOrchestratorReport model (Just stale.readAt) report
                               )

                    Orchestrator.Loaded loaded ->
                        viewOrchestratorReport model Nothing loaded.report


viewOrchestratorReport : Model -> Maybe Time.Posix -> Orchestrator -> List (Html Msg)
viewOrchestratorReport model staleReadAt orchestrator =
    div [ A.class "mnemo-orchestrator-state" ]
        [ text (Orchestrator.sentence orchestrator) ]
        :: (staleLine staleReadAt
                ++ viewHeartbeat model orchestrator
                ++ [ div [ A.class "mnemo-run-meta" ]
                        [ text
                            ("Causes: "
                                ++ (if List.isEmpty orchestrator.causes then
                                        "none"

                                    else
                                        String.join ", " orchestrator.causes
                                   )
                            )
                        ]
                   ]
                ++ viewOrchestratorRuns model orchestrator
           )


viewOrchestratorRuns : Model -> Orchestrator -> List (Html Msg)
viewOrchestratorRuns model orchestrator =
    if List.isEmpty orchestrator.runs then
        [ UI.emptyState "No run is left to move." ]

    else
        List.map (viewOrchestratorRun model) orchestrator.runs


viewOrchestratorRun : Model -> Decode.OrchestratorRun -> Html Msg
viewOrchestratorRun model run =
    let
        key =
            fullKeyFor model.runs run.run

        workflow =
            workflowFor model.runs run.run
    in
    div [ A.class "mnemo-orchestrator-run" ]
        ([ div [ A.class "mnemo-run-head" ]
            [ span [ A.class "mnemo-run-title", A.title run.run ] [ text run.run ]
            , span [ A.class "mnemo-orchestrator-badges" ]
                [ statusBadge run.status
                , span [ A.title run.reason ]
                    [ UI.badge (Orchestrator.toneKey run.word) (Orchestrator.labelWord run.word) ]
                ]
            ]
         , div [ A.class "mnemo-run-meta" ]
            [ text
                (Maybe.withDefault "workflow unknown" workflow
                    ++ " · "
                    ++ run.status
                    ++ " · "
                    ++ Orchestrator.labelWord run.word
                )
            ]
         , div [ A.class "mnemo-orchestrator-reason" ] [ text run.reason ]
         , div [ A.class "mnemo-run-meta" ] [ text (Orchestrator.wordExplanation run.word) ]
         ]
            ++ (case run.logFile of
                    Nothing ->
                        []

                    Just path ->
                        [ div [ A.class "mnemo-orchestrator-log" ]
                            [ text "Output file: "
                            , code [ A.class "mnemo-copy" ] [ text path ]
                            ]
                        ]
               )
            ++ [ div [ A.class "mnemo-orchestrator-open" ]
                    [ UI.btn { label = "Open run", enabled = True, onPress = SelectRun key } ]
               ]
        )


viewDeliveries : Model -> Html Msg
viewDeliveries model =
    div [ A.class "mnemo-deliveries" ]
        [ UI.panel "Deliveries" (viewDeliveriesBody model) ]


viewDeliveriesBody : Model -> List (Html Msg)
viewDeliveriesBody model =
    case Deliveries.list model.deliveries of
        Deliveries.Loading ->
            [ UI.emptyState "Loading the deliveries…" ]

        Deliveries.NotServed ->
            [ inlineNotice "mnemo-notice"
                "This console does not serve deliveries (GET /api/deliveries): not served."
            ]

        Deliveries.Stale stale ->
            case stale.data of
                Nothing ->
                    [ inlineNotice "mnemo-notice" stale.notice ]

                Just answer ->
                    inlineNotice "mnemo-notice" stale.notice
                        :: viewDeliveryRows model answer.deliveries

        Deliveries.Loaded loaded ->
            viewDeliveryRows model loaded.data.deliveries


viewDeliveryRows : Model -> List Decode.Delivery -> List (Html Msg)
viewDeliveryRows model deliveries =
    if List.isEmpty deliveries then
        [ UI.emptyState "This space has no delivery." ]

    else
        let
            visible =
                Deliveries.filtered model.deliveryFilter (Deliveries.ordered deliveries)
        in
        viewDeliveryFilter model (Deliveries.counts deliveries)
            :: (if List.isEmpty visible then
                    [ UI.emptyState "No delivery matches this filter." ]

                else
                    List.map (viewDeliveryRow model) visible
               )


{-| The deliveries filter: all, waiting for a person, moving and done, each with
the number of rows it would show. It hides rows only and reads nothing again.
-}
viewDeliveryFilter : Model -> Deliveries.Counts -> Html Msg
viewDeliveryFilter model counts =
    div [ A.class "mnemo-run-filter" ]
        [ UI.segmented
            { value = model.deliveryFilter
            , options =
                [ deliveryFilterOption "all" "all" counts.all
                , deliveryFilterOption "waiting" "waiting for a person" counts.waiting
                , deliveryFilterOption "moving" "moving" counts.moving
                , deliveryFilterOption "done" "done" counts.done
                ]
            , onSelect = SelectDeliveryFilter
            }
        ]


deliveryFilterOption : String -> String -> Int -> ( String, String )
deliveryFilterOption key label count =
    ( key, label ++ " (" ++ String.fromInt count ++ ")" )


viewDeliveryRow : Model -> Decode.Delivery -> Html Msg
viewDeliveryRow model delivery =
    let
        facts =
            Deliveries.rowText delivery

        selected =
            Deliveries.selected model.deliveries == Just delivery.workflow
    in
    {- The row is a group, not one button: its pull requests are links, and a
       link inside a button is neither valid nor reachable by keyboard. The
       button selects the delivery; each link is its own tab stop.
    -}
    div
        [ A.class
            ("mnemo-delivery-row"
                ++ (if selected then
                        " mnemo-delivery-row-selected"

                    else
                        ""
                   )
            )
        , A.attribute "role" "group"
        , A.attribute "aria-label" ("Delivery " ++ delivery.workflow)
        ]
        [ button
            [ A.class "mnemo-delivery-row-select"
            , A.type_ "button"
            , A.attribute "aria-current"
                (if selected then
                    "true"

                 else
                    "false"
                )
            , Ev.onClick (SelectDelivery delivery.workflow)
            ]
            [ div [ A.class "mnemo-run-head" ]
                [ span [ A.class "mnemo-run-title" ] [ text delivery.workflow ]
                , UI.badge "muted" facts.linear
                , if Deliveries.waitsForPerson delivery then
                    UI.badge "warning" "waits for a person"

                  else
                    text ""
                ]
            , div [ A.class "mnemo-run-meta" ]
                [ text
                    ("step "
                        ++ facts.step
                        ++ " · "
                        ++ Deliveries.who delivery
                        ++ " · "
                        ++ facts.counts
                    )
                ]
            ]
        , div [ A.class "mnemo-run-meta mnemo-delivery-prs" ]
            (Summary.viewPullRequestsLine "Pull requests: " delivery.pullRequests delivery.prs)
        , div [ A.class "mnemo-run-meta" ] [ text ("Blockers: " ++ facts.blockers) ]
        , div [ A.class "mnemo-delivery-approvals" ]
            (List.map
                (\approval ->
                    div [ A.class "mnemo-delivery-approval" ]
                        [ text (Deliveries.rowApprovalText approval) ]
                )
                delivery.approvals
            )
        ]


{-| The board of the selected delivery, in the detail column (the run graph
takes that column while Runs is shown). The board does not carry the step's
model, so the human-step command is read from the selected row of the list.
-}
viewDeliveryDetail : Model -> Html Msg
viewDeliveryDetail model =
    div [ A.class "mnemo-detail" ] <|
        case Deliveries.board model.deliveries of
            Deliveries.NoBoard ->
                [ UI.emptyState "Select a delivery to see its board." ]

            Deliveries.BoardLoading ->
                [ UI.emptyState "Loading the board…" ]

            Deliveries.BoardGone notice ->
                [ noticeText "mnemo-notice-error" notice ]

            Deliveries.BoardStale stale ->
                inlineNotice "mnemo-notice" stale.notice
                    :: (case stale.data of
                            Nothing ->
                                []

                            Just board ->
                                viewDeliveryBoardContent model board
                       )

            Deliveries.BoardLoaded board ->
                viewDeliveryBoardContent model board


viewDeliveryBoardContent : Model -> Decode.Board -> List (Html Msg)
viewDeliveryBoardContent model board =
    [ div [ A.class "mnemo-delivery-board" ]
        ([ div [ A.class "mnemo-run-head" ]
            [ span [ A.class "mnemo-run-title" ] [ text ("Board of " ++ board.workflow) ]
            , UI.badge "muted" ("current step " ++ Maybe.withDefault "done" board.current)
            ]
         , div [ A.class "mnemo-run-meta" ]
            [ text
                ("Blockers: "
                    ++ (if List.isEmpty board.blockers then
                            "none"

                        else
                            String.join "; " board.blockers
                       )
                )
            ]
         , div [ A.class "mnemo-run-meta mnemo-delivery-prs" ]
            (Summary.viewPullRequestsLine "Pull requests: "
                (boardPullRequests model board)
                (Maybe.map .prs (Deliveries.deliveryFor board.workflow model.deliveries) |> Maybe.withDefault [])
            )
         ]
            ++ viewDeliveryHumanStep model board
            ++ [ div [ A.class "mnemo-group-title" ] [ text "Steps and gates" ]
               , div [ A.class "mnemo-delivery-steps" ]
                    (List.map viewDeliveryStep board.steps)
               , div [ A.class "mnemo-group-title" ] [ text "Approvals" ]
               ]
            ++ (if List.any Deliveries.canApprove board.approvals then
                    [ UI.field "Your name"
                        (UI.textInput
                            { value = model.proposal.by
                            , placeholder = "ana"
                            , onInput = SetBy
                            }
                        )
                    ]

                else
                    []
               )
            ++ [ div [ A.class "mnemo-delivery-approvals" ]
                    (List.map (viewDeliveryApproval model board) board.approvals)
               ]
            ++ (case model.deliveries.notice of
                    Nothing ->
                        []

                    Just message ->
                        [ noticeText "mnemo-notice" message ]
               )
            ++ [ div [ A.class "mnemo-group-title" ] [ text "Last events" ]
               , viewDeliveryEvents board.events
               ]
        )
    ]


{-| A human step is recorded only through the CLI, on linked-pull-request
evidence. The board shows the command as copyable text and offers no control
that records it.
-}
viewDeliveryHumanStep : Model -> Decode.Board -> List (Html Msg)
viewDeliveryHumanStep model board =
    if Deliveries.modelFor board.workflow model.deliveries == Just "human" then
        case board.current of
            Nothing ->
                []

            Just step ->
                [ div [ A.class "mnemo-delivery-backfill" ]
                    [ span [] [ text "A person records this step with " ]
                    , code [ A.class "mnemo-copy" ]
                        [ text
                            ("mnemo delivery backfill "
                                ++ board.workflow
                                ++ " --through "
                                ++ step
                                ++ " --summary \"<what was delivered>\""
                            )
                        ]
                    ]
                ]

    else
        []


viewDeliveryStep : Decode.DeliveryStep -> Html Msg
viewDeliveryStep step =
    div
        [ A.class
            ("mnemo-delivery-step"
                ++ (if step.current then
                        " mnemo-delivery-step-current"

                    else
                        ""
                   )
            )
        , A.tabindex 0
        , A.attribute "role" "group"
        , A.attribute "aria-label"
            (step.id
                ++ ", "
                ++ step.title
                ++ ", "
                ++ step.state
                ++ (if step.gate then
                        ", gate"

                    else
                        ""
                   )
                ++ (if step.current then
                        ", current"

                    else
                        ""
                   )
            )
        ]
        [ span [ A.class "mnemo-delivery-step-id" ] [ text step.id ]
        , span [ A.class "mnemo-delivery-step-title" ] [ text step.title ]
        , UI.badge (deliveryStateTone step.state) step.state
        , text
            ((if step.gate then
                " · gate"

              else
                ""
             )
                ++ (if step.current then
                        " · current"

                    else
                        ""
                   )
            )
        ]


{-| The pull requests of a board: the board's own, or, from a console whose
board carries none, those of the selected row of the list.
-}
boardPullRequests : Model -> Decode.Board -> List Decode.PullRequest
boardPullRequests model board =
    if List.isEmpty board.pullRequests then
        Maybe.map .pullRequests (Deliveries.deliveryFor board.workflow model.deliveries)
            |> Maybe.withDefault []

    else
        board.pullRequests


viewDeliveryApproval : Model -> Decode.Board -> Decode.DeclaredApproval -> Html Msg
viewDeliveryApproval model board approval =
    div [ A.class "mnemo-delivery-approval" ]
        [ span [ A.class "mnemo-delivery-approval-text" ] [ text (Deliveries.approvalText approval) ]
        , text (" · gates " ++ approval.gates)
        , text
            (if approval.reached then
                " · reached"

             else
                " · not reached"
            )
        , viewDeliveryApproveControl model board approval
        ]


{-| The Approve control of an approval the delivery reached and that is not
given, always after the summary of what is approved (graphos-studio #23): the
control is drawn only together with its summary. It is disabled while the
write is posted and while no name is typed, so one click sends one write and
no empty `by` is sent.
-}
viewDeliveryApproveControl : Model -> Decode.Board -> Decode.DeclaredApproval -> Html Msg
viewDeliveryApproveControl model board approval =
    let
        issue =
            board.workflow
    in
    if
        not (Deliveries.canApprove approval)
            || Deliveries.isClosed issue approval.id model.deliveries
    then
        text ""

    else
        div [ A.class "mnemo-delivery-approve-control" ]
            [ Summary.viewSummary
                (Summary.deliveryApprovalSummary
                    { board | pullRequests = boardPullRequests model board }
                    (Deliveries.deliveryFor issue model.deliveries)
                    approval
                )
            , UI.btn
                { label = "Approve " ++ approval.id
                , enabled =
                    not (Deliveries.isSending issue approval.id model.deliveries)
                        && not (String.isEmpty model.proposal.by)
                , onPress = ApproveDelivery issue approval.id
                }
            ]


viewDeliveryEvents : List Decode.DeliveryEvent -> Html Msg
viewDeliveryEvents events =
    if List.isEmpty events then
        UI.emptyState "No event."

    else
        div [ A.class "mnemo-delivery-events" ]
            (List.map
                (\event ->
                    div [ A.class "mnemo-delivery-event" ]
                        [ text
                            (event.at
                                ++ " · "
                                ++ event.kind
                                ++ " · "
                                ++ event.step
                                ++ " · "
                                ++ event.summary
                                ++ " · "
                                ++ Maybe.withDefault "—" event.by
                                ++ (if List.isEmpty event.evidence then
                                        ""

                                    else
                                        " · evidence: " ++ String.join "; " event.evidence
                                   )
                            )
                        ]
                )
                events
            )


{-| The tone of a board row's state. The console (`mnemo delivery status`) names
the states `done`, `current`, `confirm`, `problem` and `todo`; the other words
are those of the run board, kept for a console that uses them.
-}
deliveryStateTone : String -> String
deliveryStateTone state =
    case state of
        "done" ->
            "success"

        "passed" ->
            "success"

        "current" ->
            "accent"

        "running" ->
            "accent"

        "confirm" ->
            "warning"

        "waiting" ->
            "warning"

        "failed" ->
            "danger"

        "problem" ->
            "danger"

        _ ->
            "muted"


viewHeartbeats : Model -> Html Msg
viewHeartbeats model =
    div [ A.class "mnemo-heartbeats" ]
        [ UI.panel "Heartbeats" (viewHeartbeatsBody model) ]


viewHeartbeatsBody : Model -> List (Html Msg)
viewHeartbeatsBody model =
    case model.heartbeats.state of
        Heartbeats.Loading ->
            [ UI.emptyState "Loading the orchestrators…" ]

        Heartbeats.NotServed ->
            [ div [ A.class "mnemo-heartbeats-not-served" ]
                [ text "This console does not serve the orchestrators (GET /api/orchestrators)." ]
            ]

        Heartbeats.Stale stale ->
            (inlineNotice "mnemo-notice" stale.notice :: staleLine (Just stale.readAt))
                ++ (case stale.data of
                        Nothing ->
                            []

                        Just answer ->
                            viewByField model
                                :: viewOrchestratorCards model answer
                                ++ viewHeldRuns model
                   )

        Heartbeats.Loaded loaded ->
            viewByField model
                :: viewOrchestratorCards model loaded.data
                ++ viewHeldRuns model


viewByField : Model -> Html Msg
viewByField model =
    div [ A.class "mnemo-heartbeat-by" ]
        [ UI.field "Who sends the write (by)"
            (UI.textInput
                { value = model.by
                , placeholder = "Your name"
                , onInput = SetHeartbeatsBy
                }
            )
        , viewOrigin model
        ]


{-| The origin the writes go to: the console that serves this page. It is
passed to the entry as a flag, so the view never asks for an origin and cannot
write anywhere else.
-}
viewOrigin : Model -> Html Msg
viewOrigin model =
    if String.isEmpty model.origin then
        text ""

    else
        div [ A.class "mnemo-run-meta", A.id "heartbeats-origin" ]
            [ text ("Writes go to the console at " ++ model.origin) ]


viewOrchestratorCards : Model -> Decode.Orchestrators -> List (Html Msg)
viewOrchestratorCards model answer =
    (if List.isEmpty answer.cards && answer.skipped == 0 then
        [ UI.emptyState "No orchestrator is configured." ]

     else
        List.map (viewHeartbeatCard model) answer.cards
    )
        ++ viewSkippedCards answer


{-| One row for the items of the answer that did not decode, with the first
decode error; the items that did decode are listed above it.
-}
viewSkippedCards : Decode.Orchestrators -> List (Html Msg)
viewSkippedCards answer =
    if answer.skipped == 0 then
        []

    else
        [ div [ A.class "mnemo-heartbeat-card mnemo-heartbeat-skipped", A.attribute "role" "group" ]
            [ div [ A.class "mnemo-run-head" ]
                [ span [ A.class "mnemo-run-title" ]
                    [ text
                        (String.fromInt answer.skipped
                            ++ (if answer.skipped == 1 then
                                    " orchestrator could not be read"

                                else
                                    " orchestrators could not be read"
                               )
                        )
                    ]
                , UI.badge "danger" "Unreadable"
                ]
            , div [ A.class "mnemo-run-meta" ]
                [ text (Maybe.withDefault "The item did not decode." answer.firstError) ]
            ]
        ]


viewHeldRuns : Model -> List (Html Msg)
viewHeldRuns model =
    let
        rows =
            Heartbeats.heldRuns model.heartbeats.state
    in
    if List.isEmpty rows then
        []

    else
        [ div [ A.class "mnemo-held-runs" ]
            [ div [ A.class "mnemo-group-title" ] [ text "Held runs" ]
            , div [ A.class "mnemo-held-runs-scroll" ]
                [ table [ A.class "mnemo-held-table" ]
                    [ thead []
                        [ tr []
                            (List.map (\label -> th [] [ text label ])
                                [ "Run", "Workflow", "Space", "PID", "Host", "Since", "What" ]
                            )
                        ]
                    , tbody [] (List.map viewHeldRow rows)
                    ]
                ]
            ]
        ]


viewHeldRow : Decode.HeldRun -> Html Msg
viewHeldRow held =
    tr
        [ A.class "mnemo-held-row"
        , A.tabindex 0
        , A.attribute "role" "button"
        , A.attribute "aria-label" ("Open run " ++ held.run ++ " in space " ++ held.space)
        , Ev.onClick (SelectHeldRun held.space held.run)
        , Ev.on "keydown" (activationDecoder (SelectHeldRun held.space held.run))
        ]
        [ td [ A.title held.run ] [ text held.run ]
        , td [] [ text held.workflow ]
        , td [] [ text held.space ]
        , td [] [ text (Maybe.withDefault "—" (Maybe.map String.fromInt held.pid)) ]
        , td [] [ text (Maybe.withDefault "—" held.host) ]
        , td [] [ text (Maybe.withDefault "—" held.since) ]
        , td [] [ text (Maybe.withDefault "—" held.what) ]
        ]


viewHeartbeatCard : Model -> Decode.Card -> Html Msg
viewHeartbeatCard model card =
    div
        [ A.class "mnemo-heartbeat-card"
        , A.tabindex 0
        , A.attribute "role" "group"
        , A.attribute "aria-label"
            ("Orchestrator " ++ Heartbeats.title card ++ ", " ++ Heartbeats.liveText card ++ ", space " ++ card.space)
        ]
        ([ div [ A.class "mnemo-run-head" ]
            [ span [ A.class "mnemo-run-title" ] [ text (Heartbeats.title card) ]
            , UI.badge (Heartbeats.statusTone card) (Heartbeats.liveText card)
            ]
         , div [ A.class "mnemo-run-meta" ]
            [ text
                ("space "
                    ++ card.space
                    ++ (case card.directory of
                            Just directory ->
                                " · directory " ++ directory

                            Nothing ->
                                " · no orchestrator entry"
                       )
                )
            ]
         ]
            ++ (case Heartbeats.stateText card of
                    Just state ->
                        [ div [ A.class "mnemo-run-meta" ] [ text ("State: " ++ state) ] ]

                    Nothing ->
                        []
               )
            ++ [ div [ A.class "mnemo-run-meta" ]
                    [ text
                        (case card.holder of
                            Just holder ->
                                "pid " ++ String.fromInt holder.pid ++ " · host " ++ holder.host ++ " · since " ++ holder.since

                            Nothing ->
                                "pid — · host —"
                        )
                    ]
               , div [ A.class "mnemo-orchestrator-heartbeat" ]
                    [ text (Heartbeats.heartbeatText model.now card) ]
               , div [ A.class "mnemo-run-meta" ] [ text (Heartbeats.countsText card) ]
               , div [ A.class "mnemo-run-meta" ]
                    [ text
                        ("Causes: "
                            ++ (case card.heartbeat of
                                    Just beat ->
                                        if List.isEmpty beat.causes then
                                            "none"

                                        else
                                            String.join ", " beat.causes

                                    Nothing ->
                                        "none"
                               )
                        )
                    ]
               ]
            ++ (if card.supervised then
                    div [ A.class "mnemo-run-meta" ]
                        [ text
                            ("Restarts: "
                                ++ Maybe.withDefault "—" (Maybe.map String.fromInt card.restarts)
                                ++ " · last exit: "
                                ++ (case card.lastExit of
                                        Just exit ->
                                            "code " ++ String.fromInt exit.code ++ " at " ++ exit.at

                                        Nothing ->
                                            "—"
                                   )
                            )
                        ]
                        :: List.filterMap
                            (\( label, value ) ->
                                Maybe.map (\v -> div [ A.class "mnemo-run-meta" ] [ text (label ++ v) ]) value
                            )
                            [ ( "Last start: ", card.lastStart )
                            , ( "Next start: ", card.nextStart )
                            , ( "Stopped by: ", card.stoppedBy )
                            ]

                else
                    []
               )
            ++ (case card.log of
                    Nothing ->
                        []

                    Just path ->
                        [ div [ A.class "mnemo-orchestrator-log" ]
                            [ text "Log: "
                            , code [ A.class "mnemo-copy" ] [ text path ]
                            ]
                        ]
               )
            ++ [ viewOrchestratorControls model card ]
        )


viewOrchestratorControls : Model -> Decode.Card -> Html Msg
viewOrchestratorControls model card =
    div [ A.class "mnemo-heartbeat-controls" ]
        (List.filterMap (viewOrchestratorControl model card)
            [ Heartbeats.Start, Heartbeats.Stop, Heartbeats.Beat ]
        )


viewOrchestratorControl : Model -> Decode.Card -> Heartbeats.Action -> Maybe (Html Msg)
viewOrchestratorControl model card action =
    case ( card.name, Heartbeats.canOffer card action ) of
        ( Just entryName, True ) ->
            viewOrchestratorControlFor model entryName action

        _ ->
            Nothing


viewOrchestratorControlFor : Model -> String -> Heartbeats.Action -> Maybe (Html Msg)
viewOrchestratorControlFor model entryName action =
    let
        control =
            Heartbeats.controlFor entryName action model.heartbeats

        sending =
            Heartbeats.isSending control

        onPress =
            case action of
                Heartbeats.Start ->
                    StartOrchestrator entryName

                Heartbeats.Stop ->
                    StopOrchestrator entryName

                Heartbeats.Beat ->
                    BeatOrchestrator entryName

        actionClass =
            case action of
                Heartbeats.Start ->
                    "mnemo-control-start"

                Heartbeats.Stop ->
                    "mnemo-control-stop"

                Heartbeats.Beat ->
                    "mnemo-control-beat"
    in
    Just
        (div [ A.class ("mnemo-heartbeat-control " ++ actionClass) ]
            [ UI.btn
                { label = Heartbeats.actionLabel action
                , enabled = not sending
                , onPress = onPress
                }
            , case Heartbeats.controlText control of
                Nothing ->
                    text ""

                Just message ->
                    div [ A.class "mnemo-run-meta" ] [ text message ]
            ]
        )


tokenTotal : (Decode.Tokens -> Maybe Int) -> Run -> Maybe Int
tokenTotal field run =
    case run.tokens of
        Nothing ->
            Nothing

        Just tokens ->
            field tokens


workflowFor : List Run -> String -> Maybe String
workflowFor runs name =
    runs
        |> List.filter (runMatches name)
        |> List.head
        |> Maybe.map .workflow


fullKeyFor : List Run -> String -> String
fullKeyFor runs name =
    runs
        |> List.filter (runMatches name)
        |> List.head
        |> Maybe.map .key
        |> Maybe.withDefault name


runMatches : String -> Run -> Bool
runMatches name run =
    run.key == name || Orchestrator.localName run.key == name


staleLine : Maybe Time.Posix -> List (Html Msg)
staleLine staleReadAt =
    case staleReadAt of
        Nothing ->
            []

        Just readAt ->
            [ div [ A.class "mnemo-run-meta" ]
                [ text ("Stale: last read " ++ Format.isoFromMillis (Time.posixToMillis readAt) ++ ".") ]
            ]


viewHeartbeat : Model -> Orchestrator -> List (Html Msg)
viewHeartbeat model orchestrator =
    case orchestrator.lastHeartbeat of
        Nothing ->
            [ div [ A.class "mnemo-run-meta" ] [ text "No heartbeat has been recorded." ] ]

        Just time ->
            [ div [ A.class "mnemo-orchestrator-heartbeat" ]
                [ text
                    ("Last heartbeat "
                        ++ time
                        ++ (case Orchestrator.heartbeatAge model.now time of
                                Just age ->
                                    " (" ++ age ++ ")"

                                Nothing ->
                                    ""
                           )
                        ++ (case orchestrator.sequence of
                                Just sequence ->
                                    ", sequence " ++ String.fromInt sequence

                                Nothing ->
                                    ""
                           )
                    )
                ]
            , div [ A.class "mnemo-run-meta" ] [ text (countsText orchestrator) ]
            ]


countsText : Orchestrator -> String
countsText orchestrator =
    let
        count label value =
            Maybe.map (\number -> String.fromInt number ++ " " ++ label) value

        parts =
            List.filterMap identity
                [ count "held" orchestrator.held
                , count "launched" orchestrator.launched
                , count "left to a person" orchestrator.leftToPerson
                ]
    in
    if List.isEmpty parts then
        "The heartbeat records no count."

    else
        "The heartbeat: " ++ String.join ", " parts ++ "."


viewGroup : Time.Posix -> Maybe String -> List Decode.OrchestratorRun -> Grouping.WorkflowGroup -> Html Msg
viewGroup now selectedRun words group =
    div [ A.class "mnemo-group" ]
        [ viewGroupHeader group
        , div [] (List.map (\run -> viewRun now selectedRun (Orchestrator.wordFor words run.key) run) group.runs)
        ]


viewGroupHeader : Grouping.WorkflowGroup -> Html Msg
viewGroupHeader group =
    let
        count =
            List.length group.runs

        ( card, prompt ) =
            sumTokens group.runs
    in
    div [ A.class "mnemo-group-title" ]
        [ text group.workflow
        , span [ A.class "muted" ]
            [ text " · "
            , text
                (String.fromInt count
                    ++ (if count == 1 then
                            " run"

                        else
                            " runs"
                       )
                )
            , text " · "
            , span [ A.title (String.fromInt (Maybe.withDefault 0 card) ++ " card tokens") ]
                [ text ("card " ++ Format.formatTokens card) ]
            , text " · "
            , span [ A.title (String.fromInt (Maybe.withDefault 0 prompt) ++ " prompt tokens") ]
                [ text ("prompt " ++ Format.formatTokens prompt) ]
            ]
        ]


{-| The token totals the runs in a group report, summed across the runs that
report each one. A total no run reports stays `Nothing`, shown as `—`.
-}
sumTokens : List Run -> ( Maybe Int, Maybe Int )
sumTokens runs =
    ( sumField .card runs
    , sumField .prompt runs
    )


sumField : (Decode.Tokens -> Maybe Int) -> List Run -> Maybe Int
sumField field runs =
    let
        reported =
            List.filterMap
                (\run ->
                    case run.tokens of
                        Just tokens ->
                            field tokens

                        Nothing ->
                            Nothing
                )
                runs
    in
    if List.isEmpty reported then
        Nothing

    else
        Just (List.sum reported)


viewRun : Time.Posix -> Maybe String -> Maybe Decode.OrchestratorRun -> Run -> Html Msg
viewRun now selectedRun word run =
    let
        name =
            Format.runName run.workflow run.key run.params

        secondary =
            run.workflow ++ " · " ++ Format.shortRunId run.key
    in
    button
        [ A.class
            ("mnemo-run"
                ++ (if selectedRun == Just run.key then
                        " mnemo-run-selected"

                    else
                        ""
                   )
            )
        , A.type_ "button"
        , A.id (runRowId run.key)
        , A.attribute "aria-pressed"
            (if selectedRun == Just run.key then
                "true"

             else
                "false"
            )
        , Ev.onClick (SelectRun run.key)
        ]
        [ div [ A.class "mnemo-run-head" ]
            [ span [ A.class "mnemo-run-title" ] [ text name ]
            , if name == secondary then
                text ""

              else
                span [ A.class "mnemo-run-subtitle", A.title run.key ] [ text secondary ]
            , UI.copyButton { value = run.key, label = "Copy the run key", onPress = CopyKey run.key }
            , span [ A.class "mnemo-orchestrator-badges" ]
                (statusBadge (shownStatus run)
                    :: (case word of
                            Nothing ->
                                []

                            Just given ->
                                if isFinalStatus run.status then
                                    []

                                else
                                    [ span [ A.title given.reason ]
                                        [ UI.badge (Orchestrator.toneKey given.word) (Orchestrator.labelWord given.word) ]
                                    ]
                       )
                )
            ]
        , div [ A.class "mnemo-run-meta" ]
            [ span [ A.title run.started ] [ text ("started " ++ Format.relative now run.started) ]
            , text " · "
            , span
                [ A.title
                    (Format.duration now run.started run.ended
                        ++ (if run.ended == Nothing then
                                ", still going"

                            else
                                ""
                           )
                    )
                ]
                [ text ("duration " ++ Format.duration now run.started run.ended) ]
            ]
        , div [ A.class "mnemo-run-meta" ]
            [ text (String.fromInt run.stepRuns ++ " step runs · " ++ String.fromInt run.waiting ++ " waiting") ]
        , div [ A.class "mnemo-run-tokens" ]
            [ span [ A.title (String.fromInt (Maybe.withDefault 0 (tokenTotal .card run)) ++ " card tokens") ]
                [ text ("card " ++ Format.formatTokens (tokenTotal .card run)) ]
            , span [ A.title (String.fromInt (Maybe.withDefault 0 (tokenTotal .prompt run)) ++ " prompt tokens") ]
                [ text ("prompt " ++ Format.formatTokens (tokenTotal .prompt run)) ]
            ]
        ]


isFinalStatus : String -> Bool
isFinalStatus status =
    status == "passed" || status == "cancelled"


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
