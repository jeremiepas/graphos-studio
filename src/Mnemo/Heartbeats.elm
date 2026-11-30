module Mnemo.Heartbeats exposing
    ( Action(..)
    , Control(..)
    , Model
    , State(..)
    , accept
    , actionLabel
    , begin
    , canOffer
    , cards
    , controlFor
    , controlText
    , countsText
    , data
    , empty
    , fail
    , finish
    , heartbeatText
    , heldRuns
    , isSending
    , liveText
    , notServed
    , statusTone
    , summary
    )

{-| The Heartbeats view's state, the one-line facts of an orchestrator card,
and the state of each Start, Stop and Beat now. The page repeats what the
console says: the age of a heartbeat is shown as an age and never changes the
state, a dead or never-started orchestrator is shown as such, and a write is
never shown as done before the console answered.
-}

import Dict
import Mnemo.Api as Api
import Mnemo.Decode exposing (Card, HeldRun, Orchestrators, WriteOutcome(..))
import Mnemo.Format as Format
import Time


{-| One answer of `GET /api/orchestrators`, with the time it was read. `Stale`
keeps the last answer when a poll fails, so the view never turns a failure into
an empty list.
-}
type State
    = Loading
    | NotServed
    | Loaded { data : Orchestrators, readAt : Time.Posix }
    | Stale { data : Maybe Orchestrators, readAt : Time.Posix, notice : String }


type alias Model =
    { state : State
    , controls : Dict.Dict String Control
    }


type Action
    = Start
    | Stop
    | Beat


{-| One control is waiting, being posted, recorded by the console, refused by
it, or failed with no answer. It is never done before the console answered.
-}
type Control
    = Waiting
    | Sending
    | RecordedAnswer String
    | RefusedAnswer String
    | Failed String


empty : Model
empty =
    { state = Loading
    , controls = Dict.empty
    }


actionName : Action -> String
actionName action =
    case action of
        Start ->
            "start"

        Stop ->
            "stop"

        Beat ->
            "beat"


actionLabel : Action -> String
actionLabel action =
    case action of
        Start ->
            "Start"

        Stop ->
            "Stop"

        Beat ->
            "Beat now"


controlKey : String -> Action -> String
controlKey name action =
    name ++ "|" ++ actionName action


controlFor : String -> Action -> Model -> Control
controlFor name action model =
    Dict.get (controlKey name action) model.controls
        |> Maybe.withDefault Waiting


{-| One click sends one write: a control already being posted is not posted
again.
-}
begin : String -> Action -> Model -> Model
begin name action model =
    case controlFor name action model of
        Sending ->
            model

        _ ->
            { model | controls = Dict.insert (controlKey name action) Sending model.controls }


isSending : Control -> Bool
isSending control =
    control == Sending


{-| A control is offered only when the orchestrator's state allows it and the
console lists it.
-}
canOffer : Card -> Action -> Bool
canOffer card action =
    case action of
        Start ->
            not card.live && card.controls.start

        Stop ->
            card.live && card.controls.stop

        Beat ->
            card.live && card.controls.beat


controlText : Control -> Maybe String
controlText control =
    case control of
        Waiting ->
            Nothing

        Sending ->
            Just "Sending…"

        RecordedAnswer recorded ->
            Just recorded

        RefusedAnswer decision ->
            Just ("Refused: " ++ decision)

        Failed message ->
            Just ("Failed: " ++ message)


{-| Record what the console answered. A `200` replaces the card with the state
the console recorded; a refusal or a failure keeps the last card.
-}
finish : String -> Action -> Result Api.Error WriteOutcome -> Model -> Model
finish name action result model =
    let
        key =
            controlKey name action
    in
    case result of
        Ok (Recorded card recorded) ->
            { model
                | state = replaceCard card model.state
                , controls = Dict.insert key (RecordedAnswer recorded) model.controls
            }

        Ok (Refused decision) ->
            { model | controls = Dict.insert key (RefusedAnswer decision) model.controls }

        Err Api.Unauthorized ->
            { model | controls = Dict.insert key (Failed "The session expired.") model.controls }

        Err err ->
            { model | controls = Dict.insert key (Failed (failure name action err)) model.controls }


failure : String -> Action -> Api.Error -> String
failure name action err =
    let
        route =
            "/api/orchestrators/" ++ name ++ "/" ++ actionName action
    in
    case err of
        Api.Unauthorized ->
            "The session expired."

        Api.NotFound ->
            "404 from " ++ route ++ "."

        Api.BadStatus code ->
            "HTTP " ++ String.fromInt code ++ " from " ++ route ++ "."

        Api.BadBody message ->
            "The answer of " ++ route ++ " did not decode: " ++ message

        Api.Network ->
            route ++ " is unreachable."


replaceCard : Card -> State -> State
replaceCard card state =
    case state of
        Loaded loaded ->
            Loaded { loaded | data = replaceInAnswer card loaded.data }

        Stale stale ->
            Stale { stale | data = Maybe.map (replaceInAnswer card) stale.data }

        Loading ->
            Loading

        NotServed ->
            NotServed


replaceInAnswer : Card -> Orchestrators -> Orchestrators
replaceInAnswer card answer =
    { answer
        | cards =
            List.map
                (\existing ->
                    if existing.name == card.name then
                        card

                    else
                        existing
                )
                answer.cards
    }


data : State -> Maybe Orchestrators
data state =
    case state of
        Loaded loaded ->
            Just loaded.data

        Stale stale ->
            stale.data

        Loading ->
            Nothing

        NotServed ->
            Nothing


cards : State -> List Card
cards state =
    Maybe.map .cards (data state) |> Maybe.withDefault []


{-| Every run process the orchestrators hold now, one row per run, in the order
the console gives them. A run no orchestrator holds is not listed.
-}
heldRuns : State -> List HeldRun
heldRuns state =
    List.concatMap .holding (cards state)


{-| A successful answer replaces the previous one, unless its `digest` is the
one already shown: an unchanged answer replaces nothing, so an open control is
not redrawn under the person's hands.
-}
accept : Time.Posix -> Orchestrators -> Model -> Model
accept readAt answer model =
    case data model.state of
        Just previous ->
            if previous.digest == answer.digest then
                case model.state of
                    Loaded _ ->
                        model

                    _ ->
                        { model | state = Loaded { data = previous, readAt = readAt } }

            else
                { model | state = Loaded { data = answer, readAt = readAt } }

        Nothing ->
            { model | state = Loaded { data = answer, readAt = readAt } }


fail : Time.Posix -> String -> Model -> Model
fail readAt notice model =
    { model
        | state =
            Stale
                { data = data model.state
                , readAt = staleReadAt model.state readAt
                , notice = notice
                }
    }


{-| A failed poll keeps the time its data was read. Only a state with no data
yet, a first read that failed, uses the time of this failed read.
-}
staleReadAt : State -> Time.Posix -> Time.Posix
staleReadAt state fallback =
    case state of
        Loaded loaded ->
            loaded.readAt

        Stale stale ->
            case stale.data of
                Just _ ->
                    stale.readAt

                Nothing ->
                    fallback

        Loading ->
            fallback

        NotServed ->
            fallback


notServed : Model -> Model
notServed model =
    { model | state = NotServed }


{-| The number live of the number configured. The total counts every
orchestrator the console lists, including the dead ones.
-}
summary : State -> Maybe String
summary state =
    Maybe.map
        (\answer ->
            String.fromInt (List.length (List.filter .live answer.cards))
                ++ " live of "
                ++ String.fromInt (List.length answer.cards)
        )
        (data state)


{-| The state of one card in words, so status is never colour alone.
-}
liveText : Card -> String
liveText card =
    if card.live then
        "Live"

    else
        case card.lastHeartbeat of
            Nothing ->
                "Never started"

            Just _ ->
                "Not live (dead)"


statusTone : Card -> String
statusTone card =
    if card.live then
        "success"

    else
        "muted"


{-| The last heartbeat as the console gave it, with an age. The age never
decides whether the orchestrator is live.
-}
heartbeatText : Time.Posix -> Card -> String
heartbeatText now card =
    case card.lastHeartbeat of
        Nothing ->
            "No heartbeat has been recorded."

        Just time ->
            "Last heartbeat "
                ++ time
                ++ (case age now time of
                        Just value ->
                            " (" ++ value ++ ")"

                        Nothing ->
                            ""
                   )
                ++ (case card.sequence of
                        Just sequence ->
                            ", sequence " ++ String.fromInt sequence

                        Nothing ->
                            ""
                   )


age : Time.Posix -> String -> Maybe String
age now time =
    time
        |> Format.millisFromIso
        |> Maybe.map
            (\thenMillis ->
                (Time.posixToMillis now - thenMillis) // 1000
                    |> Format.describeAge
            )


countsText : Card -> String
countsText card =
    let
        count label value =
            Maybe.map (\number -> String.fromInt number ++ " " ++ label) value

        parts =
            List.filterMap identity
                [ count "held" card.held
                , count "launched" card.launched
                , count "left to a person" card.leftToPerson
                ]
    in
    if List.isEmpty parts then
        "The heartbeat records no count."

    else
        "The heartbeat: " ++ String.join ", " parts ++ "."
