module Mnemo.State exposing
    ( Model
    , Msg(..)
    , Notice
    , TraceState(..)
    , canWrite
    , chatPolling
    , chosenEntryFor
    , graphViewportId
    , init
    , initialModel
    , nodeElementId
    , rerunAvailability
    , runRowId
    , shownStepRunKey
    , subscriptions
    , update
    )

{-| The Mnemo page state: the model, the messages it handles, and the update
function that moves it. The views (list and graph) import this module for the
model and messages, so App.elm does not sit in an import cycle with them.
-}

import Browser.Dom
import Browser.Events
import Dict
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.ApprovalData as ApprovalData
import Mnemo.Approvals as Approvals
import Mnemo.Backlog as Backlog
import Mnemo.BacklogData as BacklogData
import Mnemo.Chat as Chat exposing (Chat)
import Mnemo.Config as Config
import Mnemo.Decode as Decode exposing (Graph, Orchestrator, Run, RunDetail, Session, StepRunDetail)
import Mnemo.Deliveries as Deliveries
import Mnemo.Heartbeats as Heartbeats
import Mnemo.IssueData as IssueData
import Mnemo.IssueProposals as IssueProposals
import Mnemo.Layout as Layout
import Mnemo.LibraryData as LibraryData
import Mnemo.LibraryProposals as LibraryProposals
import Mnemo.NewProposal as NewProposal
import Mnemo.NodeActions as NodeActions
import Mnemo.Orchestrator as Orchestrator
import Mnemo.Proposal as Proposal
import Mnemo.RunControl as RunControl
import Mnemo.SpaceChat as SpaceChat
import Mnemo.Spaces as Spaces
import Mnemo.Thread as Thread
import Mnemo.TraceHealth as TraceHealth
import Set exposing (Set)
import Studio.DesignSystem.Tokens as Tokens exposing (Theme(..))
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
    , sessionNotice : Maybe Notice
    , sessionExpired : Bool
    , runs : List Run
    , runsNotice : Maybe Notice
    , runsLoading : Bool
    , runsLoaded : Bool
    , selectionNotice : Maybe Notice
    , selectedRun : Maybe String
    , runDetail : Maybe RunDetail
    , runDetailNotice : Maybe Notice
    , graph : Maybe Graph
    , graphNotice : Maybe Notice
    , stepRun : Maybe StepRunDetail
    , selectedStep : Maybe String
    , pickedStepRun : Maybe String
    , stepRunNotice : Maybe Notice
    , railOpen : Maybe NodeActions.Action
    , stopReason : String
    , decidedSteps : Set String
    , debugOf : Maybe String
    , trace : TraceState
    , chat : Maybe Chat
    , runFilter : String
    , listView : String
    , deliveryFilter : String
    , now : Time.Posix
    , orchestrator : Orchestrator.State
    , runProposal : Proposal.State
    , noticeDetailsOpen : List String
    , dismissed : List ( String, String )
    , graphViewport : Maybe Layout.Viewport
    , graphSize : Maybe Layout.Size
    , graphDrag : Maybe ( Float, Float )
    , proposal : NewProposal.State
    , thread : Thread.State
    , heartbeats : Heartbeats.Model
    , deliveries : Deliveries.Model
    , approvals : Approvals.Model
    , backlog : Backlog.Model
    , config : Config.Model
    , traceHealth : TraceHealth.Load
    , spaces : Spaces.State
    , by : String
    , pendingHeldRun : Maybe String
    , runControl : RunControl.State
    , spaceChat : SpaceChat.Model
    , issues : IssueProposals.Model
    , libraries : LibraryProposals.Model
    , pendingOpen : Maybe PendingOpen
    }


{-| What the chat asked the page to open: a run, then one of its steps with a
note typed in the retry form. It waits for the run's detail and is dropped once
applied, so the chat never sends anything itself.
-}
type alias PendingOpen =
    { run : String
    , step : Maybe String
    , note : Maybe String
    }


{-| A failed or partial read shown as a dismissible banner: the level picks the
tone (info, warning or error), the title names the route and the failure kind,
and the full error text is folded under the Details toggle. `(route, detail)`
pairs live in `Model.dismissed`, so a banner only carries what to show.
-}
type alias Notice =
    { level : String
    , route : String
    , title : String
    , detail : String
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
    , proposal = NewProposal.initial
    , thread = Thread.initial
    , heartbeats = Heartbeats.empty
    , runProposal = Proposal.Loading
    , deliveries = Deliveries.empty
    , approvals = Approvals.empty
    , backlog = Backlog.empty
    , config = Config.empty
    , traceHealth = TraceHealth.NotRead
    , spaces = Spaces.initial
    , by = ""
    , pendingHeldRun = Nothing
    , runControl = RunControl.initial
    , spaceChat = SpaceChat.empty
    , issues = IssueProposals.empty
    , libraries = LibraryProposals.empty
    , pendingOpen = Nothing
    , selectionNotice = Nothing
    , selectedRun = Nothing
    , runDetail = Nothing
    , runDetailNotice = Nothing
    , graph = Nothing
    , graphNotice = Nothing
    , stepRun = Nothing
    , selectedStep = Nothing
    , pickedStepRun = Nothing
    , chat = Nothing
    , stepRunNotice = Nothing
    , railOpen = Nothing
    , stopReason = ""
    , decidedSteps = Set.empty
    , debugOf = Nothing
    , trace = TraceIdle
    , runFilter = "all"
    , listView = "runs"
    , deliveryFilter = "all"
    , now = Time.millisToPosix 0
    , orchestrator = Orchestrator.Loading
    , noticeDetailsOpen = []
    , dismissed = []
    , graphViewport = Nothing
    , graphSize = Nothing
    , graphDrag = Nothing
    }



-- MESSAGES


{-| The dialog of the shown step run: not read until Debug opens, kept for the
step run it belongs to, and dropped when Debug closes.
-}
type TraceState
    = TraceIdle
    | TraceLoading String
    | TraceLoaded String Decode.Trace
    | TraceMissing String
    | TraceFailed String String


type Msg
    = GotSession (Result Api.Error Session)
    | GotSpace (Result Api.Error Session)
    | SelectSpace String
    | GotSpaces (Result Api.Error Decode.SpaceList)
    | GotRuns (Result Api.Error Api.RunList)
    | GotOrchestrator Time.Posix (Result Api.Error Orchestrator)
    | FetchOrchestrator Time.Posix
    | GotOrchestrators Time.Posix (Result Api.Error Decode.Orchestrators)
    | FetchOrchestrators Time.Posix
    | GotProposal Time.Posix (Result Api.Error Decode.Proposal)
    | FetchDeliveries Time.Posix
    | GotDeliveries Time.Posix (Result Api.Error Decode.Deliveries)
    | FetchApprovals Time.Posix
    | GotApprovals Time.Posix (Result Api.Error ApprovalData.Approvals)
    | ApproveItem String
    | GotApprovalSelect String (Result Api.Error Api.WriteOutcomeOf)
    | GotApprovalWrite String (Result Api.Error Api.WriteOutcomeOf)
    | GotApprovalRestore (Result Api.Error Session)
    | FetchBacklog Time.Posix
    | GotBacklog Time.Posix (Result Api.Error BacklogData.Backlog)
    | SetBacklogFilter String
    | SetBacklogParam String String String
    | SendBacklog Bool String
    | GotBacklogSend String Bool (Result Api.Error Api.BacklogOutcome)
    | OpenBacklogRun String
    | SelectListView String
    | ConfigMsg Config.Msg
    | ReloadTraceHealth
    | GotTraceHealth (Result Api.Error TraceHealth.Health)
    | SpaceChatMsg SpaceChat.Msg
    | IssueMsg IssueProposals.Msg
    | LibraryMsg LibraryProposals.Msg
    | ResumeAbandoned
    | SelectDeliveryFilter String
    | SelectDelivery String
    | GotDelivery String (Result Api.Error Decode.Board)
    | ApproveDelivery String String
    | GotDeliveryApproval String String (Result Api.Error Api.ApprovalOutcome)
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
    | SelectNode String
    | PickStepRun String
    | GotStepRun (Result Api.Error StepRunDetail)
    | GotTranscript String (Result Api.Error Decode.Transcript)
    | PollChat Time.Posix
    | RetryChat
    | ChatScrolled Bool
    | ChatToEnd
    | ChatScrolledTo (Result Browser.Dom.Error ())
    | CopyKey String
    | SelectFilter String
    | Retry
    | CopyDetail String
    | ToggleNoticeDetails String
    | DismissNotice String String
    | ToggleTheme
    | GotGraphSize (Result Browser.Dom.Error Browser.Dom.Element)
    | WindowResized Int Int
    | ZoomBy Float
    | PanBy Float Float
    | FitGraph
    | WheelZoom Float
    | StartDrag Float Float
    | DragTo Float Float
    | EndDrag
    | GraphKey String
    | CloseInspector
    | CloseRun
    | GraphEscape
    | Focused (Result Browser.Dom.Error ())
    | SelectNote String (List String)
    | GotSaveNote (Result Api.Error Decode.SavedNote)
    | GotWorkflows (Result Api.Error (List Decode.WorkflowEntry))
    | SetPrompt String
    | PickWorkflow String
    | SetParam String String
    | SetHeartbeatsBy String
    | StartRun
    | GotStart (Result Api.Error Api.StartOutcome)
    | GotInbox (Result Api.Error (List Decode.Decision))
    | GotThreadStepRun String (Result Api.Error Decode.StepRunDetail)
    | SetAnswer String String String
    | Answer String
    | Approve String
    | GotAnswer String (Result Api.Error Api.WriteResult)
    | GotApprove String (Result Api.Error Api.WriteResult)
    | SetRerunNote String
    | RerunStep String
    | RetryStep String
    | NegotiateStep String
    | RequeueRun
    | RailAction NodeActions.Action
    | SetStopReason String
    | ConfirmStop
    | DismissRail
    | DebugSelect String
    | GotTrace String (Result Api.Error Decode.Trace)
    | ReloadTrace
    | CloseDebug
    | GotRerun String RunControl.Target (Result Api.Error RunControl.Outcome)



-- INIT / UPDATE


{-| What `boot.js` passes: the theme stored under `graphos-studio:theme` (or
`Nothing` when storage is empty or unavailable) and the system's
`prefers-color-scheme`. Storage that cannot be read never fails the page.
-}
type alias Flags =
    { storedTheme : Maybe String
    , prefersDark : Bool
    , origin : String
    }


flagsDecoder : D.Decoder Flags
flagsDecoder =
    D.map3 Flags
        (D.oneOf [ D.field "storedTheme" (D.nullable D.string), D.succeed Nothing ])
        (D.oneOf [ D.field "prefersDark" D.bool, D.succeed False ])
        (D.oneOf [ D.field "origin" D.string, D.succeed "" ])


init : D.Value -> ( Model, Cmd Msg )
init flagsValue =
    let
        flags =
            D.decodeValue flagsDecoder flagsValue
                |> Result.withDefault { storedTheme = Nothing, prefersDark = False, origin = "" }
    in
    ( { initialModel | theme = themeFromFlags flags, origin = flags.origin }
    , Api.getSession GotSession
    )


themeFromFlags : Flags -> Theme
themeFromFlags flags =
    case flags.storedTheme of
        Just stored ->
            Tokens.themeFromString stored

        Nothing ->
            if flags.prefersDark then
                Dark

            else
                Light


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    let
        ( next, cmd ) =
            updateModel msg model

        ( applied, openCmds ) =
            if next.pendingOpen == Nothing then
                ( next, [] )

            else
                applyPendingOpen next |> Tuple.mapSecond List.singleton

        ( chat, chatCmds ) =
            if spaceOf applied /= spaceOf model then
                SpaceChat.spaceChanged (chatContext applied) applied.spaceChat
                    |> Tuple.mapSecond (\chatCmd -> [ Cmd.map SpaceChatMsg chatCmd ])

            else
                ( applied.spaceChat, [] )

        extra =
            openCmds ++ chatCmds
    in
    ( { applied | spaceChat = chat }
    , if List.isEmpty extra then
        cmd

      else
        Cmd.batch (cmd :: extra)
    )


spaceOf : Model -> Maybe String
spaceOf model =
    Maybe.map .space model.session


chatContext : Model -> SpaceChat.Context
chatContext model =
    { csrf = Maybe.map .csrf model.session
    , space = spaceOf model
    }


{-| Open what the chat asked for, once the run's detail is on the page: the
step of a retry, and the note typed in its form. The person presses Retry.
-}
applyPendingOpen : Model -> ( Model, Cmd Msg )
applyPendingOpen model =
    case model.pendingOpen of
        Nothing ->
            ( model, Cmd.none )

        Just pending ->
            if model.selectedRun == Just pending.run && Maybe.map (.run >> .key) model.runDetail == Just pending.run then
                let
                    cleared =
                        { model | pendingOpen = Nothing }

                    ( opened, cmd ) =
                        case pending.step of
                            Just step ->
                                openNode step cleared

                            Nothing ->
                                ( cleared, Cmd.none )

                    control =
                        opened.runControl
                in
                ( case pending.note of
                    Just note ->
                        { opened | runControl = { control | note = note } }

                    Nothing ->
                        opened
                , cmd
                )

            else
                ( model, Cmd.none )


{-| A proposal or a citation of the chat opens an existing view of the page:
the Runs view on a run, To approve, or the Backlog. Nothing is sent.
-}
openFromChat : { view : String, run : Maybe String, step : Maybe String, note : Maybe String } -> Model -> ( Model, Cmd Msg )
openFromChat target model =
    let
        ( shown, shownCmd ) =
            update (SelectListView target.view) model
    in
    if shown.listView /= target.view then
        ( shown, shownCmd )

    else
        case target.run of
            Just run ->
                let
                    ( selected, selectCmd ) =
                        update (SelectRun run) { shown | pendingOpen = Just { run = run, step = target.step, note = target.note } }
                in
                ( selected, Cmd.batch [ shownCmd, selectCmd ] )

            Nothing ->
                ( shown, shownCmd )


updateModel : Msg -> Model -> ( Model, Cmd Msg )
updateModel msg model =
    case msg of
        SpaceChatMsg (SpaceChat.OpenCitation citation) ->
            case SpaceChat.citationTarget citation of
                Just target ->
                    openFromChat { view = "runs", run = Just target.run, step = target.step, note = Nothing } model

                Nothing ->
                    ( model, Cmd.none )

        SpaceChatMsg (SpaceChat.OpenProposal proposal) ->
            openFromChat (SpaceChat.proposalTarget proposal) model

        LibraryMsg libraryMsg ->
            let
                ( libraries, cmd ) =
                    LibraryProposals.update { csrf = Maybe.map .csrf model.session, by = model.proposal.by } libraryMsg model.libraries

                decided =
                    case libraryMsg of
                        LibraryProposals.GotOutcome _ (Ok (LibraryData.Decided _)) ->
                            True

                        LibraryProposals.GotOutcome _ (Ok (LibraryData.AlreadyDecided _ _)) ->
                            True

                        LibraryProposals.GotOutcome _ (Ok (LibraryData.StartFailed _ _)) ->
                            True

                        _ ->
                            False

                expired =
                    case libraryMsg of
                        LibraryProposals.GotOutcome _ (Err Api.Unauthorized) ->
                            True

                        LibraryProposals.GotListing (Err Api.Unauthorized) ->
                            True

                        _ ->
                            False
            in
            ( { model | libraries = libraries, sessionExpired = model.sessionExpired || expired }
            , Cmd.batch
                [ Cmd.map LibraryMsg cmd
                , if decided then
                    Cmd.batch [ Task.perform FetchApprovals Time.now, Task.perform FetchBacklog Time.now ]

                  else
                    Cmd.none
                ]
            )

        ResumeAbandoned ->
            sendControl RunControl.ResumeRun "" model

        IssueMsg issueMsg ->
            let
                ( issues, cmd ) =
                    IssueProposals.update { csrf = Maybe.map .csrf model.session, by = model.proposal.by } issueMsg model.issues

                decided =
                    case issueMsg of
                        IssueProposals.GotOutcome _ (Ok (IssueData.Decided _)) ->
                            True

                        IssueProposals.GotOutcome _ (Ok (IssueData.AlreadyDecided _ _)) ->
                            True

                        _ ->
                            False

                expired =
                    case issueMsg of
                        IssueProposals.GotOutcome _ (Err Api.Unauthorized) ->
                            True

                        _ ->
                            False
            in
            ( { model | issues = issues, sessionExpired = model.sessionExpired || expired }
            , Cmd.batch
                [ Cmd.map IssueMsg cmd
                , if decided then
                    Task.perform FetchApprovals Time.now

                  else
                    Cmd.none
                ]
            )

        SpaceChatMsg chatMsg ->
            let
                ( chat, cmd ) =
                    SpaceChat.update (chatContext model) chatMsg model.spaceChat
            in
            ( { model | spaceChat = chat }, Cmd.map SpaceChatMsg cmd )

        GotSession (Ok session) ->
            ( { model
                | session = Just session
                , sessionNotice = Nothing
                , sessionExpired = False
                , runsLoading = True
                , orchestrator = Orchestrator.Loading
                , runProposal = Proposal.Loading
              }
            , Cmd.batch
                ([ Api.getRuns GotRuns
                 , Api.getWorkflows GotWorkflows
                 , Api.getInbox GotInbox
                 , Api.getSpaces GotSpaces
                 , Task.perform FetchOrchestrator Time.now
                 , Task.perform FetchOrchestrators Time.now
                 , Task.perform FetchApprovals Time.now
                 , Task.perform FetchBacklog Time.now
                 ]
                    ++ (if model.listView == "deliveries" then
                            [ Task.perform FetchDeliveries Time.now ]

                        else
                            []
                       )
                )
            )

        GotSession (Err Api.Unauthorized) ->
            ( { model | sessionExpired = True, sessionNotice = Nothing }
            , Cmd.none
            )

        GotSession (Err err) ->
            ( { model | sessionNotice = Just (noticeFor "/api/session" err "") }
            , Cmd.none
            )

        SelectSpace name ->
            case model.session of
                Nothing ->
                    ( model, Cmd.none )

                Just session ->
                    if session.space == name then
                        ( model, Cmd.none )

                    else if Config.dirty model.config then
                        ( guardConfig (Config.SwitchSpace name) model, Cmd.none )

                    else
                        ( { model | selectionNotice = Nothing }
                        , Api.selectSpace { csrf = session.csrf, space = name } GotSpace
                        )

        GotSpaces (Ok list) ->
            ( { model | spaces = Spaces.receive list model.spaces }, Cmd.none )

        GotSpaces (Err Api.NotFound) ->
            ( { model | spaces = Spaces.notServed }, Cmd.none )

        GotSpaces (Err err) ->
            ( { model | spaces = Spaces.fail (describeError "/api/spaces" err) model.spaces }, Cmd.none )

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
                        , selectedStep = Nothing
                        , pickedStepRun = Nothing
                        , chat = Nothing
                        , stepRunNotice = Nothing
                        , orchestrator = Orchestrator.Loading
                        , proposal = NewProposal.initial
                        , thread = Thread.initial
                        , runProposal = Proposal.Loading
                        , deliveries = Deliveries.empty
                        , backlog = Backlog.reset model.backlog
                        , libraries = LibraryProposals.empty
                        , pendingHeldRun = Nothing
                    }

                ( selected, runCommands ) =
                    case model.pendingHeldRun of
                        Nothing ->
                            ( cleared, [] )

                        Just key ->
                            ( { cleared | selectedRun = Just key }
                            , [ Api.getRun key GotRun
                              , Api.getGraph key GotGraph
                              , Api.getProposal key (GotProposal model.now)
                              ]
                            )
            in
            ( selected
            , Cmd.batch
                ([ Api.getRuns GotRuns
                 , Api.getWorkflows GotWorkflows
                 , Api.getInbox GotInbox
                 , Api.getSpaces GotSpaces
                 , Task.perform FetchOrchestrator Time.now
                 , Task.perform FetchOrchestrators Time.now
                 , Task.perform FetchApprovals Time.now
                 , Task.perform FetchBacklog Time.now
                 ]
                    ++ (if model.listView == "deliveries" then
                            [ Task.perform FetchDeliveries Time.now ]

                        else
                            []
                       )
                    ++ runCommands
                )
            )

        GotSpace (Err Api.Unauthorized) ->
            ( { model
                | sessionExpired = True
                , selectionNotice = Nothing
                , pendingHeldRun = Nothing
              }
            , Cmd.none
            )

        GotSpace (Err err) ->
            ( { model | selectionNotice = Just (noticeFor "/api/session/space" err ""), pendingHeldRun = Nothing }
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
                , runProposal = Proposal.Loading
                , thread = { thread | notice = Nothing, stepRuns = Dict.empty }
              }
            , Cmd.batch
                [ Api.getGraph answer.run.key GotGraph
                , Api.getProposal answer.run.key (GotProposal model.now)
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
            let
                updated =
                    if write.status == 200 then
                        markDecided stepRun model

                    else
                        model
            in
            ( { updated | thread = Thread.setWrite stepRun (writeOutcome write) model.thread }
            , if write.status == 200 then
                refreshAfterDecision updated

              else
                Cmd.none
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
            let
                updated =
                    if write.status == 200 then
                        markDecided stepRun model

                    else
                        model
            in
            ( { updated | thread = Thread.setWrite stepRun (writeOutcome write) model.thread }
            , if write.status == 200 then
                refreshAfterDecision updated

              else
                Cmd.none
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
                        Just
                            { level = "warning"
                            , route = "/api/runs"
                            , title = count ++ " " ++ noun ++ " left out by /api/runs"
                            , detail = Maybe.withDefault "A run did not decode." runList.firstError
                            }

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
                , runsNotice = Just (noticeFor "/api/runs" Api.Unauthorized (" " ++ runsLeft model))
                , runsLoading = False
              }
            , Cmd.none
            )

        GotRuns (Err err) ->
            ( { model
                | runsNotice = Just (noticeFor "/api/runs" err (" " ++ runsLeft model))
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

        GotProposal readAt (Ok proposal) ->
            ( { model
                | runProposal = Proposal.Loaded { proposal = proposal, readAt = readAt }
              }
            , Cmd.none
            )

        FetchDeliveries posix ->
            ( { model | now = posix }
            , Api.getDeliveries (GotDeliveries posix)
            )

        GotDeliveries readAt (Ok answer) ->
            ( { model
                | now = readAt
                , deliveries = Deliveries.accept readAt answer model.deliveries
              }
            , Cmd.none
            )

        GotProposal readAt (Err Api.Unauthorized) ->
            ( { model
                | sessionExpired = True
                , runProposal =
                    case Proposal.last model.runProposal of
                        Nothing ->
                            Proposal.NotFound

                        Just last ->
                            Proposal.Error
                                { message = describeError "/api/runs/<run>/proposal" Api.Unauthorized
                                , readAt = readAt
                                , last = Just last
                                }
              }
            , Cmd.none
            )

        GotDeliveries _ (Err Api.Unauthorized) ->
            ( { model | sessionExpired = True }
            , Cmd.none
            )

        GotDeliveries _ (Err Api.NotFound) ->
            ( { model | deliveries = Deliveries.notServed model.deliveries }
            , Cmd.none
            )

        GotDeliveries readAt (Err err) ->
            let
                message =
                    describeError "/api/deliveries" err
                        ++ (if Deliveries.data (Deliveries.list model.deliveries) == Nothing then
                                " No delivery could be loaded."

                            else
                                " The last deliveries stay."
                           )
            in
            ( { model | deliveries = Deliveries.fail readAt message model.deliveries }
            , Cmd.none
            )

        FetchApprovals posix ->
            ( { model | now = posix }
            , Api.getApprovals (GotApprovals posix)
            )

        GotApprovals readAt (Ok answer) ->
            ( { model | now = readAt, approvals = Approvals.accept readAt answer model.approvals }
            , Cmd.none
            )

        GotApprovals _ (Err Api.Unauthorized) ->
            ( { model | sessionExpired = True }, Cmd.none )

        GotApprovals _ (Err Api.NotFound) ->
            ( { model | approvals = Approvals.notServed model.approvals }, Cmd.none )

        GotApprovals readAt (Err err) ->
            ( { model
                | approvals =
                    Approvals.fail readAt
                        (describeError "/api/approvals" err
                            ++ (if Approvals.data model.approvals == Nothing then
                                    " No approval could be loaded."

                                else
                                    " The last approvals stay."
                               )
                        )
                        model.approvals
              }
            , Cmd.none
            )

        ApproveItem id ->
            case ( model.session, Approvals.find id model.approvals ) of
                ( Just session, Just item ) ->
                    case ( Approvals.blockedReason model.proposal.by item model.approvals, ApprovalData.requestsFor { csrf = session.csrf, by = String.trim model.proposal.by } item.approve ) of
                        ( Nothing, Just requests ) ->
                            case requests.select of
                                Just select ->
                                    ( { model | approvals = Approvals.begin True id model.approvals }
                                    , Api.sendApproval select (GotApprovalSelect id)
                                    )

                                Nothing ->
                                    ( { model | approvals = Approvals.begin False id model.approvals }
                                    , Api.sendApproval requests.approve (GotApprovalWrite id)
                                    )

                        _ ->
                            ( model, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        GotApprovalSelect id result ->
            case ( result, model.session, Approvals.find id model.approvals ) of
                ( Ok Api.WriteDone, Just session, Just item ) ->
                    case ApprovalData.requestsFor { csrf = session.csrf, by = String.trim model.proposal.by } item.approve of
                        Just requests ->
                            ( { model | approvals = Approvals.closeSelect id model.approvals }
                            , Api.sendApproval requests.approve (GotApprovalWrite id)
                            )

                        Nothing ->
                            ( { model | approvals = Approvals.selectFailed id "The approval is not available any more." model.approvals }
                            , restoreSpace model
                            )

                ( Err Api.Unauthorized, _, _ ) ->
                    ( { model
                        | sessionExpired = True
                        , approvals = Approvals.selectFailed id "The session expired." model.approvals
                      }
                    , Cmd.none
                    )

                ( Ok (Api.WriteRefused refusal), _, _ ) ->
                    ( { model
                        | approvals =
                            Approvals.selectFailed id
                                ("The console refused to select the space (HTTP " ++ String.fromInt refusal.status ++ "): " ++ refusal.message)
                                model.approvals
                      }
                    , restoreSpace model
                    )

                ( Err err, _, _ ) ->
                    ( { model | approvals = Approvals.selectFailed id (describeError "/api/session/space" err) model.approvals }
                    , restoreSpace model
                    )

                _ ->
                    ( { model | approvals = Approvals.selectFailed id "The approval is not available any more." model.approvals }
                    , restoreSpace model
                    )

        GotApprovalWrite id result ->
            let
                updated =
                    { model | approvals = Approvals.finish id result model.approvals }

                selected =
                    Approvals.find id model.approvals
                        |> Maybe.map (\item -> item.approve.selectSpace /= Nothing)
                        |> Maybe.withDefault False
            in
            ( case result of
                Err Api.Unauthorized ->
                    { updated | sessionExpired = True }

                _ ->
                    updated
            , Cmd.batch
                [ if selected then
                    restoreSpace model

                  else
                    Cmd.none
                , case result of
                    Err Api.Unauthorized ->
                        Cmd.none

                    _ ->
                        Task.perform FetchApprovals Time.now
                ]
            )

        GotApprovalRestore _ ->
            ( model, Cmd.none )

        FetchBacklog posix ->
            let
                ( libraries, libraryCmd ) =
                    LibraryProposals.fetch model.libraries
            in
            ( { model | now = posix, libraries = libraries }
            , Cmd.batch
                [ Api.getBacklog (GotBacklog posix)
                , Cmd.map LibraryMsg libraryCmd
                ]
            )

        GotBacklog readAt (Ok answer) ->
            ( { model | now = readAt, backlog = Backlog.accept readAt answer model.backlog }
            , Cmd.none
            )

        GotBacklog _ (Err Api.Unauthorized) ->
            ( { model | sessionExpired = True }, Cmd.none )

        GotBacklog _ (Err Api.NotFound) ->
            ( { model | backlog = Backlog.notServed model.backlog }, Cmd.none )

        GotBacklog readAt (Err err) ->
            ( { model
                | backlog =
                    Backlog.fail readAt
                        (describeError "/api/workflows/backlog" err
                            ++ (if Backlog.data model.backlog == Nothing then
                                    " No backlog could be loaded."

                                else
                                    " The last backlog stays."
                               )
                        )
                        model.backlog
              }
            , Cmd.none
            )

        SetBacklogFilter key ->
            let
                backlog =
                    model.backlog
            in
            ( { model | backlog = { backlog | filter = BacklogData.filterFromKey key } }, Cmd.none )

        SetBacklogParam workflow name value ->
            ( { model | backlog = Backlog.setParam workflow name value model.backlog }, Cmd.none )

        SendBacklog queue workflow ->
            case ( model.session, Backlog.data model.backlog |> Maybe.andThen (\answer -> List.filter (\item -> item.workflow == workflow) answer.workflows |> List.head) ) of
                ( Just session, Just item ) ->
                    if Backlog.actionBlocked model.proposal.by item model.backlog == Nothing then
                        ( { model | backlog = Backlog.begin workflow queue model.backlog }
                        , Api.startFromBacklog
                            { csrf = session.csrf
                            , workflow = workflow
                            , params = Backlog.params item model.backlog
                            , by = String.trim model.proposal.by
                            , queue = queue
                            }
                            (GotBacklogSend workflow queue)
                        )

                    else
                        ( model, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        GotBacklogSend workflow queue result ->
            let
                updated =
                    { model | backlog = Backlog.finish workflow queue result model.backlog }
            in
            case result of
                Err Api.Unauthorized ->
                    ( { updated | sessionExpired = True }, Cmd.none )

                Ok (Api.BacklogAccepted _) ->
                    ( updated
                    , Cmd.batch [ Task.perform FetchBacklog Time.now, Api.getRuns GotRuns ]
                    )

                Ok (Api.BacklogRefused _) ->
                    ( updated, Task.perform FetchBacklog Time.now )

                Err _ ->
                    ( updated, Cmd.none )

        OpenBacklogRun key ->
            let
                ( shown, shownCommand ) =
                    update (SelectListView "runs") model
            in
            if shown.listView == "runs" then
                let
                    ( selected, selectCommand ) =
                        selectRun key shown
                in
                ( selected, Cmd.batch [ shownCommand, selectCommand ] )

            else
                ( shown, shownCommand )

        SelectListView next ->
            if next == model.listView then
                ( model, Cmd.none )

            else if model.listView == "config" && Config.dirty model.config then
                ( guardConfig (Config.LeaveTo next) model, Cmd.none )

            else
                let
                    updated =
                        { model | listView = next }
                in
                case next of
                    "deliveries" ->
                        case model.session of
                            Just _ ->
                                if model.sessionExpired then
                                    ( updated, Cmd.none )

                                else
                                    ( updated, Task.perform FetchDeliveries Time.now )

                            Nothing ->
                                ( updated, Cmd.none )

                    "backlog" ->
                        case model.session of
                            Just _ ->
                                if model.sessionExpired then
                                    ( updated, Cmd.none )

                                else
                                    ( updated, Task.perform FetchBacklog Time.now )

                            Nothing ->
                                ( updated, Cmd.none )

                    "approvals" ->
                        case model.session of
                            Just _ ->
                                if model.sessionExpired then
                                    ( updated, Cmd.none )

                                else
                                    ( updated, Task.perform FetchApprovals Time.now )

                            Nothing ->
                                ( updated, Cmd.none )

                    "config" ->
                        case model.session of
                            Just _ ->
                                if model.sessionExpired then
                                    ( updated, Cmd.none )

                                else
                                    let
                                        ( configured, configCommands ) =
                                            update (ConfigMsg Config.Reload) updated

                                        ( healthy, healthCommands ) =
                                            update ReloadTraceHealth configured
                                    in
                                    ( healthy, Cmd.batch [ configCommands, healthCommands ] )

                            Nothing ->
                                ( updated, Cmd.none )

                    _ ->
                        ( updated, Cmd.none )

        ReloadTraceHealth ->
            ( { model | traceHealth = TraceHealth.Loading }
            , Api.getTraceHealth GotTraceHealth
            )

        GotTraceHealth (Ok health) ->
            ( { model | traceHealth = TraceHealth.Loaded health }, Cmd.none )

        GotTraceHealth (Err Api.Unauthorized) ->
            ( { model | sessionExpired = True, traceHealth = TraceHealth.Failed (Config.describeError "/api/trace/health" Api.Unauthorized) }, Cmd.none )

        GotTraceHealth (Err Api.NotFound) ->
            ( { model | traceHealth = TraceHealth.NotServed }, Cmd.none )

        GotTraceHealth (Err err) ->
            ( { model | traceHealth = TraceHealth.Failed (Config.describeError "/api/trace/health" err) }, Cmd.none )

        ConfigMsg Config.DiscardEdits ->
            let
                pending =
                    model.config.leaving

                ( config, _ ) =
                    Config.update (configContext model) Config.DiscardEdits model.config

                discarded =
                    { model | config = config }
            in
            case pending of
                Just (Config.LeaveTo next) ->
                    update (SelectListView next) discarded

                Just (Config.ChangeScope scope) ->
                    update (ConfigMsg (Config.SelectScope scope)) discarded

                Just (Config.SwitchSpace name) ->
                    update (SelectSpace name) discarded

                Nothing ->
                    ( discarded, Cmd.none )

        ConfigMsg configMsg ->
            let
                ( config, effect ) =
                    Config.update (configContext model) configMsg model.config

                next =
                    { model | config = config }
            in
            ( if configUnauthorized configMsg then
                { next | sessionExpired = True }

              else
                next
            , configCommand model.session config.scope effect
            )

        SelectDeliveryFilter key ->
            ( { model | deliveryFilter = key }, Cmd.none )

        SelectDelivery issue ->
            if Deliveries.selected model.deliveries == Just issue then
                ( model, Cmd.none )

            else
                ( { model | deliveries = Deliveries.startBoard issue model.deliveries }
                , Api.getDelivery issue (GotDelivery issue)
                )

        GotDelivery issue (Ok board) ->
            ( { model | deliveries = Deliveries.acceptBoard board model.deliveries }
            , Cmd.none
            )

        GotDelivery issue (Err Api.Unauthorized) ->
            ( { model
                | sessionExpired = True
                , deliveries =
                    Deliveries.boardFail "401 from /api/deliveries/<issue>: the session expired." model.deliveries
              }
            , Cmd.none
            )

        GotProposal _ (Err Api.NotFound) ->
            ( { model | runProposal = Proposal.NotFound }
            , Cmd.none
            )

        GotProposal readAt (Err err) ->
            ( { model
                | runProposal =
                    Proposal.Error
                        { message = describeError "/api/runs/<run>/proposal" err
                        , readAt = readAt
                        , last = Proposal.last model.runProposal
                        }
              }
            , Cmd.none
            )

        GotDelivery issue (Err Api.NotFound) ->
            ( { model
                | deliveries =
                    Deliveries.boardGone
                        ("The space no longer holds " ++ issue ++ ".")
                        model.deliveries
              }
            , Cmd.none
            )

        GotDelivery issue (Err err) ->
            ( { model
                | deliveries =
                    Deliveries.boardFail
                        (describeError ("/api/deliveries/" ++ issue) err)
                        model.deliveries
              }
            , Cmd.none
            )

        ApproveDelivery issue approval ->
            case model.session of
                Nothing ->
                    ( model, Cmd.none )

                Just session ->
                    if
                        Deliveries.isSending issue approval model.deliveries
                            || Deliveries.isClosed issue approval model.deliveries
                            || String.isEmpty model.proposal.by
                    then
                        ( model, Cmd.none )

                    else
                        ( { model | deliveries = Deliveries.begin issue approval model.deliveries }
                        , Api.approveDelivery
                            { csrf = session.csrf
                            , issue = issue
                            , approval = approval
                            , by = model.proposal.by
                            }
                            (GotDeliveryApproval issue approval)
                        )

        GotDeliveryApproval issue approval result ->
            let
                updated =
                    { model | deliveries = Deliveries.finish issue approval result model.deliveries }
            in
            case result of
                Ok (Api.Approved _) ->
                    ( updated, Task.perform FetchDeliveries Time.now )

                Err Api.Unauthorized ->
                    ( { updated | sessionExpired = True }, Cmd.none )

                _ ->
                    ( updated, Cmd.none )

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
                            :: Api.getOrchestrators (GotOrchestrators posix)
                            :: approvalPollCommands posix model
                            ++ backlogPollCommands posix model
                            ++ deliveryPollCommands posix model
                            ++ (case model.selectedRun of
                                    Just key ->
                                        Api.getRun key GotRun
                                            :: (if Proposal.active model.runProposal then
                                                    [ Api.getProposal key (GotProposal posix) ]

                                                else
                                                    []
                                               )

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

        SetHeartbeatsBy value ->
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
            if not (selectedIs detail.run.key model) then
                ( model, Cmd.none )

            else
                let
                    before =
                        shownStepRunKey model

                    updated =
                        { model | selectedRun = Just detail.run.key, runDetail = Just detail, runDetailNotice = Nothing }

                    after =
                        shownStepRunKey updated
                in
                if before == after then
                    let
                        ( final, traceCmd ) =
                            maybeReloadTrace updated
                    in
                    ( final, Cmd.batch [ threadStepRunsCommand model detail.steps, traceCmd ] )

                else
                    let
                        ( final, traceCmd ) =
                            maybeReloadTrace
                                { updated
                                    | stepRun = Nothing
                                    , stepRunNotice = Nothing
                                    , chat = Maybe.map Chat.empty after
                                }
                    in
                    ( final
                    , Cmd.batch
                        (threadStepRunsCommand model detail.steps :: stepRunReads after ++ [ traceCmd ])
                    )

        GotRun (Err Api.Unauthorized) ->
            ( { model
                | sessionExpired = True
                , runDetailNotice = Just (noticeFor "/api/runs/<run>" Api.Unauthorized "")
              }
            , Cmd.none
            )

        GotRun (Err err) ->
            if model.selectedRun == Nothing then
                ( model, Cmd.none )

            else
                ( { model | runDetailNotice = Just (noticeFor "/api/runs/<run>" err "") }
                , Cmd.none
                )

        GotGraph (Ok graph) ->
            if not (selectedIs graph.run model) then
                ( model, Cmd.none )

            else
                ( { model
                    | selectedRun = Just graph.run
                    , graph = Just graph
                    , graphNotice = Nothing
                    , graphViewport = Nothing
                    , graphDrag = Nothing
                  }
                , Task.attempt GotGraphSize (Browser.Dom.getElement graphViewportId)
                )

        GotGraph (Err Api.Unauthorized) ->
            ( { model
                | sessionExpired = True
                , graph = Nothing
                , graphNotice = Just (noticeFor "/api/runs/<run>/graph" Api.Unauthorized "")
              }
            , Cmd.none
            )

        GotGraph (Err err) ->
            if model.selectedRun == Nothing then
                ( model, Cmd.none )

            else
                ( { model
                    | graph = Nothing
                    , graphNotice = Just (noticeFor "/api/runs/<run>/graph" err "")
                  }
                , Cmd.none
                )

        SelectNode step ->
            openNode step model

        PickStepRun key ->
            let
                ( picked, pickCmd ) =
                    pickStepRun key model

                ( final, traceCmd ) =
                    maybeReloadTrace picked
            in
            ( final, Cmd.batch [ pickCmd, traceCmd ] )

        GotTranscript key (Ok page) ->
            case model.chat of
                Just chat ->
                    if chat.key == key && shownStepRunKey model == Just key then
                        let
                            before =
                                List.length chat.turns

                            merged =
                                Chat.merge page chat

                            added =
                                List.length merged.turns - before

                            next =
                                { merged
                                    | loading = False
                                    , error = Nothing
                                    , unseen =
                                        if chat.atEnd then
                                            0

                                        else
                                            chat.unseen + added
                                }
                        in
                        ( { model | chat = Just next }
                        , if chat.atEnd && added > 0 then
                            scrollChatToEnd

                          else
                            Cmd.none
                        )

                    else
                        ( model, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        GotTranscript key (Err Api.NotFound) ->
            -- an older console has no transcript route: like `source: none`
            case model.chat of
                Just chat ->
                    if chat.key == key && shownStepRunKey model == Just key then
                        ( { model
                            | chat =
                                Just
                                    { chat
                                        | loading = False
                                        , live = False
                                        , error = Nothing
                                        , source = "none"
                                        , unserved = True
                                    }
                          }
                        , Cmd.none
                        )

                    else
                        ( model, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        GotTranscript key (Err err) ->
            case model.chat of
                Just chat ->
                    if chat.key == key && shownStepRunKey model == Just key then
                        let
                            notice =
                                noticeFor "/api/step-runs/<step-run>/transcript" err ""
                        in
                        ( { model
                            | chat = Just { chat | loading = False, live = False, error = Just (notice.title ++ ". " ++ notice.detail) }
                            , sessionExpired = model.sessionExpired || err == Api.Unauthorized
                          }
                        , Cmd.none
                        )

                    else
                        ( model, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        PollChat _ ->
            case ( model.chat, shownStepRunKey model ) of
                ( Just chat, Just key ) ->
                    if chatPolling model then
                        ( { model | chat = Just { chat | loading = True } }
                        , Api.getStepRunTranscript key chat.next (GotTranscript key)
                        )

                    else
                        ( model, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        RetryChat ->
            case ( model.chat, shownStepRunKey model ) of
                ( Just chat, Just key ) ->
                    if chat.key == key && chat.error /= Nothing then
                        ( { model | chat = Just { chat | loading = True, error = Nothing } }
                        , Api.getStepRunTranscript key chat.next (GotTranscript key)
                        )

                    else
                        ( model, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        ChatScrolled atEnd ->
            case model.chat of
                Just chat ->
                    ( { model
                        | chat =
                            Just
                                { chat
                                    | atEnd = atEnd
                                    , unseen =
                                        if atEnd then
                                            0

                                        else
                                            chat.unseen
                                }
                      }
                    , Cmd.none
                    )

                Nothing ->
                    ( model, Cmd.none )

        ChatToEnd ->
            case model.chat of
                Just chat ->
                    ( { model | chat = Just { chat | atEnd = True, unseen = 0 } }, scrollChatToEnd )

                Nothing ->
                    ( model, Cmd.none )

        ChatScrolledTo _ ->
            ( model, Cmd.none )

        GotStepRun (Ok detail) ->
            if shownStepRunKey model == Just detail.key then
                let
                    ( issues, issueCmd ) =
                        IssueProposals.stepRunChanged detail.key model.issues
                in
                ( { model | stepRun = Just detail, stepRunNotice = Nothing, issues = issues }
                , Cmd.map IssueMsg issueCmd
                )

            else
                ( model, Cmd.none )

        GotStepRun (Err Api.Unauthorized) ->
            if shownStepRunKey model == Nothing then
                ( model, Cmd.none )

            else
                ( { model
                    | sessionExpired = True
                    , stepRunNotice = Just (noticeFor "/api/step-runs/<step-run>" Api.Unauthorized "")
                  }
                , Cmd.none
                )

        GotStepRun (Err err) ->
            if shownStepRunKey model == Nothing then
                ( model, Cmd.none )

            else
                ( { model | stepRunNotice = Just (noticeFor "/api/step-runs/<step-run>" err "") }
                , Cmd.none
                )

        CloseInspector ->
            closeInspector model

        CloseRun ->
            closeRun model

        GraphEscape ->
            if model.debugOf /= Nothing then
                ( { model | debugOf = Nothing, trace = TraceIdle }, Cmd.none )

            else if model.selectedStep /= Nothing then
                closeInspector model

            else
                closeRun model

        Focused _ ->
            ( model, Cmd.none )

        SetRerunNote value ->
            let
                control =
                    model.runControl
            in
            ( { model | runControl = { control | note = value } }, Cmd.none )

        RerunStep step ->
            sendRerun (RunControl.RerunStep step) model

        NegotiateStep step ->
            sendControl (RunControl.NegotiateStep step) model.runControl.note model

        RetryStep step ->
            sendControl (RunControl.RetryStep step) model.runControl.note model

        RequeueRun ->
            sendRerun RunControl.RerunLastFailed model

        RailAction action ->
            railAction action model

        SetStopReason value ->
            ( { model | stopReason = value }, Cmd.none )

        ConfirmStop ->
            if String.isEmpty (String.trim model.stopReason) then
                ( model, Cmd.none )

            else
                sendControl RunControl.CancelRun (String.trim model.stopReason) model

        DismissRail ->
            ( { model | railOpen = Nothing, stopReason = "" }, Cmd.none )

        GotRerun run target result ->
            gotRerun run target result model

        DebugSelect step ->
            debugSelect step model

        GotTrace key result ->
            gotTrace key result model

        ReloadTrace ->
            readTrace model

        CloseDebug ->
            ( { model | debugOf = Nothing, trace = TraceIdle }, Cmd.none )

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
                        [ Api.getRuns GotRuns, Api.getWorkflows GotWorkflows, Api.getInbox GotInbox, Task.perform FetchOrchestrator Time.now, Task.perform FetchOrchestrators Time.now, Task.perform FetchApprovals Time.now, Task.perform FetchBacklog Time.now ]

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
                    case shownStepRunKey model of
                        Just key ->
                            if model.session == Nothing || model.sessionExpired then
                                []

                            else
                                [ Api.getStepRun key GotStepRun ]

                        Nothing ->
                            []

                proposalCommand =
                    case ( model.selectedRun, Proposal.active model.runProposal ) of
                        ( Just key, True ) ->
                            if model.session == Nothing || model.sessionExpired then
                                []

                            else
                                [ Api.getProposal key (GotProposal model.now) ]

                        ( _, _ ) ->
                            []

                deliveryCommand =
                    if model.listView /= "deliveries" || model.session == Nothing || model.sessionExpired then
                        []

                    else
                        Task.perform FetchDeliveries Time.now
                            :: (case Deliveries.selected model.deliveries of
                                    Just issue ->
                                        [ Api.getDelivery issue (GotDelivery issue) ]

                                    Nothing ->
                                        []
                               )
            in
            ( clearNotices model
            , Cmd.batch (runsCommand ++ detailCommand ++ graphCommand ++ stepRunCommand ++ proposalCommand ++ deliveryCommand)
            )

        CopyDetail detail ->
            ( model, Api.copyString detail )

        ToggleNoticeDetails route ->
            ( { model
                | noticeDetailsOpen =
                    if List.member route model.noticeDetailsOpen then
                        List.filter ((/=) route) model.noticeDetailsOpen

                    else
                        route :: model.noticeDetailsOpen
              }
            , Cmd.none
            )

        DismissNotice route detail ->
            ( { model | dismissed = ( route, detail ) :: model.dismissed }
            , Cmd.none
            )

        ToggleTheme ->
            let
                theme =
                    case model.theme of
                        Light ->
                            Dark

                        Dark ->
                            Light
            in
            ( { model | theme = theme }
            , Api.saveTheme (Tokens.themeToString theme)
            )

        GotGraphSize (Ok element) ->
            let
                measured =
                    { width = element.element.width
                    , height = element.element.height
                    }

                -- the viewport's height follows its width, so a changed height
                -- is measured once more until it settles
                settled =
                    case model.graphSize of
                        Just previous ->
                            abs (previous.height - measured.height) < 1 && abs (previous.width - measured.width) < 1

                        Nothing ->
                            False
            in
            ( { model | graphSize = Just measured }
            , if settled then
                Cmd.none

              else
                Task.attempt GotGraphSize (Browser.Dom.getElement graphViewportId)
            )

        GotGraphSize (Err _) ->
            ( model, Cmd.none )

        WindowResized _ _ ->
            ( model, Task.attempt GotGraphSize (Browser.Dom.getElement graphViewportId) )

        ZoomBy factor ->
            let
                ( centerX, centerY ) =
                    viewportCenter model
            in
            ( { model
                | graphViewport =
                    Just (Layout.zoomAt centerX centerY factor (currentViewport model))
              }
            , Cmd.none
            )

        PanBy dx dy ->
            ( { model
                | graphViewport = Just (Layout.pan dx dy (currentViewport model))
              }
            , Cmd.none
            )

        FitGraph ->
            ( { model | graphViewport = Nothing, graphDrag = Nothing }
            , Cmd.none
            )

        WheelZoom delta ->
            update
                (ZoomBy
                    (if delta < 0 then
                        1.25

                     else
                        0.8
                    )
                )
                model

        StartDrag x y ->
            ( { model | graphDrag = Just ( x, y ) }
            , Cmd.none
            )

        DragTo x y ->
            case model.graphDrag of
                Just ( previousX, previousY ) ->
                    ( { model
                        | graphViewport =
                            Just
                                (Layout.pan
                                    (x - previousX)
                                    (y - previousY)
                                    (currentViewport model)
                                )
                        , graphDrag = Just ( x, y )
                      }
                    , Cmd.none
                    )

                Nothing ->
                    ( model, Cmd.none )

        EndDrag ->
            ( { model | graphDrag = Nothing }
            , Cmd.none
            )

        GraphKey key ->
            let
                ( dx, dy ) =
                    case key of
                        "ArrowRight" ->
                            ( Layout.panStep, 0 )

                        "ArrowLeft" ->
                            ( -Layout.panStep, 0 )

                        "ArrowUp" ->
                            ( 0, -Layout.panStep )

                        "ArrowDown" ->
                            ( 0, Layout.panStep )

                        _ ->
                            ( 0, 0 )
            in
            if dx == 0 && dy == 0 then
                ( model, Cmd.none )

            else
                update (PanBy dx dy) model


{-| The approvals read of one poll. The nav shows the count whatever view is open,
so it is read on every poll; a console that answered `404` is not asked again by a
poll, the view offers a retry instead.
-}
approvalPollCommands : Time.Posix -> Model -> List (Cmd Msg)
approvalPollCommands posix model =
    case model.approvals.list of
        Approvals.NotServed ->
            []

        _ ->
            [ Api.getApprovals (GotApprovals posix) ]


{-| The backlog read of one poll: the nav shows the count whatever view is open,
so it is read on every poll. A console that answered `404` is not asked again by
a poll, the view offers a retry instead.
-}
backlogPollCommands : Time.Posix -> Model -> List (Cmd Msg)
backlogPollCommands posix model =
    case model.backlog.list of
        Backlog.NotServed ->
            []

        _ ->
            [ Api.getBacklog (GotBacklog posix) ]


{-| Put the session's space back after an approval selected another one, so the
page the person is on does not change under them. The answer is not needed.
-}
restoreSpace : Model -> Cmd Msg
restoreSpace model =
    case model.session of
        Just session ->
            Api.selectSpace { csrf = session.csrf, space = session.space } GotApprovalRestore

        Nothing ->
            Cmd.none


{-| The delivery reads of one poll: the list while Deliveries is shown, and the
board of the selected delivery. A console that answered `404` to the list is
not asked again by a poll; the view offers a retry instead. Nothing is read
while Runs is shown.
-}
deliveryPollCommands : Time.Posix -> Model -> List (Cmd Msg)
deliveryPollCommands posix model =
    if model.listView /= "deliveries" then
        []

    else
        let
            listCommands =
                case Deliveries.list model.deliveries of
                    Deliveries.NotServed ->
                        []

                    _ ->
                        [ Api.getDeliveries (GotDeliveries posix) ]

            boardCommands =
                case Deliveries.selected model.deliveries of
                    Just issue ->
                        [ Api.getDelivery issue (GotDelivery issue) ]

                    Nothing ->
                        []
        in
        listCommands ++ boardCommands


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


{-| Close the node inspector: forget the step run, its notice and its key, keep
the graph and its zoom and pan, and give focus back to the node that was open.
Nothing is written, and a late answer for the closed key is dropped by
`GotStepRun`.
-}
closeInspector : Model -> ( Model, Cmd Msg )
closeInspector model =
    ( { model
        | stepRun = Nothing
        , selectedStep = Nothing
        , pickedStepRun = Nothing
        , stepRunNotice = Nothing
        , railOpen = Nothing
        , stopReason = ""
        , debugOf = Nothing
        , trace = TraceIdle
        , chat = Nothing
      }
    , Cmd.batch
        (Task.attempt GotGraphSize (Browser.Dom.getElement graphViewportId)
            :: (case model.selectedStep of
                    Just step ->
                        [ Task.attempt Focused (Browser.Dom.focus (nodeElementId step)) ]

                    Nothing ->
                        []
               )
        )
    )


{-| Close the selected run: clear the selection and what `selectRun` resets, so
the run list takes the page, and give focus back to the run's row. Nothing is
written, and the answers still in flight are dropped because they no longer
match `selectedRun`.
-}
closeRun : Model -> ( Model, Cmd Msg )
closeRun model =
    case model.selectedRun of
        Nothing ->
            ( model, Cmd.none )

        Just key ->
            let
                thread =
                    model.thread
            in
            ( { model
                | selectedRun = Nothing
                , runDetail = Nothing
                , runDetailNotice = Nothing
                , graph = Nothing
                , graphNotice = Nothing
                , stepRun = Nothing
                , selectedStep = Nothing
                , pickedStepRun = Nothing
                , chat = Nothing
                , stepRunNotice = Nothing
                , railOpen = Nothing
                , stopReason = ""
                , debugOf = Nothing
                , trace = TraceIdle
                , graphViewport = Nothing
                , graphDrag = Nothing
                , thread = { thread | stepRuns = Dict.empty, notice = Nothing }
                , runProposal = Proposal.Loading
                , runControl = RunControl.initial
              }
            , Task.attempt Focused (Browser.Dom.focus (runRowId key))
            )


{-| The id of a node of the graph, so closing the inspector can focus it.
-}
nodeElementId : String -> String
nodeElementId step =
    "mnemo-node-" ++ step


{-| The id of a run's row in the list, so closing the run can focus it.
-}
runRowId : String -> String
runRowId key =
    "mnemo-run-" ++ key


{-| Whether the selected run is the run of this key. A run opened from the
orchestrator before the run list arrived is selected by its local name, while
the server answers with the full key: both name the same run.
-}
selectedIs : String -> Model -> Bool
selectedIs key model =
    case model.selectedRun of
        Just selected ->
            selected == key || Orchestrator.localName selected == Orchestrator.localName key

        Nothing ->
            False


{-| Select a run in the runs view and fetch what the detail needs. A graph the
page already holds for the run is kept.
-}
selectRun : String -> Model -> ( Model, Cmd Msg )
selectRun key model =
    if selectedIs key model then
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
            , graph =
                if cached then
                    model.graph

                else
                    Nothing
            , graphNotice = Nothing
            , stepRun = Nothing
            , selectedStep = Nothing
            , pickedStepRun = Nothing
            , chat = Nothing
            , stepRunNotice = Nothing
            , railOpen = Nothing
            , stopReason = ""
            , debugOf = Nothing
            , trace = TraceIdle
            , graphViewport = Nothing
            , graphDrag = Nothing
            , thread = { thread | stepRuns = Dict.empty, notice = Nothing }
            , runProposal = Proposal.Loading
            , runControl = RunControl.initial
          }
        , Cmd.batch
            (Api.getRun key GotRun
                :: (if cached then
                        []

                    else
                        [ Api.getGraph key GotGraph ]
                   )
                ++ [ Api.getProposal key (GotProposal model.now) ]
                ++ [ Task.attempt GotGraphSize (Browser.Dom.getElement graphViewportId) ]
            )
        )


{-| Whether a rerun is offered for the selected run right now: Rerun step for
the step run open in the panel, Put back in queue for the run. The views and
the update read the same rule, so a stale button can never send a request the
page would not offer.
-}
rerunAvailability : RunControl.Target -> Model -> RunControl.Availability
rerunAvailability target model =
    case model.runDetail of
        Nothing ->
            RunControl.Absent

        Just detail ->
            case target of
                RunControl.RerunStep _ ->
                    case model.selectedStep |> Maybe.andThen (\id -> List.head (List.filter (\step -> step.id == id) detail.steps)) of
                        Nothing ->
                            RunControl.Absent

                        Just step ->
                            RunControl.stepAvailability
                                { runStatus = detail.run.status
                                , held = detail.run.held
                                , stepStatus = step.status
                                , by = model.proposal.by
                                }

                RunControl.NegotiateStep _ ->
                    rerunAvailability (RunControl.RerunStep (Maybe.withDefault "" model.selectedStep)) model

                RunControl.RetryStep _ ->
                    case model.selectedStep |> Maybe.andThen (\id -> List.head (List.filter (\step -> step.id == id) detail.steps)) of
                        Nothing ->
                            RunControl.Absent

                        Just step ->
                            RunControl.retryAvailability
                                { runStatus = detail.run.status
                                , held = detail.run.held
                                , stepStatus = step.status
                                , by = model.proposal.by
                                }

                RunControl.RerunLastFailed ->
                    RunControl.requeueAvailability
                        { runStatus = detail.run.status
                        , held = detail.run.held
                        , by = model.proposal.by
                        }

                RunControl.CancelRun ->
                    if List.member detail.run.status [ "passed", "failed", "cancelled" ] then
                        RunControl.Absent

                    else if detail.run.held then
                        RunControl.Disabled "A process holds this run: wait for it to stop, then cancel."

                    else if String.isEmpty (String.trim model.proposal.by) then
                        RunControl.Disabled "Type your name to cancel: every write names who made it."

                    else
                        RunControl.Offered

                RunControl.ResumeRun ->
                    if not (List.member detail.run.status [ "stopped", "abandoned" ]) then
                        RunControl.Absent

                    else if detail.run.held then
                        RunControl.Disabled "A process holds this run: wait for it to stop, then resume."

                    else
                        RunControl.Offered


{-| The step run the node view shows: the attempt the person picked, or the
latest attempt of the selected step. A picked key that the step no longer holds
is ignored, so a dropped attempt falls back to the latest.
-}
shownStepRunKey : Model -> Maybe String
shownStepRunKey model =
    case ( model.runDetail, model.selectedStep ) of
        ( Just detail, Just stepId ) ->
            case stepOf detail stepId of
                Nothing ->
                    Nothing

                Just step ->
                    case model.pickedStepRun |> Maybe.andThen (findStepRun step.stepRuns) of
                        Just record ->
                            Just record.key

                        Nothing ->
                            latestKey step.stepRuns

        _ ->
            Nothing


{-| The latest attempt of a step, in the order the console gives its runs
(oldest first).
-}
latestKey : List Decode.StepRun -> Maybe String
latestKey stepRuns =
    stepRuns
        |> List.reverse
        |> List.head
        |> Maybe.map .key


findStep : List Decode.Step -> String -> Maybe Decode.Step
findStep steps id =
    List.head (List.filter (\step -> step.id == id) steps)


findStepRun : List Decode.StepRun -> String -> Maybe Decode.StepRun
findStepRun stepRuns key =
    List.head (List.filter (\record -> record.key == key) stepRuns)


stepOf : Decode.RunDetail -> String -> Maybe Decode.Step
stepOf detail id =
    findStep detail.steps id


{-| The reads a shown step run needs: its detail and its transcript. No key
means a step with no step run, which requests neither.
-}
stepRunReads : Maybe String -> List (Cmd Msg)
stepRunReads key =
    case key of
        Just value ->
            [ Api.getStepRun value GotStepRun
            , Api.getStepRunTranscript value 0 (GotTranscript value)
            ]

        Nothing ->
            []


{-| Open a node: any node of the graph, with or without a step run. The node
view shows the latest attempt; a step that never ran requests no step run.
-}
openNode : String -> Model -> ( Model, Cmd Msg )
openNode stepId model =
    case model.runDetail of
        Nothing ->
            ( model, Cmd.none )

        Just detail ->
            case findStep detail.steps stepId of
                Nothing ->
                    ( model, Cmd.none )

                Just step ->
                    let
                        key =
                            latestKey step.stepRuns
                    in
                    ( { model
                        | selectedStep = Just stepId
                        , pickedStepRun = Nothing
                        , stepRun =
                            if Maybe.map .key model.stepRun == key then
                                model.stepRun

                            else
                                Nothing
                        , stepRunNotice = Nothing
                        , railOpen = Nothing
                        , stopReason = ""
                        , chat = Maybe.map Chat.empty key
                      }
                    , Cmd.batch
                        (stepRunReads key
                            ++ [ Task.attempt GotGraphSize (Browser.Dom.getElement graphViewportId) ]
                        )
                    )


{-| Show another attempt of the selected step. The picked attempt is kept
across polls until the person picks another or the node closes.
-}
pickStepRun : String -> Model -> ( Model, Cmd Msg )
pickStepRun key model =
    case ( model.runDetail, model.selectedStep ) of
        ( Just detail, Just stepId ) ->
            case findStep detail.steps stepId of
                Just step ->
                    if List.any (\record -> record.key == key) step.stepRuns then
                        ( { model
                            | pickedStepRun = Just key
                            , stepRun =
                                if Maybe.map .key model.stepRun == Just key then
                                    model.stepRun

                                else
                                    Nothing
                            , stepRunNotice = Nothing
                            , chat = Just (Chat.empty key)
                          }
                        , Cmd.batch
                            ([ Api.getStepRun key GotStepRun
                             , Api.getStepRunTranscript key 0 (GotTranscript key)
                             ]
                                ++ [ Task.attempt GotGraphSize (Browser.Dom.getElement graphViewportId) ]
                            )
                        )

                    else
                        ( model, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        _ ->
            ( model, Cmd.none )


{-| Open the Debug view of a step: the node view follows it and the dialog is
read at once. Selecting a step in the Debug view goes through here too, so the
debugged node and the node view stay the same step.
-}
openDebug : String -> Model -> ( Model, Cmd Msg )
openDebug step model =
    let
        ( opened, openCmd ) =
            openNode step model

        ( traced, traceCmd ) =
            readTrace { opened | debugOf = Just step, railOpen = Nothing }
    in
    ( traced, Cmd.batch [ openCmd, traceCmd ] )


debugSelect : String -> Model -> ( Model, Cmd Msg )
debugSelect step model =
    openDebug step model


{-| Read the dialog of the shown step run. No step run means no request: the
Debug view says the step has none.
-}
readTrace : Model -> ( Model, Cmd Msg )
readTrace model =
    case shownStepRunKey model of
        Nothing ->
            ( { model | trace = TraceIdle }, Cmd.none )

        Just key ->
            ( { model | trace = TraceLoading key }
            , Api.getTrace key (GotTrace key)
            )


gotTrace : String -> Result Api.Error Decode.Trace -> Model -> ( Model, Cmd Msg )
gotTrace key result model =
    if model.debugOf == Nothing || shownStepRunKey model /= Just key then
        ( model, Cmd.none )

    else
        case result of
            Ok trace ->
                ( { model | trace = TraceLoaded key trace }, Cmd.none )

            Err Api.NotFound ->
                ( { model | trace = TraceMissing key }, Cmd.none )

            Err Api.Unauthorized ->
                ( { model | trace = TraceFailed key "The session expired: sign in again to read the dialog." }, Cmd.none )

            Err err ->
                ( { model | trace = TraceFailed key (describeError "/api/step-runs/<step-run>/trace" err) }, Cmd.none )


{-| Read the dialog again when Debug is open and the shown step run is not the
one the trace state holds. A failed or missing read is kept until Reload.
-}
maybeReloadTrace : Model -> ( Model, Cmd Msg )
maybeReloadTrace model =
    if model.debugOf == Nothing then
        ( model, Cmd.none )

    else
        case shownStepRunKey model of
            Nothing ->
                ( { model | trace = TraceIdle }, Cmd.none )

            Just key ->
                let
                    holds key_ =
                        case model.trace of
                            TraceLoading current ->
                                current == key_

                            TraceLoaded current _ ->
                                current == key_

                            TraceMissing current ->
                                current == key_

                            TraceFailed current _ ->
                                current == key_

                            TraceIdle ->
                                False
                in
                if holds key then
                    ( model, Cmd.none )

                else
                    readTrace model


sendRerun : RunControl.Target -> Model -> ( Model, Cmd Msg )
sendRerun target model =
    sendControl target model.runControl.note model


{-| What a rail action does at once: Stop, Rerun and Negotiate open their
confirmation, Run resumes the run, Accept and Answer post the thread's own
write, and Debug opens the Debug view of the step.
-}
railAction : NodeActions.Action -> Model -> ( Model, Cmd Msg )
railAction action model =
    case action of
        NodeActions.Stop ->
            ( { model | railOpen = Just NodeActions.Stop, stopReason = "" }, Cmd.none )

        NodeActions.Run ->
            sendControl RunControl.ResumeRun "" model

        NodeActions.Rerun ->
            ( { model | railOpen = Just NodeActions.Rerun }, Cmd.none )

        NodeActions.Negotiate ->
            ( { model | railOpen = Just NodeActions.Negotiate }, Cmd.none )

        NodeActions.Retry ->
            ( { model | railOpen = Just NodeActions.Retry }, Cmd.none )

        NodeActions.Accept ->
            decideFromRail Decode.Approval model

        NodeActions.Answer ->
            decideFromRail Decode.Question model

        NodeActions.Debug ->
            case model.selectedStep of
                Just step ->
                    openDebug step model

                Nothing ->
                    ( model, Cmd.none )


{-| Accept and Answer from the rail use the form the node view already draws:
the same decision, the same name and the same write as the thread. The write is
sent only when the form the person sees is ready.
-}
decideFromRail : Decode.DecisionKind -> Model -> ( Model, Cmd Msg )
decideFromRail kind model =
    case shownStepRunKey model |> Maybe.andThen (\key -> Thread.decisionFor key model.thread.inbox) of
        Just decision ->
            if decision.kind /= kind then
                ( model, Cmd.none )

            else
                case kind of
                    Decode.Approval ->
                        update (Approve decision.stepRun) model

                    Decode.Question ->
                        update (Answer decision.stepRun) model

        Nothing ->
            ( model, Cmd.none )


{-| Send one control of the run, with the note the form gave. Cancel calls its
note the reason; resume sends only the name. One pending control per run: a
control already sending blocks every other control of that run.
-}
sendControl : RunControl.Target -> String -> Model -> ( Model, Cmd Msg )
sendControl target note model =
    case ( model.session, model.selectedRun ) of
        ( Just session, Just run ) ->
            if
                RunControl.isSending model.runControl
                    || rerunAvailability target model
                    /= RunControl.Offered
                    || (isNegotiate target && String.isEmpty (String.trim note))
            then
                ( model, Cmd.none )

            else
                ( { model | runControl = RunControl.begin run target model.runControl }
                , case target of
                    RunControl.RetryStep step ->
                        Api.retryWithNote run
                            step
                            { csrf = session.csrf, by = model.proposal.by, note = note }
                            (GotRerun run target)

                    _ ->
                        Api.rerun run
                            target
                            { csrf = session.csrf, by = model.proposal.by, note = note }
                            (GotRerun run target)
                )

        _ ->
            ( model, Cmd.none )


isNegotiate : RunControl.Target -> Bool
isNegotiate target =
    case target of
        RunControl.NegotiateStep _ ->
            True

        _ ->
            False


{-| The console's answer to a rerun. A `200` is shown and the run, its graph,
the run list and the open step run are read again from the console; a refusal
is shown beside the control and changes nothing else.
-}
gotRerun : String -> RunControl.Target -> Result Api.Error RunControl.Outcome -> Model -> ( Model, Cmd Msg )
gotRerun run target result model =
    case result of
        Ok ((RunControl.Accepted answer) as outcome) ->
            let
                control =
                    model.runControl

                -- The console's own answer replaces the run before the re-read arrives, so a control the stored
                -- run no longer allows (the requeued run, the reopened step) is gone at once: no second launch.
                runDetail =
                    case ( model.selectedRun == Just run, answer.steps, model.runDetail ) of
                        ( True, Just steps, _ ) ->
                            Just { run = answer.run, steps = steps }

                        ( True, Nothing, Just detail ) ->
                            Just { detail | run = answer.run }

                        _ ->
                            model.runDetail
            in
            ( { model
                | runControl = RunControl.finish (RunControl.Answered outcome) { control | note = "" }
                , runDetail = runDetail
                , railOpen = Nothing
                , stopReason = ""
              }
            , if model.selectedRun == Just run then
                Cmd.batch
                    ([ Api.getRun run GotRun
                     , Api.getGraph run GotGraph
                     , Api.getRuns GotRuns
                     ]
                        ++ (case shownStepRunKey model of
                                Just key ->
                                    [ Api.getStepRun key GotStepRun ]

                                Nothing ->
                                    []
                           )
                    )

              else
                Api.getRuns GotRuns
            )

        Ok outcome ->
            ( { model | runControl = RunControl.finish (RunControl.Answered outcome) model.runControl }
            , Cmd.none
            )

        Err Api.Unauthorized ->
            ( { model
                | sessionExpired = True
                , runControl = RunControl.finish (RunControl.Failed "The session expired: sign in again to send the control.") model.runControl
              }
            , Cmd.none
            )

        Err err ->
            ( { model | runControl = RunControl.finish (RunControl.Failed (describeError (RunControl.controlRoute target run) err)) model.runControl }
            , Cmd.none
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


{-| The element the graph is drawn in, measured with `Browser.Dom.getElement`.
-}
graphViewportId : String
graphViewportId =
    "mnemo-graph-viewport"


viewportSize : Model -> Layout.Size
viewportSize model =
    Layout.sizeOrDefault model.graphSize


viewportCenter : Model -> ( Float, Float )
viewportCenter model =
    let
        size =
            viewportSize model
    in
    ( size.width / 2, size.height / 2 )


{-| The viewport the page draws with: the person's zoom and pan once they have
moved it, and the fitted view otherwise.
-}
currentViewport : Model -> Layout.Viewport
currentViewport model =
    case model.graphViewport of
        Just viewport ->
            viewport

        Nothing ->
            case model.graph of
                Just graph ->
                    Layout.fit (viewportSize model) (Layout.layout graph)

                Nothing ->
                    { scale = 1, x = 0, y = 0 }


{-| The banner of a failed read: the title names the route and the kind of
failure, and the detail is the full error text. The level decides the tone and
the ARIA role (`alert` for an error, `status` otherwise).
-}
noticeFor : String -> Api.Error -> String -> Notice
noticeFor route err suffix =
    { level = "error"
    , route = route
    , title = noticeTitle route err
    , detail = describeError route err ++ suffix
    }


noticeTitle : String -> Api.Error -> String
noticeTitle route err =
    case err of
        Api.Unauthorized ->
            route ++ " refused the session"

        Api.NotFound ->
            route ++ " was not found"

        Api.BadStatus code ->
            route ++ " answered HTTP " ++ String.fromInt code

        Api.BadBody _ ->
            route ++ " did not decode"

        Api.Network ->
            route ++ " is unreachable"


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
read, and a read already made is not repeated at the next poll.
-}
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


{-| The configuration editor's context: the session's CSRF token and the name
typed for writes (shared with the other writes of the page).
-}
configContext : Model -> Config.Context
configContext model =
    { csrf = Maybe.map .csrf model.session
    , by = model.by
    }


{-| A dirty form asks before the page leaves it.
-}
guardConfig : Config.Pending -> Model -> Model
guardConfig pending model =
    let
        config =
            model.config
    in
    { model | config = { config | leaving = Just pending } }


configUnauthorized : Config.Msg -> Bool
configUnauthorized msg =
    case msg of
        Config.GotView (Err Api.Unauthorized) ->
            True

        Config.GotPreview (Err Api.Unauthorized) ->
            True

        Config.GotApply (Err Api.Unauthorized) ->
            True

        _ ->
            False


configCommand : Maybe Session -> Maybe String -> Config.Effect -> Cmd Msg
configCommand session scope effect =
    case effect of
        Config.NoEffect ->
            Cmd.none

        Config.Fetch ->
            Api.getConfig scope (\result -> ConfigMsg (Config.GotView result))

        Config.Send route body ->
            case session of
                Just known ->
                    Api.postConfig { csrf = known.csrf, route = route, body = body }
                        (\result ->
                            ConfigMsg
                                (if route == "apply" then
                                    Config.GotApply result

                                 else
                                    Config.GotPreview result
                                )
                        )

                Nothing ->
                    Cmd.none


{-| A decision the console recorded in this session: the rail offers Run once
for the step, until a poll shows the run held or the step no longer waiting.
-}
markDecided : String -> Model -> Model
markDecided stepRun model =
    case stepIdOfStepRun stepRun model of
        Just step ->
            { model | decidedSteps = Set.insert step model.decidedSteps }

        Nothing ->
            model


stepIdOfStepRun : String -> Model -> Maybe String
stepIdOfStepRun stepRun model =
    case model.runDetail of
        Just detail ->
            detail.steps
                |> List.filter (\step -> List.any (\record -> record.key == stepRun) step.stepRuns)
                |> List.head
                |> Maybe.map .id

        Nothing ->
            Nothing


{-| After a recorded decision the run, its graph, the inbox and the open step
run are read again, so the board and the inspector follow the console.
-}
refreshAfterDecision : Model -> Cmd Msg
refreshAfterDecision model =
    case model.selectedRun of
        Nothing ->
            Cmd.none

        Just run ->
            Cmd.batch
                ([ Api.getRun run GotRun
                 , Api.getGraph run GotGraph
                 , Api.getInbox GotInbox
                 ]
                    ++ (case shownStepRunKey model of
                            Just key ->
                                [ Api.getStepRun key GotStepRun ]

                            Nothing ->
                                []
                       )
                )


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


{-| Scroll the chat to its end once the page has drawn the new turns:
`Browser.Dom` tasks wait for the next frame.
-}
scrollChatToEnd : Cmd Msg
scrollChatToEnd =
    Browser.Dom.getViewportOf Chat.chatId
        |> Task.andThen (\viewport -> Browser.Dom.setViewportOf Chat.chatId 0 viewport.scene.height)
        |> Task.attempt ChatScrolledTo


{-| The chat is asked again every 2 seconds while it is live, no request is in
flight, no read failed, and it is the chat of the open step run. Closing the
inspector or the run, or opening another node, clears or replaces the chat, so
the subscription ends by construction.
-}
chatPolling : Model -> Bool
chatPolling model =
    case model.chat of
        Just chat ->
            chat.live && not chat.loading && chat.error == Nothing && shownStepRunKey model == Just chat.key

        Nothing ->
            False


subscriptions : Model -> Sub Msg
subscriptions model =
    Sub.batch
        [ Browser.Events.onResize WindowResized
        , Sub.map SpaceChatMsg (SpaceChat.subscriptions model.spaceChat)
        , if chatPolling model then
            Time.every 2000 PollChat

          else
            Sub.none
        , if model.sessionExpired then
            Sub.none

          else
            case model.session of
                Just session ->
                    Time.every (toFloat (max 1 session.poll) * 1000) Poll

                Nothing ->
                    Sub.none
        ]
