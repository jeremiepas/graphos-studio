module Mnemo.RunList exposing (viewRuns)

{-| The run list: the space's note, the orchestrator view, and the workflows
with their runs. The graph view is its own module (`Mnemo.GraphView`); these
functions only render, the state and messages live in `Mnemo.State`.
-}

import Html exposing (Html, button, code, div, span, text)
import Html.Attributes as A
import Html.Events as Ev
import Mnemo.Decode as Decode exposing (Orchestrator, Run)
import Mnemo.Format as Format
import Mnemo.Grouping as Grouping
import Mnemo.Orchestrator as Orchestrator
import Mnemo.Parts exposing (inlineNotice, statusBadge, viewNotice)
import Mnemo.State exposing (Model, Msg(..))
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


viewRuns : Model -> Html Msg
viewRuns model =
    div [ A.class "mnemo-runs" ] <|
        viewNote model
            :: viewOrchestrator model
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


{-| The status filter: all, running, waiting, failed and passed, each with the
number of runs it would show. It hides rows only, so it never changes what is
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
    List.length (List.filter (\run -> run.status == status) runs)


{-| The runs a filter would show: every run under `all`, only the runs of the
chosen status otherwise. The list stays what was fetched, so polling is
unchanged.
-}
filterRuns : String -> List Run -> List Run
filterRuns filter runs =
    List.filter
        (\run ->
            filter == "all" || run.status == filter
        )
        runs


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
            , text (String.fromInt count
                    ++ (if count == 1 then " run" else " runs")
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
        , A.attribute "aria-pressed"
            (if selectedRun == Just run.key then
                "true"

             else
                "false"
            )
        , Ev.onClick (SelectRun run.key)
        ]
        [ div [ A.class "mnemo-run-head" ]
            [ span [ A.class "mnemo-run-title", A.title run.key ] [ text (Format.shortRunId run.key) ]
            , UI.copyButton { value = run.key, label = "Copy the run key", onPress = CopyKey run.key }
            , span [ A.class "mnemo-orchestrator-badges" ]
                (statusBadge run.status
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
            , span [ A.title (Format.duration now run.started run.ended ++ (if run.ended == Nothing then ", still going" else "")) ]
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
