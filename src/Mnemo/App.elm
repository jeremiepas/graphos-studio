module Mnemo.App exposing
    ( Model
    , Msg(..)
    , init
    , initialModel
    , subscriptions
    , update
    , view
    )

{-| The Mnemo page: the console's spaces on the left, the workflows and their
runs with status and token use, and the read-only graph of the selected run.
The session holds the selected space; the only write is its selection.
-}

import Dict
import Html exposing (Html, button, code, div, span, table, tbody, td, text, th, thead, tr)
import Html.Attributes as A
import Html.Events as Ev
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.Decode as Decode exposing (Graph, Orchestrator, Run, RunDetail, Session, StepRunDetail)
import Mnemo.Format as Format
import Mnemo.Grouping as Grouping
import Mnemo.Heartbeats as Heartbeats
import Mnemo.Layout as Layout
import Mnemo.Orchestrator as Orchestrator
import Mnemo.Status as Status
import Studio.DesignSystem.Components as UI
import Studio.DesignSystem.Tokens as Tokens exposing (Theme(..))
import Svg
import Svg.Attributes as SA
import Svg.Events as SE
import Task
import Time



-- MODEL


type alias Model =
    { theme : Theme
    , origin : String
    , session : Maybe Session
    , note : Maybe String
    , tags : List String
    , noteNotice : Maybe String
    , sessionNotice : Maybe String
    , sessionExpired : Bool
    , runs : List Run
    , runsNotice : Maybe String
    , runsLoading : Bool
    , runsLoaded : Bool
    , selectionNotice : Maybe String
    , selectedRun : Maybe String
    , runDetail : Maybe RunDetail
    , runDetailNotice : Maybe String
    , graph : Maybe Graph
    , graphNotice : Maybe String
    , stepRun : Maybe StepRunDetail
    , stepRunKey : Maybe String
    , stepRunNotice : Maybe String
    , now : Time.Posix
    , orchestrator : Orchestrator.State
    , heartbeats : Heartbeats.Model
    , by : String
    , pendingHeldRun : Maybe String
    }


initialModel : Model
initialModel =
    { theme = Light
    , origin = ""
    , session = Nothing
    , note = Nothing
    , noteNotice = Nothing
    , tags = []
    , sessionNotice = Nothing
    , sessionExpired = False
    , runs = []
    , runsNotice = Nothing
    , runsLoading = False
    , runsLoaded = False
    , selectionNotice = Nothing
    , selectedRun = Nothing
    , runDetail = Nothing
    , runDetailNotice = Nothing
    , graph = Nothing
    , graphNotice = Nothing
    , stepRun = Nothing
    , stepRunKey = Nothing
    , stepRunNotice = Nothing
    , now = Time.millisToPosix 0
    , orchestrator = Orchestrator.Loading
    , heartbeats = Heartbeats.empty
    , by = ""
    , pendingHeldRun = Nothing
    }



-- MESSAGES


type Msg
    = GotSession (Result Api.Error Session)
    | GotSpace (Result Api.Error Session)
    | SelectSpace String
    | GotRuns (Result Api.Error Api.RunList)
    | GotOrchestrator Time.Posix (Result Api.Error Orchestrator)
    | FetchOrchestrator Time.Posix
    | GotOrchestrators Time.Posix (Result Api.Error Decode.Orchestrators)
    | FetchOrchestrators Time.Posix
    | Poll Time.Posix
    | SelectRun String
    | SelectHeldRun String String
    | SetBy String
    | StartOrchestrator String
    | StopOrchestrator String
    | BeatOrchestrator String
    | GotOrchestratorWrite String Heartbeats.Action (Result Api.Error Decode.WriteOutcome)
    | GotRun (Result Api.Error RunDetail)
    | GotGraph (Result Api.Error Graph)
    | OpenStepRun String
    | GotStepRun (Result Api.Error StepRunDetail)
    | Retry
    | SelectNote String (List String)
    | GotSaveNote (Result Api.Error Decode.SavedNote)



-- INIT / UPDATE


init : String -> ( Model, Cmd Msg )
init origin =
    ( { initialModel | origin = origin }, Api.getSession GotSession )


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        GotSession (Ok session) ->
            ( { model
                | session = Just session
                , sessionNotice = Nothing
                , sessionExpired = False
                , runsLoading = True
                , orchestrator = Orchestrator.Loading
              }
            , Cmd.batch
                [ Api.getRuns GotRuns
                , Task.perform FetchOrchestrator Time.now
                , Task.perform FetchOrchestrators Time.now
                ]
            )

        GotSession (Err Api.Unauthorized) ->
            ( { model | sessionExpired = True, sessionNotice = Nothing }
            , Cmd.none
            )

        GotSession (Err err) ->
            ( { model | sessionNotice = Just (describeError "/api/session" err) }
            , Cmd.none
            )

        SelectSpace name ->
            case model.session of
                Nothing ->
                    ( model, Cmd.none )

                Just session ->
                    if session.space == name then
                        ( model, Cmd.none )

                    else
                        ( { model | selectionNotice = Nothing }
                        , Api.selectSpace { csrf = session.csrf, space = name } GotSpace
                        )

        GotSpace (Ok session) ->
            let
                cleared =
                    { model
                        | session = Just session
                        , selectionNotice = Nothing
                        , runsLoading = True
                        , runsNotice = Nothing
                        , selectedRun = Nothing
                        , runDetail = Nothing
                        , runDetailNotice = Nothing
                        , graph = Nothing
                        , graphNotice = Nothing
                        , stepRun = Nothing
                        , stepRunKey = Nothing
                        , stepRunNotice = Nothing
                        , orchestrator = Orchestrator.Loading
                        , pendingHeldRun = Nothing
                    }

                ( selected, runCommands ) =
                    case model.pendingHeldRun of
                        Nothing ->
                            ( cleared, [] )

                        Just key ->
                            ( { cleared | selectedRun = Just key }
                            , [ Api.getRun key GotRun, Api.getGraph key GotGraph ]
                            )
            in
            ( selected
            , Cmd.batch
                ([ Api.getRuns GotRuns, Task.perform FetchOrchestrator Time.now ]
                    ++ runCommands
                )
            )

        GotSpace (Err Api.Unauthorized) ->
            ( { model
                | sessionExpired = True
                , selectionNotice = Just "The session expired; the space did not change."
                , pendingHeldRun = Nothing
              }
            , Cmd.none
            )

        GotSpace (Err err) ->
            ( { model
                | selectionNotice = Just (describeError "/api/session/space" err)
                , pendingHeldRun = Nothing
              }
            , Cmd.none
            )

        {- The note and its tags for the selected space. The note says nothing
        about the space's runs or a decision; it carries only what a person
        wrote. With no session the note is cleared and nothing is sent. -}
        SelectNote note tags ->
            let
                savedNote =
                    if note == "" then
                        Nothing

                    else
                        Just note
            in
            case model.session of
                Nothing ->
                    ( { model
                        | note = Nothing
                        , tags = []
                        , noteNotice = Nothing
                      }
                    , Cmd.none
                    )

                Just session ->
                    ( { model
                        | note = savedNote
                        , tags = tags
                        , noteNotice = Just "Saving the note…"
                      }
                    , Api.saveNote { csrf = session.csrf, space = session.space, note = savedNote, tags = tags } GotSaveNote
                    )

        GotSaveNote (Ok saved) ->
            ( { model
                | note = saved.note
                , tags = saved.tags
                , noteNotice = Nothing
              }
            , Cmd.none
            )

        GotSaveNote (Err err) ->
            ( { model
                | noteNotice = Just (describeError "/api/session/space" err)
              }
            , Cmd.none
            )

        GotRuns (Ok runList) ->
            ( { model
                | runs = runList.runs
                , runsNotice =
                    if runList.skipped > 0 then
                        let
                            count =
                                String.fromInt runList.skipped

                            noun =
                                if runList.skipped == 1 then
                                    "run"

                                else
                                    "runs"
                        in
                        Just (count ++ " " ++ noun ++ " left out: " ++ Maybe.withDefault "" runList.firstError)

                    else
                        Nothing
                , runsLoading = False
                , runsLoaded = True
              }
            , Cmd.none
            )

        GotRuns (Err Api.Unauthorized) ->
            ( { model
                | sessionExpired = True
                , runsNotice = Just ("401 from /api/runs: the session expired; " ++ runsLeft model)
                , runsLoading = False
              }
            , Cmd.none
            )

        GotRuns (Err err) ->
            ( { model
                | runsNotice = Just (describeError "/api/runs" err ++ " " ++ runsLeft model)
                , runsLoading = False
              }
            , Cmd.none
            )

        FetchOrchestrator posix ->
            ( { model | now = posix }
            , Api.getOrchestrator (GotOrchestrator posix)
            )

        GotOrchestrator readAt (Ok report) ->
            ( { model
                | now = readAt
                , orchestrator = Orchestrator.Loaded { report = report, readAt = readAt }
              }
            , Cmd.none
            )

        GotOrchestrator _ (Err Api.Unauthorized) ->
            ( { model | sessionExpired = True }
            , Cmd.none
            )

        GotOrchestrator _ (Err Api.NotFound) ->
            ( { model | orchestrator = Orchestrator.NotServed }
            , Cmd.none
            )

        GotOrchestrator readAt (Err err) ->
            let
                message =
                    describeError "/api/orchestrator" err
            in
            ( { model
                | orchestrator =
                    case model.orchestrator of
                        Orchestrator.Loaded loaded ->
                            Orchestrator.Stale
                                { report = Just loaded.report
                                , readAt = loaded.readAt
                                , notice = message ++ " The last state stays."
                                }

                        Orchestrator.Stale stale ->
                            Orchestrator.Stale { stale | notice = message ++ " The last state stays." }

                        _ ->
                            Orchestrator.Stale { report = Nothing, readAt = readAt, notice = message }
              }
            , Cmd.none
            )

        FetchOrchestrators posix ->
            ( { model | now = posix }
            , Api.getOrchestrators (GotOrchestrators posix)
            )

        GotOrchestrators readAt (Ok answer) ->
            ( { model
                | now = readAt
                , heartbeats = Heartbeats.accept readAt answer model.heartbeats
              }
            , Cmd.none
            )

        GotOrchestrators _ (Err Api.Unauthorized) ->
            ( { model | sessionExpired = True }
            , Cmd.none
            )

        GotOrchestrators _ (Err Api.NotFound) ->
            ( { model | heartbeats = Heartbeats.notServed model.heartbeats }
            , Cmd.none
            )

        GotOrchestrators readAt (Err err) ->
            let
                message =
                    describeError "/api/orchestrators" err
                        ++ (if Heartbeats.data model.heartbeats.state == Nothing then
                                ""

                            else
                                " The last state stays."
                           )
            in
            ( { model | heartbeats = Heartbeats.fail readAt message model.heartbeats }
            , Cmd.none
            )

        Poll posix ->
            case model.session of
                Nothing ->
                    ( { model | now = posix }, Cmd.none )

                Just _ ->
                    ( { model | now = posix }
                    , Cmd.batch
                        (Api.getRuns GotRuns
                            :: Api.getOrchestrator (GotOrchestrator posix)
                            :: Api.getOrchestrators (GotOrchestrators posix)
                            :: (case model.selectedRun of
                                    Just key ->
                                        [ Api.getRun key GotRun ]

                                    Nothing ->
                                        []
                               )
                        )
                    )

        SelectRun key ->
            selectRun key model

        SelectHeldRun space key ->
            case model.session of
                Nothing ->
                    ( model, Cmd.none )

                Just session ->
                    if session.space == space then
                        selectRun key model

                    else
                        ( { model | pendingHeldRun = Just key }
                        , Api.selectSpace { csrf = session.csrf, space = space } GotSpace
                        )

        SetBy value ->
            ( { model | by = value }, Cmd.none )

        StartOrchestrator name ->
            sendOrchestratorWrite Heartbeats.Start name model

        StopOrchestrator name ->
            sendOrchestratorWrite Heartbeats.Stop name model

        BeatOrchestrator name ->
            sendOrchestratorWrite Heartbeats.Beat name model

        GotOrchestratorWrite name action result ->
            let
                updated =
                    { model | heartbeats = Heartbeats.finish name action result model.heartbeats }
            in
            case result of
                Err Api.Unauthorized ->
                    ( { updated | sessionExpired = True }, Cmd.none )

                _ ->
                    ( updated, Cmd.none )

        GotRun (Ok detail) ->
            ( { model | runDetail = Just detail, runDetailNotice = Nothing }
            , Cmd.none
            )

        GotRun (Err Api.Unauthorized) ->
            ( { model
                | sessionExpired = True
                , runDetailNotice = Just "401 from /api/runs/<run>: the session expired."
              }
            , Cmd.none
            )

        GotRun (Err err) ->
            ( { model | runDetailNotice = Just (describeError "/api/runs/<run>" err) }
            , Cmd.none
            )

        GotGraph (Ok graph) ->
            ( { model | graph = Just graph, graphNotice = Nothing }
            , Cmd.none
            )

        GotGraph (Err Api.Unauthorized) ->
            ( { model
                | sessionExpired = True
                , graph = Nothing
                , graphNotice = Just "401 from /api/runs/<run>/graph: the session expired."
              }
            , Cmd.none
            )

        GotGraph (Err err) ->
            ( { model
                | graph = Nothing
                , graphNotice = Just (describeError "/api/runs/<run>/graph" err)
              }
            , Cmd.none
            )

        OpenStepRun key ->
            ( { model | stepRunKey = Just key, stepRunNotice = Nothing }
            , Api.getStepRun key GotStepRun
            )

        GotStepRun (Ok detail) ->
            ( { model | stepRun = Just detail, stepRunNotice = Nothing }
            , Cmd.none
            )

        GotStepRun (Err Api.Unauthorized) ->
            ( { model
                | sessionExpired = True
                , stepRunNotice = Just "401 from /api/step-runs/<step-run>: the session expired."
              }
            , Cmd.none
            )

        GotStepRun (Err err) ->
            ( { model | stepRunNotice = Just (describeError "/api/step-runs/<step-run>" err) }
            , Cmd.none
            )

        Retry ->
            let
                runsCommand =
                    if model.session == Nothing || model.sessionExpired then
                        [ Api.getSession GotSession ]

                    else
                        [ Api.getRuns GotRuns
                        , Task.perform FetchOrchestrator Time.now
                        , Task.perform FetchOrchestrators Time.now
                        ]

                detailCommand =
                    case model.selectedRun of
                        Just key ->
                            if model.session == Nothing || model.sessionExpired then
                                []

                            else
                                [ Api.getRun key GotRun ]

                        Nothing ->
                            []

                graphCommand =
                    case ( model.selectedRun, model.graph ) of
                        ( Just key, Just graph ) ->
                            if graph.run == key || model.session == Nothing || model.sessionExpired then
                                []

                            else
                                [ Api.getGraph key GotGraph ]

                        ( Just key, Nothing ) ->
                            if model.session == Nothing || model.sessionExpired then
                                []

                            else
                                [ Api.getGraph key GotGraph ]

                        ( Nothing, _ ) ->
                            []

                stepRunCommand =
                    case model.stepRunKey of
                        Just key ->
                            if model.session == Nothing || model.sessionExpired then
                                []

                            else
                                [ Api.getStepRun key GotStepRun ]

                        Nothing ->
                            []
            in
            ( clearNotices model
            , Cmd.batch (runsCommand ++ detailCommand ++ graphCommand ++ stepRunCommand)
            )


{-| Send one Start, Stop or Beat now. The model takes the control only when it
is not already being posted, so one click sends one write; the card changes
only when the console answers.
-}
sendOrchestratorWrite : Heartbeats.Action -> String -> Model -> ( Model, Cmd Msg )
sendOrchestratorWrite action name model =
    case model.session of
        Nothing ->
            ( model, Cmd.none )

        Just session ->
            if Heartbeats.isSending (Heartbeats.controlFor name action model.heartbeats) then
                ( model, Cmd.none )

            else
                let
                    config =
                        { csrf = session.csrf, by = model.by }

                    toMsg =
                        GotOrchestratorWrite name action

                    command =
                        case action of
                            Heartbeats.Start ->
                                Api.startOrchestrator name config toMsg

                            Heartbeats.Stop ->
                                Api.stopOrchestrator name config toMsg

                            Heartbeats.Beat ->
                                Api.beatOrchestrator name config toMsg
                in
                ( { model | heartbeats = Heartbeats.begin name action model.heartbeats }
                , command
                )


{-| Select a run in the runs view and fetch what the detail needs. A graph the
page already holds for the run is kept.
-}
selectRun : String -> Model -> ( Model, Cmd Msg )
selectRun key model =
    if model.selectedRun == Just key then
        ( model, Cmd.none )

    else
        let
            cached =
                Maybe.map .run model.graph == Just key
        in
        ( { model
            | selectedRun = Just key
            , runDetail = Nothing
            , runDetailNotice = Nothing
            , graph = if cached then model.graph else Nothing
            , graphNotice = Nothing
            , stepRun = Nothing
            , stepRunKey = Nothing
            , stepRunNotice = Nothing
          }
        , Cmd.batch
            (Api.getRun key GotRun
                :: (if cached then
                        []

                    else
                        [ Api.getGraph key GotGraph ]
                   )
            )
        )


clearNotices : Model -> Model
clearNotices model =
    { model
        | sessionNotice = Nothing
        , runsNotice = Nothing
        , selectionNotice = Nothing
        , runDetailNotice = Nothing
        , graphNotice = Nothing
        , stepRunNotice = Nothing
    }


describeError : String -> Api.Error -> String
describeError route err =
    case err of
        Api.Unauthorized ->
            "401 from " ++ route ++ ": the session expired."

        Api.NotFound ->
            "404 from " ++ route ++ "."

        Api.BadStatus code ->
            "HTTP " ++ String.fromInt code ++ " from " ++ route ++ "."

        Api.BadBody message ->
            "The answer of " ++ route ++ " did not decode: " ++ message

        Api.Network ->
            route ++ " is unreachable."


{-| What to say after a failed run read. Earlier runs stay below only when the
page holds earlier runs; on a first read that fails, none could be loaded.
-}
runsLeft : Model -> String
runsLeft model =
    if List.isEmpty model.runs then
        "No run could be loaded."

    else
        "The last runs stay below."


subscriptions : Model -> Sub Msg
subscriptions model =
    if model.sessionExpired then
        Sub.none

    else
        case model.session of
            Just session ->
                Time.every (toFloat (max 1 session.poll) * 1000) Poll

            Nothing ->
                Sub.none



-- VIEW


view : Model -> Html Msg
view model =
    div [ A.class "mnemo-shell" ]
        [ Html.node "style" [] [ text (Tokens.stylesheet model.theme) ]
        , viewHeader model
        , div [ A.class "mnemo-main" ]
            [ viewSpaces model
            , viewRuns model
            , viewDetail model
            ]
        ]


viewHeader : Model -> Html Msg
viewHeader model =
    div [ A.class "mnemo-header" ]
        ([ span [ A.class "mnemo-title" ] [ text "Mnemo" ]
         , span [ A.class "muted" ]
            [ text
                (case model.session of
                    Just session ->
                        "space " ++ session.space

                    Nothing ->
                        "no session"
                )
            ]
         ]
            ++ (case model.session of
                    Just _ ->
                        [ span [ A.class "muted", A.id "orchestrator-state" ]
                            [ text (" · " ++ Orchestrator.stateText model.orchestrator) ]
                        ]

                    Nothing ->
                        []
               )
            ++ (case Heartbeats.summary model.heartbeats.state of
                    Just line ->
                        [ span [ A.class "muted", A.id "heartbeats-summary" ]
                            [ text (" · " ++ line ++ " orchestrators") ]
                        ]

                    Nothing ->
                        []
               )
            ++ (if model.sessionExpired then
                    [ notice "mnemo-notice-error" "The session expired. Reopen the one-time URL the console printed to start a new one." ]

                else
                    []
               )
            ++ List.filterMap identity
                [ Maybe.map (notice "mnemo-notice-error") model.sessionNotice
                , Maybe.map (notice "mnemo-notice") model.selectionNotice
                ]
        )


viewSpaces : Model -> Html Msg
viewSpaces model =
    div [ A.class "mnemo-spaces" ]
        [ UI.panel "Spaces"
            [ case model.session of
                Nothing ->
                    UI.emptyState "No space: the page has no session."

                Just session ->
                    div [ A.class "mnemo-space-list" ]
                        (List.map
                            (\name ->
                                UI.navItem
                                    { label = name
                                    , selected = name == session.space
                                    , onPress = SelectSpace name
                                    }
                            )
                            session.spaces
                        )
            ]
        ]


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
                [ UI.field "A note for this space." (UI.textInput
                        { value = noteValue
                        , placeholder = "A note for the space."
                        , onInput = noteOnInput
                         }
                    )
                , UI.field "Tags" (UI.textInput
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
            , Maybe.map (notice "mnemo-notice") model.noteNotice
                |> Maybe.withDefault (text "")
            ]


viewRuns : Model -> Html Msg
viewRuns model =
    div [ A.class "mnemo-runs" ] <|
        viewNote model
            :: viewOrchestrator model
            :: viewHeartbeats model
            :: (Maybe.map (notice "mnemo-notice") model.runsNotice
                    |> Maybe.withDefault (text "")
               )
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
                    List.map (viewGroup model.selectedRun (runListWords model)) (Grouping.groupRuns model.runs)
               )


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
                        (notice "mnemo-notice" stale.notice)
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
                ((Maybe.withDefault "workflow unknown" workflow)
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
            (notice "mnemo-notice" stale.notice :: staleLine (Just stale.readAt))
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
                , onInput = SetBy
                }
            )
        , viewOrigin model
        ]


{-| The origin the writes go to: the console that serves this page. It is
passed to the entry as a flag, so the view never asks for an origin and cannot
write anywhere else. -}
viewOrigin : Model -> Html Msg
viewOrigin model =
    if String.isEmpty model.origin then
        text ""

    else
        div [ A.class "mnemo-run-meta", A.id "heartbeats-origin" ]
            [ text ("Writes go to the console at " ++ model.origin) ]


viewOrchestratorCards : Model -> Decode.Orchestrators -> List (Html Msg)
viewOrchestratorCards model answer =
    if List.isEmpty answer.cards then
        [ UI.emptyState "No orchestrator is configured." ]

    else
        List.map (viewHeartbeatCard model) answer.cards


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
        , td [] [ text held.since ]
        , td [] [ text held.what ]
        ]


viewHeartbeatCard : Model -> Decode.Card -> Html Msg
viewHeartbeatCard model card =
    div
        [ A.class "mnemo-heartbeat-card"
        , A.tabindex 0
        , A.attribute "role" "group"
        , A.attribute "aria-label"
            ("Orchestrator " ++ card.name ++ ", " ++ Heartbeats.liveText card ++ ", space " ++ card.space)
        ]
        ([ div [ A.class "mnemo-run-head" ]
            [ span [ A.class "mnemo-run-title" ] [ text card.name ]
            , UI.badge (Heartbeats.statusTone card) (Heartbeats.liveText card)
            ]
         , div [ A.class "mnemo-run-meta" ]
            [ text ("space " ++ card.space ++ " · directory " ++ card.directory) ]
         , div [ A.class "mnemo-run-meta" ]
            [ text
                ("workflows: "
                    ++ (if List.isEmpty card.workflows then
                            "none"

                        else
                            String.join ", " card.workflows
                       )
                )
            ]
         , div [ A.class "mnemo-run-meta" ]
            [ text ("pid " ++ Maybe.withDefault "—" (Maybe.map String.fromInt card.pid) ++ " · host " ++ Maybe.withDefault "—" card.host) ]
         , div [ A.class "mnemo-orchestrator-heartbeat" ]
            [ text (Heartbeats.heartbeatText model.now card) ]
         , div [ A.class "mnemo-run-meta" ] [ text (Heartbeats.countsText card) ]
         , div [ A.class "mnemo-run-meta" ]
            [ text
                ("Causes: "
                    ++ (if List.isEmpty card.causes then
                            "none"

                        else
                            String.join ", " card.causes
                       )
                )
            ]
         , div [ A.class "mnemo-run-meta" ]
            [ text
                ("Restarts: "
                    ++ Maybe.withDefault "—" (Maybe.map String.fromInt card.restarts)
                    ++ " · last exit: "
                    ++ Maybe.withDefault "—" card.lastExit
                )
            ]
         ]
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
    if not (Heartbeats.canOffer card action) then
        Nothing

    else
        let
            control =
                Heartbeats.controlFor card.name action model.heartbeats

            sending =
                Heartbeats.isSending control

            onPress =
                case action of
                    Heartbeats.Start ->
                        StartOrchestrator card.name

                    Heartbeats.Stop ->
                        StopOrchestrator card.name

                    Heartbeats.Beat ->
                        BeatOrchestrator card.name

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


viewGroup : Maybe String -> List Decode.OrchestratorRun -> Grouping.WorkflowGroup -> Html Msg
viewGroup selectedRun words group =
    div [ A.class "mnemo-group" ]
        [ div [ A.class "mnemo-group-title" ] [ text group.workflow ]
        , div [] (List.map (\run -> viewRun selectedRun (Orchestrator.wordFor words run.key) run) group.runs)
        ]


viewRun : Maybe String -> Maybe Decode.OrchestratorRun -> Run -> Html Msg
viewRun selectedRun word run =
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
        , A.attribute "aria-pressed" (if selectedRun == Just run.key then "true" else "false")
        , Ev.onClick (SelectRun run.key)
        ]
        [ div [ A.class "mnemo-run-head" ]
            [ span [ A.class "mnemo-run-title", A.title run.key ] [ text run.key ]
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
            [ text ("started " ++ run.started)
            , text " · "
            , text ("ended " ++ Maybe.withDefault "—" run.ended)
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


viewDetail : Model -> Html Msg
viewDetail model =
    div [ A.class "mnemo-detail" ] <|
        [ Maybe.map (notice "mnemo-notice") model.runDetailNotice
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
        Just message ->
            notice "mnemo-notice-error" message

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
        , div [ A.class "mnemo-graph-scroll" ]
            [ viewSvg model graph result positionById statusById stepRunByStep ]
        , viewLegend model.theme
        , viewStepRun model
        ]


viewSvg : Model -> Graph -> Layout.Layout -> Dict.Dict String Layout.NodePosition -> Dict.Dict String String -> Dict.Dict String (Maybe Decode.StepRun) -> Html Msg
viewSvg model graph result positionById statusById stepRunByStep =
    let
        tokens =
            Tokens.tokens model.theme
    in
    Svg.svg
        [ SA.width (String.fromInt result.width)
        , SA.height (String.fromInt result.height)
        , SA.viewBox ("0 0 " ++ String.fromInt result.width ++ " " ++ String.fromInt result.height)
        , SA.class "mnemo-graph"
        , A.attribute "role" "img"
        , A.attribute "aria-label" ("Graph of " ++ graph.workflow)
        ]
        (List.map (viewEdge tokens positionById) graph.edges
            ++ List.map (viewNode tokens statusById stepRunByStep) result.nodes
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
    in
    div [ A.class "mnemo-legend" ]
        (List.map
            (\status ->
                div [ A.class "mnemo-legend-item" ]
                    [ span
                        [ A.class "mnemo-swatch"
                        , A.style "background" (toneColor tokens (Status.tone status))
                        ]
                        []
                    , span [] [ text (Status.label status) ]
                    ]
            )
            [ "passed", "failed", "running", "waiting", "pending", "skipped" ]
            ++ [ div [ A.class "mnemo-legend-item" ]
                    [ span [ A.class "mnemo-swatch mnemo-swatch-implied" ] []
                    , span [] [ text "implied dependency" ]
                    ]
               ]
        )


viewStepRun : Model -> Html Msg
viewStepRun model =
    case model.stepRunNotice of
        Just message ->
            notice "mnemo-notice-error" message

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


isFinalStatus : String -> Bool
isFinalStatus status =
    status == "passed" || status == "cancelled"


statusBadge : String -> Html Msg
statusBadge status =
    UI.badge (Status.toneKey (Status.tone status)) (Status.label status)


notice : String -> String -> Html Msg
notice level message =
    div [ A.class level ]
        [ span [] [ text message ]
        , UI.btn { label = "Retry", enabled = True, onPress = Retry }
        ]
