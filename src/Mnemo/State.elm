module Mnemo.State exposing
    ( Model
    , Msg(..)
    , init
    , initialModel
    , subscriptions
    , update
    )

{-| The Mnemo page state: the model, the messages it handles, and the update
function that moves it. The views (list and graph) import this module for the
model and messages, so App.elm does not sit in an import cycle with them.
-}

import Mnemo.Api as Api
import Mnemo.Decode as Decode exposing (Graph, Orchestrator, Run, RunDetail, Session, StepRunDetail)
import Mnemo.Orchestrator as Orchestrator
import Studio.DesignSystem.Tokens exposing (Theme(..))
import Task
import Time



-- MODEL


type alias Model =
    { theme : Theme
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
    , runFilter : String
    , now : Time.Posix
    , orchestrator : Orchestrator.State
    }


initialModel : Model
initialModel =
    { theme = Light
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
    , runFilter = "all"
    , now = Time.millisToPosix 0
    , orchestrator = Orchestrator.Loading
    }



-- MESSAGES


type Msg
    = GotSession (Result Api.Error Session)
    | GotSpace (Result Api.Error Session)
    | SelectSpace String
    | GotRuns (Result Api.Error Api.RunList)
    | GotOrchestrator Time.Posix (Result Api.Error Orchestrator)
    | FetchOrchestrator Time.Posix
    | Poll Time.Posix
    | SelectRun String
    | GotRun (Result Api.Error RunDetail)
    | GotGraph (Result Api.Error Graph)
    | OpenStepRun String
    | GotStepRun (Result Api.Error StepRunDetail)
    | CopyKey String
    | SelectFilter String
    | Retry
    | SelectNote String (List String)
    | GotSaveNote (Result Api.Error Decode.SavedNote)



-- INIT / UPDATE


init : () -> ( Model, Cmd Msg )
init _ =
    ( initialModel, Api.getSession GotSession )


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
            , Cmd.batch [ Api.getRuns GotRuns, Task.perform FetchOrchestrator Time.now ]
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
            ( { model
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
              }
            , Cmd.batch [ Api.getRuns GotRuns, Task.perform FetchOrchestrator Time.now ]
            )

        GotSpace (Err Api.Unauthorized) ->
            ( { model
                | sessionExpired = True
                , selectionNotice = Just "The session expired; the space did not change."
              }
            , Cmd.none
            )

        GotSpace (Err err) ->
            ( { model | selectionNotice = Just (describeError "/api/session/space" err) }
            , Cmd.none
            )

        {- The note and its tags for the selected space. The note says nothing
           about the space's runs or a decision; it carries only what a person
           wrote. With no session the note is cleared and nothing is sent.
        -}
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

        Poll posix ->
            case model.session of
                Nothing ->
                    ( { model | now = posix }, Cmd.none )

                Just _ ->
                    ( { model | now = posix }
                    , Cmd.batch
                        (Api.getRuns GotRuns
                            :: Api.getOrchestrator (GotOrchestrator posix)
                            :: (case model.selectedRun of
                                    Just key ->
                                        [ Api.getRun key GotRun ]

                                    Nothing ->
                                        []
                               )
                        )
                    )

        SelectRun key ->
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
                    , graph =
                        if cached then
                            model.graph

                        else
                            Nothing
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

        CopyKey key ->
            ( model, Api.copyString key )

        SelectFilter key ->
            ( { model | runFilter = key }, Cmd.none )

        Retry ->
            let
                runsCommand =
                    if model.session == Nothing || model.sessionExpired then
                        [ Api.getSession GotSession ]

                    else
                        [ Api.getRuns GotRuns, Task.perform FetchOrchestrator Time.now ]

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
