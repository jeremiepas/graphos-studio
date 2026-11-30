module Mnemo.Heartbeats exposing
    ( Model
    , State(..)
    , accept
    , cards
    , countsText
    , data
    , empty
    , fail
    , heartbeatText
    , heldRuns
    , liveText
    , notServed
    , statusTone
    , summary
    )

{-| The Heartbeats view's state and the one-line facts of an orchestrator card.
The page repeats what the console says: the age of a heartbeat is shown as an
age and never changes the state, and a dead or never-started orchestrator is
shown as such.
-}

import Mnemo.Decode exposing (Card, HeldRun, Orchestrators)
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
    { state : State }


empty : Model
empty =
    { state = Loading }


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
                , readAt = readAt
                , notice = notice
                }
    }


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
