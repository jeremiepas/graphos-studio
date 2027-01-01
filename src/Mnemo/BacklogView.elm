module Mnemo.BacklogView exposing (navLabel, view)

{-| The Backlog page (`mnemo-backlog`): the workflows of the selected space
that were never started, with the ones whose runs were all cancelled behind a
toggle, or every workflow. One card each, unblocked first and then oldest. A
card says where the workflow comes from, what ran of it, what it requires and
whether that passed, and holds Start and Queue, the two ways to send
`POST /api/runs` (Queue adds `"queue": true`). A control the console would
refuse is disabled with the reason, never hidden.
-}

import Dict
import Html exposing (Html, div, span, text)
import Html.Attributes as A
import Mnemo.Backlog as Backlog exposing (Outcome(..))
import Mnemo.BacklogData as Data exposing (Item)
import Mnemo.Format as Format
import Mnemo.LibraryProposalsView as LibraryProposalsView
import Mnemo.State exposing (Model, Msg(..))
import Studio.DesignSystem.Components as UI


{-| The nav label: the count of the workflows never started appears as soon as
a read answered, whichever view is open.
-}
navLabel : Model -> String
navLabel model =
    case Backlog.count model.backlog of
        Just n ->
            "Backlog (" ++ String.fromInt n ++ ")"

        Nothing ->
            "Backlog"


view : Model -> Html Msg
view model =
    div [ A.class "mnemo-detail", A.id "backlog-page" ]
        [ case model.session of
            Nothing ->
                UI.emptyState "No session."

            Just _ ->
                viewLoaded model
        , case model.session of
            Just _ ->
                Html.map LibraryMsg (LibraryProposalsView.backlogSection model.libraries)

            Nothing ->
                text ""
        ]


viewLoaded : Model -> Html Msg
viewLoaded model =
    case model.backlog.list of
        Backlog.Loading ->
            UI.emptyState "Loading the backlog…"

        Backlog.NotServed ->
            div [ A.id "backlog-not-served", A.class "mnemo-notice" ]
                [ span [] [ text "This console does not offer the backlog yet: it answered 404 to GET /api/workflows/backlog." ]
                , UI.btn { label = "Retry", enabled = True, onPress = Retry }
                ]

        Backlog.Stale stale ->
            div [ A.class "mnemo-backlog" ]
                (div [ A.class "mnemo-notice mnemo-notice-error", A.id "backlog-stale" ]
                    [ span [] [ text stale.notice ]
                    , UI.btn { label = "Retry", enabled = True, onPress = Retry }
                    ]
                    :: (case stale.data of
                            Just answer ->
                                viewAnswer model answer

                            Nothing ->
                                []
                       )
                )

        Backlog.Loaded loaded ->
            div [ A.class "mnemo-backlog" ] (viewAnswer model loaded.data)


viewAnswer : Model -> Data.Backlog -> List (Html Msg)
viewAnswer model answer =
    let
        rows =
            Data.visible model.backlog.filter answer.workflows |> Data.sorted
    in
    [ div [ A.class "mnemo-backlog-head" ]
        [ span [ A.class "mnemo-title" ] [ text "Backlog" ]
        , UI.badge
            (if answer.counts.neverStarted == 0 then
                "muted"

             else
                "accent"
            )
            (String.fromInt answer.counts.neverStarted ++ " never started")
        , span [ A.class "muted" ]
            [ text
                (String.fromInt answer.counts.allCancelled
                    ++ " all cancelled · "
                    ++ String.fromInt answer.counts.workflows
                    ++ " workflows"
                )
            ]
        ]
    , UI.segmented
        { value = Data.filterKey model.backlog.filter
        , options =
            [ ( "never", "Never started" )
            , ( "cancelled", "Also all cancelled" )
            , ( "all", "Show all" )
            ]
        , onSelect = SetBacklogFilter
        }
    , UI.field "Your name"
        (UI.textInput
            { value = model.proposal.by
            , placeholder = "ana"
            , onInput = SetBy
            }
        )
    , div [ A.class "muted" ] [ text "Unblocked first, then oldest." ]
    ]
        ++ (if List.isEmpty rows then
                [ UI.emptyState (emptyText model.backlog.filter) ]

            else
                List.map (viewCard model) rows
           )


emptyText : Data.Filter -> String
emptyText filter =
    case filter of
        Data.NeverStarted ->
            "Every workflow of this space has a run."

        Data.NeverOrCancelled ->
            "No workflow is unstarted or fully cancelled."

        Data.All ->
            "This space has no startable workflow."


viewCard : Model -> Item -> Html Msg
viewCard model item =
    div [ A.class "mnemo-backlog-card", A.attribute "data-workflow" item.workflow ]
        [ div [ A.class "mnemo-backlog-title" ]
            ([ span [ A.class "mnemo-run-title" ] [ text item.workflow ]
             , if item.neverStarted then
                UI.badge "accent" "never started"

               else if item.allCancelled then
                UI.badge "warning" "all cancelled"

               else
                UI.badge "muted" (String.fromInt item.runs.total ++ " runs")
             ]
                ++ (if item.blocked then
                        [ UI.badge "danger" "blocked" ]

                    else
                        []
                   )
                ++ (if item.available then
                        []

                    else
                        [ UI.badge "muted" "unavailable" ]
                   )
            )
        , div [ A.class "mnemo-backlog-description" ]
            [ text (Maybe.withDefault "No description." item.description) ]
        , viewFacts model item
        , viewRuns model item
        , viewRequires item
        , viewQueuedBy item
        , viewControls model item
        ]


viewFacts : Model -> Item -> Html Msg
viewFacts model item =
    div [ A.class "muted mnemo-backlog-facts" ]
        [ text
            (String.join " · "
                (List.filterMap identity
                    [ Maybe.map (\change -> "change " ++ change) item.change
                    , Just
                        (case item.source of
                            Just path ->
                                "source " ++ path

                            Nothing ->
                                "source not found"
                        )
                    , Just
                        (case item.created of
                            Just created ->
                                "created " ++ Format.relative model.now created

                            Nothing ->
                                "creation date not found"
                        )
                    ]
                )
            )
        ]


viewRuns : Model -> Item -> Html Msg
viewRuns model item =
    let
        counts =
            item.runs

        pairs =
            [ ( "passed", counts.passed )
            , ( "failed", counts.failed )
            , ( "cancelled", counts.cancelled )
            , ( "running", counts.running )
            , ( "queued", counts.queued )
            , ( "waiting", counts.waiting )
            , ( "stopped", counts.stopped )
            , ( "abandoned", counts.abandoned )
            ]
                |> List.filter (\( _, n ) -> n > 0)
                |> List.map (\( name, n ) -> String.fromInt n ++ " " ++ name)
    in
    div [ A.class "mnemo-backlog-runs" ]
        [ span [ A.class "mnemo-summary-label" ] [ text "Runs " ]
        , text
            (if counts.total == 0 then
                "none"

             else
                String.fromInt counts.total ++ " (" ++ String.join ", " pairs ++ ")"
            )
        , case item.lastRun of
            Just last ->
                span []
                    [ text " · last run "
                    , UI.btn
                        { label = Format.shortRunId last.run
                        , enabled = True
                        , onPress = OpenBacklogRun last.run
                        }
                    , text (" " ++ last.status ++ " " ++ Format.relative model.now last.started)
                    ]

            Nothing ->
                text ""
        ]


viewRequires : Item -> Html Msg
viewRequires item =
    if List.isEmpty item.requires then
        text ""

    else
        div [ A.class "mnemo-backlog-requires" ]
            [ span [ A.class "mnemo-summary-label" ] [ text "Requires " ]
            , text
                (String.join ", "
                    (List.map
                        (\requirement ->
                            requirement.workflow
                                ++ (if requirement.passed then
                                        " (passed)"

                                    else
                                        " (not passed)"
                                   )
                        )
                        item.requires
                    )
                )
            , case Data.blockedText item of
                Just reason ->
                    div [ A.class "mnemo-backlog-blocked" ] [ text (String.toUpper (String.left 1 reason) ++ String.dropLeft 1 reason) ]

                Nothing ->
                    text ""
            ]


viewQueuedBy : Item -> Html Msg
viewQueuedBy item =
    if List.isEmpty item.queuedBy then
        text ""

    else
        div [ A.class "muted mnemo-backlog-queued-by" ]
            [ text ("Queued by " ++ String.join ", " item.queuedBy) ]


viewControls : Model -> Item -> Html Msg
viewControls model item =
    let
        blocked =
            Backlog.actionBlocked model.proposal.by item model.backlog
    in
    div [ A.class "mnemo-backlog-control" ]
        (List.map (viewParam model item) item.params
            ++ [ div [ A.class "mnemo-backlog-actions" ]
                    [ UI.btnPrimary { label = "Start", enabled = blocked == Nothing, onPress = SendBacklog False item.workflow }
                    , UI.btn { label = "Queue", enabled = blocked == Nothing, onPress = SendBacklog True item.workflow }
                    ]
               , case blocked of
                    Just reason ->
                        div [ A.class "muted mnemo-backlog-reason" ] [ text reason ]

                    Nothing ->
                        text ""
               , viewOutcome model item
               ]
        )


viewParam : Model -> Item -> String -> Html Msg
viewParam model item name =
    UI.field name
        (UI.textInput
            { value = Backlog.paramValue item.workflow name model.backlog
            , placeholder = name
            , onInput = SetBacklogParam item.workflow name
            }
        )


viewOutcome : Model -> Item -> Html Msg
viewOutcome model item =
    case Dict.get item.workflow model.backlog.outcomes of
        Nothing ->
            text ""

        Just (Working queue) ->
            div [ A.class "mnemo-notice" ]
                [ text
                    (if queue then
                        "Queueing the run…"

                     else
                        "Starting the run…"
                    )
                ]

        Just (Done done) ->
            div [ A.class "mnemo-notice mnemo-backlog-done" ]
                [ text
                    ((if done.queued then
                        "The console queued the run "

                      else
                        "The console accepted the run "
                     )
                        ++ done.run
                        ++ (if done.queued then
                                " (202): it waits for an orchestrator or a person."

                            else if done.launched then
                                " (202) and launched it."

                            else
                                " (202)."
                           )
                    )
                , UI.btn { label = "Open the run", enabled = True, onPress = OpenBacklogRun done.run }
                ]

        Just (Refusal refusal) ->
            div [ A.class "mnemo-notice mnemo-notice-error mnemo-backlog-refusal" ]
                [ text
                    ("The console refused (HTTP "
                        ++ String.fromInt refusal.status
                        ++ "): "
                        ++ (if String.isEmpty refusal.message then
                                "it gave no message."

                            else
                                refusal.message
                           )
                    )
                , case refusal.live of
                    Just run ->
                        UI.btn { label = "Open " ++ Format.shortRunId run, enabled = True, onPress = OpenBacklogRun run }

                    Nothing ->
                        text ""
                ]

        Just (Unreached message) ->
            div [ A.class "mnemo-notice mnemo-notice-error" ]
                [ text ("The start did not reach the console: " ++ message) ]
