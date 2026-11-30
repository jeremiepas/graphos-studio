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
import Html exposing (Html, button, code, div, span, text)
import Html.Attributes as A
import Html.Events as Ev
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.Decode as Decode exposing (Graph, Orchestrator, Run, RunDetail, Session, StepRunDetail)
import Mnemo.Format as Format
import Mnemo.Grouping as Grouping
import Mnemo.Layout as Layout
import Mnemo.NewProposal as NewProposal
import Mnemo.Orchestrator as Orchestrator
import Mnemo.Status as Status
import Mnemo.Thread as Thread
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
    , proposal : NewProposal.State
    , thread : Thread.State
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
    , now = Time.millisToPosix 0
    , orchestrator = Orchestrator.Loading
    , proposal = NewProposal.initial
    , thread = Thread.initial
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
    | Retry
    | SelectNote String (List String)
    | GotSaveNote (Result Api.Error Decode.SavedNote)
    | GotWorkflows (Result Api.Error (List Decode.WorkflowEntry))
    | SetPrompt String
    | PickWorkflow String
    | SetParam String String
    | SetBy String
    | StartRun
    | GotStart (Result Api.Error Api.StartOutcome)
    | GotInbox (Result Api.Error (List Decode.Decision))
    | GotThreadStepRun String (Result Api.Error Decode.StepRunDetail)
    | SetAnswer String String String
    | Answer String
    | Approve String
    | GotAnswer String (Result Api.Error Api.WriteResult)
    | GotApprove String (Result Api.Error Api.WriteResult)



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
            , Cmd.batch
                [ Api.getRuns GotRuns
                , Api.getWorkflows GotWorkflows
                , Api.getInbox GotInbox
                , Task.perform FetchOrchestrator Time.now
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
                , proposal = NewProposal.initial
                , thread = Thread.initial
              }
            , Cmd.batch
                [ Api.getRuns GotRuns
                , Api.getWorkflows GotWorkflows
                , Api.getInbox GotInbox
                , Task.perform FetchOrchestrator Time.now
                ]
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

        GotWorkflows (Ok entries) ->
            ( { model
                | proposal =
                    let
                        proposal =
                            model.proposal
                    in
                    { proposal
                        | workflows = entries
                        , loaded = True
                        , notServed = False
                        , notice = Nothing
                        , chosen =
                            case proposal.chosen of
                                Nothing ->
                                    Nothing

                                Just name ->
                                    if List.any (\entry -> entry.workflow == name) entries then
                                        Just name

                                    else
                                        Nothing
                    }
              }
            , Cmd.none
            )

        GotWorkflows (Err Api.NotFound) ->
            let
                proposal =
                    model.proposal
            in
            ( { model
                | proposal =
                    { proposal | workflows = [], loaded = False, notServed = True, notice = Nothing, chosen = Nothing }
              }
            , Cmd.none
            )

        GotWorkflows (Err Api.Unauthorized) ->
            let
                proposal =
                    model.proposal
            in
            ( { model
                | sessionExpired = True
                , proposal = { proposal | notice = Just "401 from /api/workflows: the session expired." }
              }
            , Cmd.none
            )

        GotWorkflows (Err err) ->
            let
                proposal =
                    model.proposal
            in
            ( { model
                | proposal =
                    { proposal
                        | notice =
                            Just
                                (describeError "/api/workflows" err
                                    ++ (if List.isEmpty proposal.workflows then
                                            ""

                                        else
                                            " The last workflows stay."
                                       )
                                )
                    }
              }
            , Cmd.none
            )

        SetPrompt value ->
            ( { model | proposal = updatePrompt value model.proposal }, Cmd.none )

        PickWorkflow name ->
            let
                proposal =
                    model.proposal
            in
            ( { model
                | proposal =
                    case chosenEntryFor (Just name) proposal.workflows of
                        Just entry ->
                            if entry.available then
                                { proposal
                                    | chosen = Just name
                                    , params = NewProposal.fieldsFor { params = entry.params, prompt = proposal.prompt }
                                    , start = NewProposal.Idle
                                }

                            else
                                proposal

                        Nothing ->
                            proposal
              }
            , Cmd.none
            )

        SetParam name value ->
            let
                proposal =
                    model.proposal
            in
            ( { model | proposal = { proposal | params = Dict.insert name value proposal.params } }
            , Cmd.none
            )

        SetBy value ->
            let
                proposal =
                    model.proposal
            in
            ( { model | proposal = { proposal | by = value } }
            , Cmd.none
            )

        StartRun ->
            let
                proposal =
                    model.proposal
            in
            case ( model.session, proposal.chosen ) of
                ( Just session, Just workflow ) ->
                    if NewProposal.startReady proposal then
                        ( { model | proposal = { proposal | start = NewProposal.Sending } }
                        , Api.startRun
                            { csrf = session.csrf
                            , workflow = workflow
                            , params = NewProposal.startParams proposal
                            , by = proposal.by
                            }
                            GotStart
                        )

                    else
                        ( model, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        GotStart (Ok (Api.Accepted answer)) ->
            let
                proposal =
                    model.proposal

                thread =
                    model.thread
            in
            ( { model
                | proposal = { proposal | start = NewProposal.Accepted answer }
                , selectedRun = Just answer.run.key
                , runDetail = Just { run = answer.run, steps = answer.steps }
                , runDetailNotice = Nothing
                , graph = Nothing
                , graphNotice = Nothing
                , thread = { thread | notice = Nothing, stepRuns = Dict.empty }
              }
            , Cmd.batch
                [ Api.getGraph answer.run.key GotGraph
                , threadStepRunsCommand { model | thread = { thread | stepRuns = Dict.empty } } answer.steps
                ]
            )

        GotStart (Ok (Api.Refused refusal)) ->
            let
                proposal =
                    model.proposal
            in
            ( { model | proposal = { proposal | start = NewProposal.Refused refusal } }
            , Cmd.none
            )

        GotStart (Err Api.Unauthorized) ->
            let
                proposal =
                    model.proposal
            in
            ( { model
                | sessionExpired = True
                , proposal = { proposal | start = NewProposal.Failed "401 from /api/runs: the session expired." }
              }
            , Cmd.none
            )

        GotStart (Err err) ->
            let
                proposal =
                    model.proposal
            in
            ( { model | proposal = { proposal | start = NewProposal.Failed (describeError "/api/runs" err) } }
            , Cmd.none
            )

        GotInbox (Ok items) ->
            let
                thread =
                    model.thread
            in
            ( { model | thread = { thread | inbox = items, notice = Nothing } }
            , Cmd.none
            )

        GotInbox (Err Api.Unauthorized) ->
            let
                thread =
                    model.thread
            in
            ( { model
                | sessionExpired = True
                , thread = { thread | notice = Just "401 from /api/inbox: the session expired." }
              }
            , Cmd.none
            )

        GotInbox (Err Api.NotFound) ->
            let
                thread =
                    model.thread
            in
            ( { model
                | thread =
                    { thread
                        | notice = Just "This console does not serve the questions and gates of a run (GET /api/inbox)."
                    }
              }
            , Cmd.none
            )

        GotInbox (Err err) ->
            let
                thread =
                    model.thread
            in
            ( { model
                | thread =
                    { thread
                        | notice =
                            Just
                                (describeError "/api/inbox" err
                                    ++ (if List.isEmpty thread.inbox then
                                            ""

                                        else
                                            " The last decisions stay."
                                       )
                                )
                    }
              }
            , Cmd.none
            )

        GotThreadStepRun _ (Ok detail) ->
            let
                thread =
                    model.thread
            in
            ( { model | thread = { thread | stepRuns = Dict.insert detail.key detail thread.stepRuns } }
            , Cmd.none
            )

        GotThreadStepRun _ (Err _) ->
            ( model, Cmd.none )

        SetAnswer stepRun name value ->
            ( { model | thread = Thread.setDraft stepRun name value model.thread }
            , Cmd.none
            )

        Answer stepRun ->
            case ( model.session, Thread.decisionFor stepRun model.thread.inbox ) of
                ( Just session, Just decision ) ->
                    let
                        fields =
                            Thread.answerFields decision

                        draft =
                            Thread.draftFor stepRun model.thread
                    in
                    if canWrite model fields draft then
                        ( { model | thread = Thread.setWrite stepRun Thread.WriteSending model.thread }
                        , Api.answerQuestion
                            { csrf = session.csrf
                            , stepRun = decision.stepRun
                            , answer = Thread.answerPairs fields draft
                            , by = model.proposal.by
                            }
                            (GotAnswer stepRun)
                        )

                    else
                        ( model, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        Approve stepRun ->
            case ( model.session, Thread.decisionFor stepRun model.thread.inbox ) of
                ( Just session, Just decision ) ->
                    if decision.kind == Decode.Approval && not (String.isEmpty model.proposal.by) then
                        ( { model | thread = Thread.setWrite stepRun Thread.WriteSending model.thread }
                        , Api.approveGate
                            { csrf = session.csrf
                            , stepRun = decision.stepRun
                            , by = model.proposal.by
                            }
                            (GotApprove stepRun)
                        )

                    else
                        ( model, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        GotAnswer stepRun (Ok write) ->
            ( { model | thread = Thread.setWrite stepRun (writeOutcome write) model.thread }
            , Cmd.none
            )

        GotAnswer stepRun (Err Api.Unauthorized) ->
            ( { model
                | sessionExpired = True
                , thread =
                    Thread.setWrite stepRun
                        (Thread.WriteFailed "401 from /inbox/<step-run>/answer: the session expired.")
                        model.thread
              }
            , Cmd.none
            )

        GotAnswer stepRun (Err err) ->
            ( { model
                | thread =
                    Thread.setWrite stepRun
                        (Thread.WriteFailed (describeError "/inbox/<step-run>/answer" err))
                        model.thread
              }
            , Cmd.none
            )

        GotApprove stepRun (Ok write) ->
            ( { model | thread = Thread.setWrite stepRun (writeOutcome write) model.thread }
            , Cmd.none
            )

        GotApprove stepRun (Err Api.Unauthorized) ->
            ( { model
                | sessionExpired = True
                , thread =
                    Thread.setWrite stepRun
                        (Thread.WriteFailed "401 from /inbox/<step-run>/approve: the session expired.")
                        model.thread
              }
            , Cmd.none
            )

        GotApprove stepRun (Err err) ->
            ( { model
                | thread =
                    Thread.setWrite stepRun
                        (Thread.WriteFailed (describeError "/inbox/<step-run>/approve" err))
                        model.thread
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
                            :: Api.getWorkflows GotWorkflows
                            :: Api.getInbox GotInbox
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

                    thread =
                        model.thread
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
                    , thread = { thread | stepRuns = Dict.empty, notice = Nothing }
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
            , threadStepRunsCommand model detail.steps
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
                        [ Api.getRuns GotRuns, Api.getWorkflows GotWorkflows, Api.getInbox GotInbox, Task.perform FetchOrchestrator Time.now ]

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


{-| The prompt is the one field every picker field derives from: `change` is
suggested from it, `idea` or `topic` takes it whole. Editing the prompt again
refills those three and leaves every other parameter to the person.
-}
updatePrompt : String -> NewProposal.State -> NewProposal.State
updatePrompt value proposal =
    { proposal
        | prompt = value
        , params =
            case chosenEntryFor proposal.chosen proposal.workflows of
                Just entry ->
                    let
                        derived =
                            NewProposal.fieldsFor { params = entry.params, prompt = value }

                        refill name filled params =
                            if name == "change" || name == "idea" || name == "topic" then
                                Dict.insert name filled params

                            else
                                params
                    in
                    Dict.foldl refill proposal.params derived

                Nothing ->
                    proposal.params
    }


chosenEntryFor : Maybe String -> List Decode.WorkflowEntry -> Maybe Decode.WorkflowEntry
chosenEntryFor chosen workflows =
    chosen
        |> Maybe.andThen
            (\name -> List.filter (\entry -> entry.workflow == name) workflows |> List.head)


{-| Read the step runs the thread has not read yet, so a step output that names
the brainstorm or the proposal can be shown. Only the selected run's steps are
read, and a read already made is not repeated at the next poll. -}
threadStepRunsCommand : Model -> List Decode.Step -> Cmd Msg
threadStepRunsCommand model steps =
    let
        keys =
            List.foldl
                (\step found ->
                    List.foldl
                        (\stepRun seen ->
                            if List.member stepRun.key seen then
                                seen

                            else
                                seen ++ [ stepRun.key ]
                        )
                        found
                        step.stepRuns
                )
                []
                steps

        missing =
            List.filter (\key -> not (Dict.member key model.thread.stepRuns)) keys
    in
    Cmd.batch (List.map (\key -> Api.getStepRun key (GotThreadStepRun key)) missing)


{-| An answer control sends only a whole answer signed with a name; one click
sends one write, so a control in flight cannot send again.
-}
canWrite : Model -> List Decode.AnswerField -> Dict.Dict String String -> Bool
canWrite model fields draft =
    not (String.isEmpty model.proposal.by) && Thread.fieldsReady fields draft


{-| The state of a write after the console answered: done only on `200`, a
decision that won on `409`, and the console's message otherwise.
-}
writeOutcome : Api.WriteResult -> Thread.WriteState
writeOutcome write =
    if write.status == 200 then
        Thread.WriteDone write

    else if write.status == 409 then
        Thread.WriteRefused write

    else
        Thread.WriteFailed (writeMessage write)


writeMessage : Api.WriteResult -> String
writeMessage write =
    if String.isEmpty write.message then
        "The console answered HTTP " ++ String.fromInt write.status ++ " without a message."

    else
        write.message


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
    UI.field "Your name" (UI.textInput
        { value = proposal.by
        , placeholder = "ana"
        , onInput = SetBy
        }
    )


viewProposalForm : NewProposal.State -> List (Html Msg)
viewProposalForm proposal =
    [ UI.field "The prompt" (UI.textInput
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
    UI.field (name ++ " *") (UI.textInput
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


noticeText : String -> String -> Html Msg
noticeText level message =
    div [ A.class level ] [ span [] [ text message ] ]


viewRuns : Model -> Html Msg
viewRuns model =
    div [ A.class "mnemo-runs" ] <|
        viewNote model
            :: viewOrchestrator model
            :: viewNewProposal model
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
                div []
                    [ viewSelectedRun model
                    , viewThread model
                    ]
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


{-| The conversation of the selected run (design decisions 4 and 5): its steps
in workflow order with their status, a text for the step that waits on a
person, the question or gate of that step, and the brainstorm and proposal
texts a step output names. The texts are read-only; the page never edits one.
-}
viewThread : Model -> Html Msg
viewThread model =
    div [ A.class "mnemo-thread" ]
        [ div [ A.class "mnemo-detail-title" ] [ text "Conversation" ]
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
                        [ div [ A.class "mnemo-thread-ask" ]
                            [ div [ A.class "mnemo-run-meta" ] [ text (Thread.decisionKindText decision.kind) ]
                            , div [ A.class "mnemo-thread-ask-text" ] [ text decision.prompt ]
                            , viewDecision model decision
                            ]
                        ]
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
            [ div [ A.class "mnemo-thread-action" ]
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
        (div [ A.class "mnemo-run-title" ]
            [ text
                (case item of
                    Nothing ->
                        label

                    Just found ->
                        label ++ " · " ++ found.path
                )
            ]
        )
            :: (case item of
                    Nothing ->
                        [ div [ A.class "muted" ] [ text missing ] ]

                    Just found ->
                        [ div [ A.class "mnemo-thread-body" ] [ text found.body ] ]
               )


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
