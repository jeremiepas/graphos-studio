module Mnemo.Deliveries exposing
    ( BoardState(..)
    , Control(..)
    , ListState(..)
    , Model
    , RowText
    , accept
    , acceptBoard
    , approvalText
    , begin
    , board
    , boardFail
    , by
    , canApprove
    , controlFor
    , data
    , empty
    , fail
    , finish
    , isSending
    , list
    , notServed
    , rowText
    , selected
    , setBy
    , startBoard
    )

{-| The Deliveries view's state: the deliveries of the selected space, the
board of one, and the approval of an approval the board reached. The page
repeats what the console says: a failed read keeps the last answer marked
stale, a console that does not serve `/api/deliveries` hides the view, no board
is shown before its read answered, and no approval is shown as given before the
console said so.
-}

import Dict
import Mnemo.Api as Api
import Mnemo.Decode exposing (ApprovalRefusal, Board, DeclaredApproval, Deliveries, Delivery)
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
    , controls : Dict.Dict String Control
    , notice : Maybe String
    }


{-| One approval control: waiting for a click, or being posted. It is never
shown as done before the console answered.
-}
type Control
    = Waiting
    | Sending


empty : Model
empty =
    { list = Loading
    , board = NoBoard
    , selected = Nothing
    , by = ""
    , controls = Dict.empty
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
    { model | list = NotServed, board = NoBoard, selected = Nothing, controls = Dict.empty, notice = Nothing }


{-| Select a delivery: its board is read, and the previous board is not kept
while the console answers.
-}
startBoard : String -> Model -> Model
startBoard issue model =
    { model | selected = Just issue, board = BoardLoading, notice = Nothing, controls = Dict.empty }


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


{-| An approval that the delivery has reached and that is not given offers a
control; one already given, or not reached, offers none.
-}
canApprove : DeclaredApproval -> Bool
canApprove approval =
    approval.reached && approval.given == Nothing


controlKey : String -> String -> String
controlKey issue approval =
    issue ++ "|" ++ approval


controlFor : String -> String -> Model -> Control
controlFor issue approval model =
    Dict.get (controlKey issue approval) model.controls
        |> Maybe.withDefault Waiting


isSending : String -> String -> Model -> Bool
isSending issue approval model =
    controlFor issue approval model == Sending


{-| One click sends one write: an approval already being posted is not posted
again.
-}
begin : String -> String -> Model -> Model
begin issue approval model =
    if isSending issue approval model then
        model

    else
        { model | controls = Dict.insert (controlKey issue approval) Sending model.controls }


{-| Record what the console answered. A `200` replaces the board with the one
the console recorded; a `409` marks the approval given by the person the
console named and offers no second one; a `404` keeps the board and names the
declared approvals. An approval is never shown as given before this answer.
-}
finish : String -> String -> Result Api.Error Api.ApprovalOutcome -> Model -> Model
finish issue approval result model =
    let
        cleared =
            { model | controls = Dict.remove (controlKey issue approval) model.controls }
    in
    case result of
        Ok (Api.Approved value) ->
            let
                updated =
                    acceptBoard value cleared
            in
            { updated | notice = Just ("The console recorded " ++ approval ++ ".") }

        Ok (Api.RefusedApproval refusal) ->
            let
                marked =
                    if refusal.status == 409 then
                        markGiven issue approval
                            (Maybe.withDefault { by = "someone else", at = "" } refusal.given)
                            cleared

                    else
                        cleared
            in
            { marked | notice = Just (refusalNotice approval refusal) }

        Err Api.Unauthorized ->
            { cleared | notice = Just "The session expired." }

        Err err ->
            { cleared | notice = Just (approvalFailure issue approval err) }


{-| Mark one approval given by the person and time the console named. The rest
of the board stays as it was.
-}
markGiven : String -> String -> { by : String, at : String } -> Model -> Model
markGiven issue approval given model =
    { model
        | board =
            case model.board of
                BoardLoaded value ->
                    BoardLoaded (replaceApproval issue approval given value)

                BoardStale stale ->
                    BoardStale { stale | data = Maybe.map (replaceApproval issue approval given) stale.data }

                _ ->
                    model.board
    }


replaceApproval : String -> String -> { by : String, at : String } -> Board -> Board
replaceApproval issue approval given value =
    if value.workflow == issue then
        { value
            | approvals =
                List.map
                    (\declared ->
                        if declared.id == approval then
                            { declared | given = Just given, reached = True }

                        else
                            declared
                    )
                    value.approvals
        }

    else
        value


refusalNotice : String -> ApprovalRefusal -> String
refusalNotice approval refusal =
    case refusal.status of
        409 ->
            case refusal.given of
                Just given ->
                    approval ++ " is already given by " ++ given.by ++ " at " ++ given.at ++ "."

                Nothing ->
                    "The console refused the approval (HTTP 409): "
                        ++ (if String.isEmpty refusal.message then
                                "it is already given."

                            else
                                refusal.message
                           )

        404 ->
            if List.isEmpty refusal.declared then
                "The console refused the approval (HTTP 404): "
                    ++ (if String.isEmpty refusal.message then
                            "the catalogue does not declare it."

                        else
                            refusal.message
                       )

            else
                "The console refused the approval (HTTP 404): the catalogue declares "
                    ++ String.join ", " refusal.declared
                    ++ "."

        status ->
            "The console refused the approval (HTTP "
                ++ String.fromInt status
                ++ "): "
                ++ (if String.isEmpty refusal.message then
                        "it gave no message."

                    else
                        refusal.message
                   )


approvalFailure : String -> String -> Api.Error -> String
approvalFailure issue approval err =
    let
        route =
            Api.deliveryApprovalRoute issue approval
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
