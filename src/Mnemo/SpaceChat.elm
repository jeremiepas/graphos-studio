module Mnemo.SpaceChat exposing
    ( Answer
    , Call
    , Context
    , Entry(..)
    , Model
    , ModelsState(..)
    , Msg(..)
    , Status(..)
    , ViewContext
    , citationTarget
    , conversation
    , empty
    , isWebUrl
    , modelsFor
    , pickedModel
    , proposalTarget
    , requestTurns
    , spaceChanged
    , subscriptions
    , update
    , view
    )

{-| The chat of a space (`mnemo-space-chat`, jeremiepas/graphos-studio#54): a
drawer on every Mnemo page where a person asks a model about the selected
space, and the model answers from the console's read-only tools
(poc-graphos `console-chat`).

The conversation lives in memory, one per space, and is gone with the page.
The answer is plain text; the objects it cites are links (a run or a step run
opens in the Runs view of this page, a pull request in a new tab). A proposed
action is a button that opens the form the page already has, filled in: the
person confirms there, and nothing here writes anything.

This module does not import `Mnemo.State`: the two messages that leave the
chat (`OpenCitation`, `OpenProposal`) are handled by the page, which owns the
views they open.

-}

import Browser.Dom
import Dict exposing (Dict)
import Html exposing (Html, a, aside, button, details, div, pre, span, summary, text)
import Html.Attributes as A
import Html.Events as Ev
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.SpaceChatData as Data exposing (ChatModel, Citation, Event(..), ModelList, Proposed, StreamMessage(..), Usage)
import Studio.DesignSystem.Components as UI
import Task



-- MODEL


type ModelsState
    = NotAsked
    | Loading String
    | Ready ModelList
    | NoEndpoint String
    | Unreadable String String


{-| A tool call of the answer, with what the console said of its result. The
result's text is never sent to the page, only its size.
-}
type alias Call =
    { id : String
    , name : String
    , arguments : String
    , result : Maybe { ok : Bool, bytes : Int, truncated : Bool }
    }


type Status
    = Waiting
    | Complete
    | Stopped
    | Broken { code : String, message : String }


type alias Answer =
    { model : String
    , tools : Bool
    , calls : List Call
    , text : String
    , citations : List Citation
    , proposals : List Proposed
    , usage : Maybe Usage
    , status : Status
    }


type Entry
    = Said String
    | Answered Answer


type alias Model =
    { open : Bool
    , models : ModelsState
    , picked : Dict String String
    , conversations : Dict String (List Entry)
    , draft : String
    , turn : Int
    , running : Maybe { turn : Int, space : String }
    }


empty : Model
empty =
    { open = False
    , models = NotAsked
    , picked = Dict.empty
    , conversations = Dict.empty
    , draft = ""
    , turn = 0
    , running = Nothing
    }


{-| What the chat needs from the page: the session's CSRF token and the
selected space.
-}
type alias Context =
    { csrf : Maybe String
    , space : Maybe String
    }


type alias ViewContext =
    { space : Maybe String
    , signedIn : Bool
    }


conversation : String -> Model -> List Entry
conversation space model =
    Dict.get space model.conversations |> Maybe.withDefault []


{-| The models listed for this space, once the console answered.
-}
modelsFor : String -> Model -> Maybe ModelList
modelsFor space model =
    case model.models of
        Ready list ->
            if list.space == space then
                Just list

            else
                Nothing

        _ ->
            Nothing


{-| The model the next question goes to: the person's pick for the space when
the console still lists it, and the console's default otherwise.
-}
pickedModel : String -> Model -> Maybe ChatModel
pickedModel space model =
    modelsFor space model
        |> Maybe.andThen
            (\list ->
                let
                    find id =
                        List.filter (\m -> m.id == id) list.models |> List.head
                in
                case Dict.get space model.picked |> Maybe.andThen find of
                    Just chosen ->
                        Just chosen

                    Nothing ->
                        case find list.default of
                            Just fallback ->
                                Just fallback

                            Nothing ->
                                List.head list.models
            )



-- UPDATE


type Msg
    = Toggle
    | GotModels String (Result Api.Error ModelList)
    | PickModel String
    | SetDraft String
    | Send
    | Stop
    | NewConversation
    | GotStream D.Value
    | Scrolled
    | OpenCitation Citation
    | OpenProposal Proposed


subscriptions : Model -> Sub Msg
subscriptions _ =
    Api.chatEvents GotStream


logId : String
logId =
    "spacechat-log"


scrollToEnd : Cmd Msg
scrollToEnd =
    Browser.Dom.getViewportOf logId
        |> Task.andThen (\viewport -> Browser.Dom.setViewportOf logId 0 viewport.scene.height)
        |> Task.attempt (\_ -> Scrolled)


{-| Read the models of the space when the chat is open and does not hold them.
-}
ensureModels : Context -> Model -> ( Model, Cmd Msg )
ensureModels context model =
    case context.space of
        Nothing ->
            ( model, Cmd.none )

        Just space ->
            case model.models of
                Loading loading ->
                    if loading == space then
                        ( model, Cmd.none )

                    else
                        fetchModels space model

                Ready list ->
                    if list.space == space then
                        ( model, Cmd.none )

                    else
                        fetchModels space model

                NoEndpoint known ->
                    if known == space then
                        ( model, Cmd.none )

                    else
                        fetchModels space model

                Unreadable known _ ->
                    if known == space then
                        ( model, Cmd.none )

                    else
                        fetchModels space model

                NotAsked ->
                    fetchModels space model


fetchModels : String -> Model -> ( Model, Cmd Msg )
fetchModels space model =
    ( { model | models = Loading space }, Api.getChatModels (GotModels space) )


{-| The selected space changed: an open chat reads the models of the new one.
The conversation of the other space stays where it is.
-}
spaceChanged : Context -> Model -> ( Model, Cmd Msg )
spaceChanged context model =
    if model.open then
        ensureModels context model

    else
        ( model, Cmd.none )


update : Context -> Msg -> Model -> ( Model, Cmd Msg )
update context msg model =
    case msg of
        Toggle ->
            if model.open then
                ( { model | open = False }, Cmd.none )

            else
                ensureModels context { model | open = True }

        GotModels space result ->
            if context.space /= Just space then
                ( model, Cmd.none )

            else
                ( { model
                    | models =
                        case result of
                            Ok list ->
                                Ready list

                            Err Api.NotFound ->
                                NoEndpoint space

                            Err Api.Unauthorized ->
                                Unreadable space "The session expired: reopen the one-time URL the console printed."

                            Err (Api.BadStatus status) ->
                                Unreadable space ("The console answered " ++ String.fromInt status ++ " to the list of models.")

                            Err (Api.BadBody detail) ->
                                Unreadable space ("The list of models could not be read: " ++ detail)

                            Err Api.Network ->
                                Unreadable space "The console did not answer the list of models."
                  }
                , Cmd.none
                )

        PickModel id ->
            case context.space of
                Just space ->
                    ( { model | picked = Dict.insert space id model.picked }, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        SetDraft value ->
            ( { model | draft = value }, Cmd.none )

        Send ->
            send context model

        Stop ->
            case model.running of
                Just running ->
                    ( { model | running = Nothing }
                        |> mapAnswer running.space (\answer -> { answer | status = Stopped })
                    , Api.abortChat running.turn
                    )

                Nothing ->
                    ( model, Cmd.none )

        NewConversation ->
            case context.space of
                Just space ->
                    ( { model
                        | conversations = Dict.remove space model.conversations
                        , running =
                            case model.running of
                                Just running ->
                                    if running.space == space then
                                        Nothing

                                    else
                                        model.running

                                Nothing ->
                                    Nothing
                      }
                    , case model.running of
                        Just running ->
                            if running.space == space then
                                Api.abortChat running.turn

                            else
                                Cmd.none

                        Nothing ->
                            Cmd.none
                    )

                Nothing ->
                    ( model, Cmd.none )

        GotStream value ->
            case D.decodeValue Data.streamMessageDecoder value of
                Ok ( turn, message ) ->
                    case model.running of
                        Just running ->
                            if running.turn == turn then
                                applyStream running message model

                            else
                                ( model, Cmd.none )

                        Nothing ->
                            ( model, Cmd.none )

                Err _ ->
                    ( model, Cmd.none )

        Scrolled ->
            ( model, Cmd.none )

        OpenCitation _ ->
            ( model, Cmd.none )

        OpenProposal _ ->
            ( model, Cmd.none )


{-| Send the draft as the next question of the space's conversation. Nothing
is sent without a session, a listed model, a non-empty draft, or while another
answer is still coming.
-}
send : Context -> Model -> ( Model, Cmd Msg )
send context model =
    case ( context.csrf, context.space ) of
        ( Just csrf, Just space ) ->
            case ( pickedModel space model, String.trim model.draft ) of
                ( Just chosen, question ) ->
                    if question == "" || model.running /= Nothing then
                        ( model, Cmd.none )

                    else
                        let
                            turn =
                                model.turn + 1

                            history =
                                conversation space model

                            body =
                                Data.requestBody chosen.id (requestTurns history question)

                            entries =
                                history
                                    ++ [ Said question
                                       , Answered
                                            { model = chosen.id
                                            , tools = chosen.tools
                                            , calls = []
                                            , text = ""
                                            , citations = []
                                            , proposals = []
                                            , usage = Nothing
                                            , status = Waiting
                                            }
                                       ]
                        in
                        ( { model
                            | draft = ""
                            , turn = turn
                            , running = Just { turn = turn, space = space }
                            , conversations = Dict.insert space entries model.conversations
                          }
                        , Cmd.batch [ Api.beginChat { turn = turn, csrf = csrf, body = body }, scrollToEnd ]
                        )

                ( Nothing, _ ) ->
                    ( model, Cmd.none )

        _ ->
            ( model, Cmd.none )


{-| The messages sent for the next question: what was said and answered so
far, then the question. An answer that did not finish is left out, as is one
with no text, so the console is never handed half a reply.
-}
requestTurns : List Entry -> String -> List Data.Turn
requestTurns history question =
    List.filterMap
        (\entry ->
            case entry of
                Said said ->
                    Just (Data.User said)

                Answered answer ->
                    if answer.status == Complete && String.trim answer.text /= "" then
                        Just (Data.Assistant answer.text)

                    else
                        Nothing
        )
        history
        ++ [ Data.User question ]


mapAnswer : String -> (Answer -> Answer) -> Model -> Model
mapAnswer space change model =
    case Dict.get space model.conversations of
        Nothing ->
            model

        Just entries ->
            { model | conversations = Dict.insert space (mapLastAnswer change entries) model.conversations }


mapLastAnswer : (Answer -> Answer) -> List Entry -> List Entry
mapLastAnswer change entries =
    case List.reverse entries of
        (Answered answer) :: before ->
            List.reverse (Answered (change answer) :: before)

        _ ->
            entries


applyStream : { turn : Int, space : String } -> StreamMessage -> Model -> ( Model, Cmd Msg )
applyStream running message model =
    case message of
        Frame frame ->
            case Data.eventDecoder frame.event frame.data of
                Ok event ->
                    let
                        applied =
                            mapAnswer running.space (applyEvent event) model

                        finished =
                            case event of
                                Done ->
                                    True

                                StreamError _ ->
                                    True

                                _ ->
                                    False
                    in
                    ( if finished then
                        { applied | running = Nothing }

                      else
                        applied
                    , scrollToEnd
                    )

                Err reason ->
                    ( { model | running = Nothing }
                        |> mapAnswer running.space (\answer -> { answer | status = Broken { code = "unreadable", message = reason } })
                    , Api.abortChat running.turn
                    )

        Refused refused ->
            ( ended running model (Broken { code = String.fromInt refused.status, message = refusalText refused.status refused.message }), Cmd.none )

        Failed reason ->
            ( ended running model (Broken { code = "connection", message = "The connection to the console failed: " ++ reason }), Cmd.none )

        Ended ->
            ( { model | running = Nothing }
                |> mapAnswer running.space
                    (\answer ->
                        if answer.status == Waiting then
                            { answer | status = Broken { code = "interrupted", message = "The stream ended before the answer was complete." } }

                        else
                            answer
                    )
            , Cmd.none
            )


ended : { turn : Int, space : String } -> Model -> Status -> Model
ended running model status =
    { model | running = Nothing }
        |> mapAnswer running.space (\answer -> { answer | status = status })


refusalText : Int -> String -> String
refusalText status message =
    case status of
        404 ->
            "This console has no model endpoint."

        401 ->
            "The session expired: reopen the one-time URL the console printed."

        403 ->
            "The console refused the request (" ++ message ++ "). Reload the page to get a new session."

        _ ->
            "The console refused the request: " ++ message


applyEvent : Event -> Answer -> Answer
applyEvent event answer =
    case event of
        Start started ->
            { answer | model = started.model, tools = started.tools }

        ToolCall call ->
            { answer | calls = answer.calls ++ [ { id = call.id, name = call.name, arguments = call.arguments, result = Nothing } ] }

        ToolResult result ->
            { answer
                | calls =
                    List.map
                        (\call ->
                            if call.id == result.id && call.result == Nothing then
                                { call | result = Just { ok = result.ok, bytes = result.bytes, truncated = result.truncated } }

                            else
                                call
                        )
                        answer.calls
            }

        ProposedAction proposal ->
            { answer | proposals = answer.proposals ++ [ proposal ] }

        Delta chunk ->
            { answer | text = answer.text ++ chunk }

        CitationEvent citation ->
            if List.any (\known -> known.kind == citation.kind && known.key == citation.key) answer.citations then
                answer

            else
                { answer | citations = answer.citations ++ [ citation ] }

        UsageEvent usage ->
            { answer | usage = Just usage }

        StreamError failure ->
            { answer | status = Broken failure }

        Done ->
            { answer | status = Complete }



-- WHERE A CITATION OR A PROPOSAL LEADS


{-| The run a citation opens, with the step when it is a step run. The key of
a step run is `steprun|space|run/step/-/attempt` (older consoles `run|...`):
the run key is the part before the first `/`, with the `steprun|` prefix
read as `run|`. A pull request opens in a new tab and leads nowhere in the
page.
-}
citationTarget : Citation -> Maybe { run : String, step : Maybe String }
citationTarget citation =
    case citation.kind of
        "run" ->
            Just { run = citation.key, step = Nothing }

        "step_run" ->
            case String.split "/" citation.key of
                runPart :: step :: _ ->
                    Just
                        { run = runKeyOf runPart
                        , step =
                            if step == "" then
                                Nothing

                            else
                                Just step
                        }

                runPart :: [] ->
                    Just { run = runKeyOf runPart, step = Nothing }

                [] ->
                    Nothing

        _ ->
            Nothing


runKeyOf : String -> String
runKeyOf part =
    if String.startsWith "steprun|" part then
        "run|" ++ String.dropLeft 8 part

    else
        part


{-| The existing page a proposal leads to. `approve` is done in To approve and
`start` in the Backlog; the others act on a run, which opens in the Runs view
(a retry opens its step with the note typed). The person confirms there: the
chat sends nothing.
-}
proposalTarget : Proposed -> { view : String, run : Maybe String, step : Maybe String, note : Maybe String }
proposalTarget proposal =
    case proposal.action of
        "approve" ->
            { view = "approvals", run = Nothing, step = Nothing, note = Nothing }

        "start" ->
            { view = "backlog", run = Nothing, step = Nothing, note = Nothing }

        "retry" ->
            { view = "runs", run = proposal.run, step = proposal.step, note = proposal.note }

        _ ->
            { view = "runs", run = proposal.run, step = proposal.step, note = Nothing }



-- VIEW


view : ViewContext -> Model -> Html Msg
view context model =
    aside [ A.class "spacechat", A.attribute "aria-label" "Chat with the space" ]
        [ div [ A.class "spacechat-head" ]
            [ span [ A.class "spacechat-title" ]
                [ text
                    ("Chat · "
                        ++ (case context.space of
                                Just space ->
                                    space

                                Nothing ->
                                    "no space"
                           )
                    )
                ]
            , UI.btn { label = "New conversation", enabled = context.space /= Nothing && model.running == Nothing, onPress = NewConversation }
            ]
        , case context.space of
            Nothing ->
                UI.emptyState "No space: the page has no session."

            Just space ->
                viewSpace context space model
        ]


viewSpace : ViewContext -> String -> Model -> Html Msg
viewSpace context space model =
    case model.models of
        NotAsked ->
            UI.emptyState "Reading the models…"

        Loading _ ->
            UI.emptyState "Reading the models…"

        NoEndpoint known ->
            if known == space then
                UI.emptyState "This console has no model endpoint."

            else
                UI.emptyState "Reading the models…"

        Unreadable known reason ->
            if known == space then
                div [ A.class "mnemo-notice mnemo-notice-error spacechat-error" ] [ text reason ]

            else
                UI.emptyState "Reading the models…"

        Ready list ->
            if list.space /= space then
                UI.emptyState "Reading the models…"

            else
                viewChat context space list model


viewChat : ViewContext -> String -> ModelList -> Model -> Html Msg
viewChat context space list model =
    let
        chosen =
            pickedModel space model

        entries =
            conversation space model

        canSend =
            context.signedIn
                && chosen
                /= Nothing
                && model.running
                == Nothing
                && String.trim model.draft
                /= ""
    in
    div [ A.class "spacechat-body" ]
        [ viewPicker list chosen
        , div [ A.id logId, A.class "spacechat-log", A.attribute "role" "log", A.attribute "aria-live" "polite" ]
            (if List.isEmpty entries then
                [ div [ A.class "muted spacechat-hint" ]
                    [ text "Ask about the runs, the steps, what waits for you or the backlog of this space. Answers read the console live and nothing is written." ]
                ]

             else
                List.map viewEntry entries
            )
        , div [ A.class "spacechat-compose" ]
            [ UI.textArea
                { value = model.draft
                , placeholder = "What is running in this space?"
                , rows = 3
                , onInput = SetDraft
                }
            , div [ A.class "row" ]
                [ UI.btnPrimary { label = "Send", enabled = canSend, onPress = Send }
                , if model.running /= Nothing then
                    UI.btn { label = "Stop", enabled = True, onPress = Stop }

                  else
                    text ""
                ]
            ]
        ]


viewPicker : ModelList -> Maybe ChatModel -> Html Msg
viewPicker list chosen =
    div [ A.class "spacechat-picker" ]
        [ UI.field "Model"
            (UI.selectInput
                { value = Maybe.map .id chosen |> Maybe.withDefault ""
                , options = List.map (\m -> ( m.id, modelLabel m )) list.models
                , onSelect = PickModel
                }
            )
        , case chosen of
            Just model ->
                div [ A.class "row spacechat-badges" ]
                    ([ UI.badge "muted" (contextText model.context ++ " context")
                     , UI.badge "muted" model.source
                     ]
                        ++ (if model.tools then
                                []

                            else
                                [ UI.badge "warning" "no tools" ]
                           )
                    )

            Nothing ->
                text ""
        ]


modelLabel : ChatModel -> String
modelLabel model =
    model.id
        ++ " · "
        ++ contextText model.context
        ++ (if model.tools then
                ""

            else
                " · no tools"
           )


contextText : Int -> String
contextText size =
    if size >= 1000 then
        String.fromInt (size // 1000) ++ "k"

    else
        String.fromInt size


viewEntry : Entry -> Html Msg
viewEntry entry =
    case entry of
        Said said ->
            div [ A.class "spacechat-msg spacechat-user" ] [ div [ A.class "spacechat-text" ] [ text said ] ]

        Answered answer ->
            viewAnswer answer


viewAnswer : Answer -> Html Msg
viewAnswer answer =
    div [ A.class "spacechat-msg spacechat-answer" ]
        (div [ A.class "row spacechat-who" ]
            (UI.badge "accent" answer.model
                :: (if answer.tools then
                        []

                    else
                        [ UI.badge "warning" "no tools" ]
                   )
            )
            :: List.map viewCall answer.calls
            ++ [ if answer.text == "" && answer.status == Waiting then
                    div [ A.class "muted spacechat-text" ] [ text "Thinking…" ]

                 else
                    div [ A.class "spacechat-text" ] [ text answer.text ]
               ]
            ++ (if List.isEmpty answer.citations then
                    []

                else
                    [ div [ A.class "spacechat-citations" ]
                        (span [ A.class "muted" ] [ text "Sources: " ] :: List.map viewCitation answer.citations)
                    ]
               )
            ++ List.map viewProposal answer.proposals
            ++ (case answer.usage of
                    Just usage ->
                        [ div [ A.class "muted spacechat-usage" ] [ text (usageText answer.model usage) ] ]

                    Nothing ->
                        []
               )
            ++ (case answer.status of
                    Broken failure ->
                        [ div [ A.class "mnemo-notice mnemo-notice-error spacechat-error", A.attribute "role" "alert" ]
                            [ text (failure.code ++ ": " ++ failure.message) ]
                        ]

                    Stopped ->
                        [ div [ A.class "muted" ] [ text "Stopped." ] ]

                    _ ->
                        []
               )
        )


viewCall : Call -> Html Msg
viewCall call =
    details [ A.class "spacechat-call" ]
        [ summary []
            [ span [ A.class "spacechat-tool" ] [ text call.name ]
            , text
                (case call.result of
                    Nothing ->
                        " · running"

                    Just result ->
                        (if result.ok then
                            " · ok · "

                         else
                            " · failed · "
                        )
                            ++ String.fromInt result.bytes
                            ++ " bytes"
                            ++ (if result.truncated then
                                    " (cut)"

                                else
                                    ""
                               )
                )
            ]
        , pre [ A.class "spacechat-args" ] [ text call.arguments ]
        ]


{-| A citation as a link. A run or step run opens in the Runs view of this
page; a pull request opens in a new tab, and only an `http(s)` address is made
a link at all.
-}
viewCitation : Citation -> Html Msg
viewCitation citation =
    case citation.kind of
        "pull_request" ->
            if isWebUrl citation.href then
                a
                    [ A.class "spacechat-link"
                    , A.href citation.href
                    , A.target "_blank"
                    , A.rel "noopener noreferrer"
                    ]
                    [ text ("pull request " ++ citation.key) ]

            else
                span [ A.class "spacechat-link" ] [ text ("pull request " ++ citation.key) ]

        _ ->
            case citationTarget citation of
                Just _ ->
                    button
                        [ A.class "spacechat-link spacechat-open"
                        , A.type_ "button"
                        , Ev.onClick (OpenCitation citation)
                        ]
                        [ text
                            ((if citation.kind == "step_run" then
                                "step run "

                              else
                                "run "
                             )
                                ++ citation.key
                            )
                        ]

                Nothing ->
                    span [ A.class "spacechat-link" ] [ text citation.key ]


isWebUrl : String -> Bool
isWebUrl address =
    String.startsWith "https://" address || String.startsWith "http://" address


{-| A proposal: what the model suggests and a button that opens the page's own
form with it filled in. Pressing it sends nothing.
-}
viewProposal : Proposed -> Html Msg
viewProposal proposal =
    div [ A.class "spacechat-proposal" ]
        [ div [ A.class "spacechat-text" ]
            [ text (proposalText proposal) ]
        , case proposal.note of
            Just note ->
                div [ A.class "muted spacechat-text" ] [ text ("Note: " ++ note) ]

            Nothing ->
                text ""
        , UI.btn { label = proposalButton proposal, enabled = True, onPress = OpenProposal proposal }
        , div [ A.class "muted" ] [ text "Nothing is done until you confirm in the form." ]
        ]


proposalText : Proposed -> String
proposalText proposal =
    "Proposed: "
        ++ proposal.action
        ++ (case proposal.step of
                Just step ->
                    " step " ++ step

                Nothing ->
                    ""
           )
        ++ (case proposal.run of
                Just run ->
                    " of " ++ run

                Nothing ->
                    ""
           )


proposalButton : Proposed -> String
proposalButton proposal =
    case proposal.action of
        "retry" ->
            "Open the retry form"

        "approve" ->
            "Open To approve"

        "start" ->
            "Open the Backlog"

        "resume" ->
            "Open the run to resume it"

        "cancel" ->
            "Open the run to cancel it"

        _ ->
            "Open the run"


usageText : String -> Usage -> String
usageText modelName usage =
    String.join " · "
        (modelName
            :: List.filterMap identity
                [ Maybe.map (\n -> String.fromInt n ++ " prompt tokens") usage.promptTokens
                , Maybe.map (\n -> String.fromInt n ++ " completion tokens") usage.completionTokens
                , Maybe.map (\n -> String.fromInt n ++ " model calls") usage.modelCalls
                , Maybe.map (\n -> String.fromInt n ++ " tool calls") usage.toolCalls
                , Maybe.map (\c -> "cost $" ++ String.fromFloat c) usage.cost
                ]
        )
