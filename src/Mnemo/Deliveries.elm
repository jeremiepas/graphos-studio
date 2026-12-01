module Mnemo.Deliveries exposing
    ( BoardState(..)
    , ListState(..)
    , Model
    , RowText
    , accept
    , acceptBoard
    , approvalText
    , board
    , boardFail
    , by
    , data
    , empty
    , fail
    , list
    , notServed
    , rowText
    , selected
    , setBy
    , startBoard
    )

{-| The Deliveries view's state: the deliveries of the selected space and the
board of one. The page repeats what the console says: a failed read keeps the
last answer marked stale, a console that does not serve `/api/deliveries`
hides the view, and no board is shown before its read answered.
-}

import Mnemo.Decode exposing (Board, DeclaredApproval, Deliveries, Delivery)
import Time


{-| One answer of `GET /api/deliveries`, with the time it was read. `Stale`
keeps the last answer when a poll fails, so a failure never becomes an empty
space.
-}
type ListState
    = Loading
    | NotServed
    | Loaded { data : Deliveries, readAt : Time.Posix }
    | Stale { data : Maybe Deliveries, readAt : Time.Posix, notice : String }


{-| The board of the selected delivery: none, being read, read, or stale with
its last answer kept.
-}
type BoardState
    = NoBoard
    | BoardLoading
    | BoardLoaded Board
    | BoardStale { data : Maybe Board, notice : String }


type alias Model =
    { list : ListState
    , board : BoardState
    , selected : Maybe String
    , by : String
    , notice : Maybe String
    }


empty : Model
empty =
    { list = Loading
    , board = NoBoard
    , selected = Nothing
    , by = ""
    , notice = Nothing
    }


list : Model -> ListState
list model =
    model.list


board : Model -> BoardState
board model =
    model.board


selected : Model -> Maybe String
selected model =
    model.selected


by : Model -> String
by model =
    model.by


setBy : String -> Model -> Model
setBy value model =
    { model | by = value }


{-| The last list the page holds, whether fresh or kept stale. -}
data : ListState -> Maybe Deliveries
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


{-| A successful answer replaces the previous one, unless its `digest` is the
one already shown: an unchanged answer replaces nothing, so an open row is not
redrawn under the person's hands.
-}
accept : Time.Posix -> Deliveries -> Model -> Model
accept readAt answer model =
    case data model.list of
        Just previous ->
            if previous.digest == answer.digest then
                case model.list of
                    Loaded _ ->
                        model

                    _ ->
                        { model | list = Loaded { data = answer, readAt = readAt } }

            else
                { model | list = Loaded { data = answer, readAt = readAt } }

        Nothing ->
            { model | list = Loaded { data = answer, readAt = readAt } }


{-| A failed poll keeps the last list and names the route; a first read that
fails holds no list at all.
-}
fail : Time.Posix -> String -> Model -> Model
fail readAt notice model =
    { model
        | list =
            Stale
                { data = data model.list
                , readAt = staleReadAt model.list readAt
                , notice = notice
                }
    }


staleReadAt : ListState -> Time.Posix -> Time.Posix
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
    { model | list = NotServed, board = NoBoard, selected = Nothing }


{-| Select a delivery: its board is read, and the previous board is not kept
while the console answers.
-}
startBoard : String -> Model -> Model
startBoard issue model =
    { model | selected = Just issue, board = BoardLoading, notice = Nothing }


{-| A successful board read replaces the board only when it is the delivery the
person selected: an answer that arrives after another selection is dropped.
-}
acceptBoard : Board -> Model -> Model
acceptBoard value model =
    if model.selected == Just value.workflow then
        { model | board = BoardLoaded value, notice = Nothing }

    else
        model


boardFail : String -> Model -> Model
boardFail notice model =
    { model
        | board =
            BoardStale
                { data =
                    case model.board of
                        BoardLoaded value ->
                            Just value

                        BoardStale stale ->
                            stale.data

                        _ ->
                            Nothing
                , notice = notice
                }
    }


{-| How one declared approval stands, in words: given by whom and when, or
waiting. The page never shows an approval as given before the console says so.
-}
approvalText : DeclaredApproval -> String
approvalText approval =
    case approval.given of
        Just given ->
            approval.id ++ " given by " ++ given.by ++ " at " ++ given.at

        Nothing ->
            approval.id ++ " waiting"


{-| One delivery's row facts, from the status line: its Linear state, its
current step (or "done"), its counts, its pull requests and its blockers.
-}
type alias RowText =
    { linear : String
    , step : String
    , counts : String
    , prs : String
    , blockers : String
    }


rowText : Delivery -> RowText
rowText delivery =
    { linear =
        case delivery.linear of
            Just state ->
                state

            Nothing ->
                "not synced"
    , step = Maybe.withDefault "done" delivery.current
    , counts = String.fromInt delivery.done ++ " of " ++ String.fromInt delivery.total
    , prs =
        if List.isEmpty delivery.prs then
            "none"

        else
            String.join ", " delivery.prs
    , blockers =
        if List.isEmpty delivery.blockers then
            "none"

        else
            String.join "; " delivery.blockers
    }
