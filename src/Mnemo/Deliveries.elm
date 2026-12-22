module Mnemo.Deliveries exposing
    ( BoardState(..)
    , Control(..)
    , Counts
    , ListState(..)
    , Model
    , RowText
    , accept
    , acceptBoard
    , approvalText
    , begin
    , board
    , boardFail
    , boardGone
    , canApprove
    , controlFor
    , counts
    , data
    , deliveryFor
    , empty
    , fail
    , filtered
    , finish
    , isClosed
    , isDone
    , isMoving
    , isSending
    , linearText
    , list
    , modelFor
    , notServed
    , ordered
    , rowApprovalText
    , rowText
    , selected
    , startBoard
    , stepText
    , waitingCount
    , waitsForPerson
    , who
    )

{-| The Deliveries view's state: the deliveries of the selected space, the
board of one, and the approval of an approval the board reached. The page
repeats what the console says: a failed read keeps the last answer marked
stale, a console that does not serve `/api/deliveries` says "not served", no
board is shown before its read answered, and no approval is shown as given
before the console said so.

The pure functions of the list (the rule that a delivery waits for a person,
the row order and the filter counts) live here so the view and the tests read
the same rule.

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


{-| The board of the selected delivery: none, being read, read, stale with its
last answer kept, or gone because the console answered `404`.
-}
type BoardState
    = NoBoard
    | BoardLoading
    | BoardLoaded Board
    | BoardStale { data : Maybe Board, notice : String }
    | BoardGone String


type alias Model =
    { list : ListState
    , board : BoardState
    , selected : Maybe String
    , controls : Dict.Dict String Control
    , notice : Maybe String
    }


{-| One approval control: waiting for a click, being posted, or closed because
the console answered `409` that someone else gave it first. It is never shown as
done before the console answered `200`.
-}
type Control
    = Waiting
    | Sending
    | GivenElsewhere


{-| What the filter offers and how many rows each choice would show. `moving`
is every delivery that is neither waiting for a person nor done.
-}
type alias Counts =
    { all : Int
    , waiting : Int
    , moving : Int
    , done : Int
    }


empty : Model
empty =
    { list = Loading
    , board = NoBoard
    , selected = Nothing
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


{-| The last list the page holds, whether fresh or kept stale.
-}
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


{-| One delivery of the last list, by its issue. The board does not carry the
step's `model`; the page reads it from the row it selected.
-}
deliveryFor : String -> Model -> Maybe Delivery
deliveryFor issue model =
    data model.list
        |> Maybe.andThen
            (\answer ->
                List.filter (\delivery -> delivery.workflow == issue) answer.deliveries
                    |> List.head
            )


modelFor : String -> Model -> Maybe String
modelFor issue model =
    Maybe.andThen .model (deliveryFor issue model)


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


{-| The console answered `404` for the selected delivery: the space no longer
holds it, so the selection is cleared and the detail column keeps the message.
-}
boardGone : String -> Model -> Model
boardGone notice model =
    { model | board = BoardGone notice, selected = Nothing, controls = Dict.empty, notice = Nothing }


{-| A delivery waits for a person when its current step is a human step, or when
one of its approvals is pending and gates the current step. Both facts come
from the list answer; the order of the steps is not needed.
-}
waitsForPerson : Delivery -> Bool
waitsForPerson delivery =
    delivery.model
        == Just "human"
        || List.any
            (\approval ->
                approval.given == Nothing && Just approval.gates == delivery.current
            )
            delivery.approvals


isDone : Delivery -> Bool
isDone delivery =
    delivery.current == Nothing


isMoving : Delivery -> Bool
isMoving delivery =
    not (isDone delivery) && not (waitsForPerson delivery)


{-| The rows in the order the page shows them: waiting for a person first, then
the other deliveries not done, then the done ones, each by issue.
-}
ordered : List Delivery -> List Delivery
ordered deliveries =
    List.sortBy orderKey deliveries


orderKey : Delivery -> ( Int, String )
orderKey delivery =
    ( if waitsForPerson delivery then
        0

      else if isDone delivery then
        2

      else
        1
    , delivery.workflow
    )


{-| The rows a filter would show. It hides rows only: the list and the poll are
unchanged.
-}
filtered : String -> List Delivery -> List Delivery
filtered key deliveries =
    case key of
        "waiting" ->
            List.filter waitsForPerson deliveries

        "moving" ->
            List.filter isMoving deliveries

        "done" ->
            List.filter isDone deliveries

        _ ->
            deliveries


counts : List Delivery -> Counts
counts deliveries =
    { all = List.length deliveries
    , waiting = List.length (List.filter waitsForPerson deliveries)
    , moving = List.length (List.filter isMoving deliveries)
    , done = List.length (List.filter isDone deliveries)
    }


{-| How many deliveries wait for a person, once the list has been read. A list
that is still loading, or one the console does not serve, has no count.
-}
waitingCount : Model -> Maybe Int
waitingCount model =
    Maybe.map (\answer -> (counts answer.deliveries).waiting) (data model.list)


linearText : Delivery -> String
linearText delivery =
    case delivery.linear of
        Just state ->
            state

        Nothing ->
            "not synced"


stepText : Delivery -> String
stepText delivery =
    Maybe.withDefault "done" delivery.current


{-| Who does the current step: a person for a human step, otherwise the model
the list names.
-}
who : Delivery -> String
who delivery =
    if delivery.model == Just "human" then
        "a person"

    else
        Maybe.withDefault "an agent" delivery.model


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


{-| The same on a list row, where the time is left to the board.
-}
rowApprovalText : DeclaredApproval -> String
rowApprovalText approval =
    case approval.given of
        Just given ->
            approval.id ++ " given by " ++ given.by

        Nothing ->
            approval.id ++ " pending"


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
    { linear = linearText delivery
    , step = stepText delivery
    , counts = String.fromInt delivery.done ++ " of " ++ String.fromInt delivery.total
    , prs =
        if List.isEmpty delivery.prs then
            "none"

        else
            String.join ", " delivery.prs
    , blockers = String.fromInt (List.length delivery.blockers)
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


{-| A `409` closed the control: the console named who gave the approval first,
so the page offers no second post. The board keeps the approval pending until a
read returns it given.
-}
isClosed : String -> String -> Model -> Bool
isClosed issue approval model =
    controlFor issue approval model == GivenElsewhere


{-| One click sends one write: an approval already being posted is not posted
again.
-}
begin : String -> String -> Model -> Model
begin issue approval model =
    if controlFor issue approval model == Waiting then
        { model | controls = Dict.insert (controlKey issue approval) Sending model.controls }

    else
        model


{-| Record what the console answered. A `200` replaces the board with the one
the console recorded; a `409` keeps the board, closes the control and shows who
the console named; a `404` keeps the board and names the declared approvals. An
approval is never shown as given before this answer.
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
                answered =
                    if refusal.status == 409 then
                        { cleared
                            | controls =
                                Dict.insert (controlKey issue approval) GivenElsewhere cleared.controls
                        }

                    else
                        cleared
            in
            { answered | notice = Just (refusalNotice approval refusal) }

        Err Api.Unauthorized ->
            { cleared | notice = Just "The session expired." }

        Err err ->
            { cleared | notice = Just (approvalFailure issue approval err) }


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
