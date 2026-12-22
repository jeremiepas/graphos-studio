module Mnemo.Approvals exposing
    ( Control(..)
    , ListState(..)
    , Model
    , accept
    , begin
    , blockedReason
    , closeSelect
    , controlFor
    , count
    , data
    , empty
    , fail
    , find
    , finish
    , items
    , notServed
    , noticeFor
    , selectFailed
    )

{-| The To approve view's state (`mnemo-to-approve`): the last answer of
`GET /api/approvals`, and the control of each item while its approval is being
sent. The page repeats what the console says: a failed read keeps the last
answer marked stale, a console without the route says so, and an item is never
shown as approved before the console answered; it leaves the list when the next
read no longer holds it.
-}

import Dict exposing (Dict)
import Mnemo.Api as Api
import Mnemo.ApprovalData exposing (Approval, Approvals)
import Mnemo.Decode as Decode
import Time


type ListState
    = Loading
    | NotServed
    | Loaded { data : Approvals, readAt : Time.Posix }
    | Stale { data : Maybe Approvals, readAt : Time.Posix, notice : String }


{-| The control of one item: waiting for a click, selecting its space, sending the
approval, sent and waiting for the next read, or closed because the console answered `409` (given first elsewhere).
-}
type Control
    = Waiting
    | SelectingSpace
    | Sending
    | Sent
    | GivenElsewhere


type alias Model =
    { list : ListState
    , controls : Dict String Control
    , notices : Dict String String
    }


empty : Model
empty =
    { list = Loading, controls = Dict.empty, notices = Dict.empty }


data : Model -> Maybe Approvals
data model =
    case model.list of
        Loaded loaded ->
            Just loaded.data

        Stale stale ->
            stale.data

        Loading ->
            Nothing

        NotServed ->
            Nothing


items : Model -> List Approval
items model =
    data model |> Maybe.map .items |> Maybe.withDefault []


{-| The count of the nav badge: `Nothing` until a read answered, or when the console has no route.
-}
count : Model -> Maybe Int
count model =
    data model |> Maybe.map (.items >> List.length)


find : String -> Model -> Maybe Approval
find id model =
    List.filter (\item -> item.id == id) (items model) |> List.head


controlFor : String -> Model -> Control
controlFor id model =
    Dict.get id model.controls |> Maybe.withDefault Waiting


noticeFor : String -> Model -> Maybe String
noticeFor id model =
    Dict.get id model.notices


{-| A successful read replaces the answer, unless its `digest` is the one shown: an
unchanged answer redraws nothing. An item that is no longer pending drops its control and notice.
-}
accept : Time.Posix -> Approvals -> Model -> Model
accept readAt answer model =
    let
        pending =
            List.map .id answer.items

        keep id _ =
            List.member id pending

        settled id control =
            List.member id pending && control /= Sent

        cleaned =
            { model
                | controls = Dict.filter settled model.controls
                , notices = Dict.filter (\id _ -> keep id ()) model.notices
            }
    in
    case ( model.list, data model ) of
        ( Loaded _, Just previous ) ->
            if previous.digest /= Nothing && previous.digest == answer.digest then
                cleaned

            else
                { cleaned | list = Loaded { data = answer, readAt = readAt } }

        _ ->
            { cleaned | list = Loaded { data = answer, readAt = readAt } }


fail : Time.Posix -> String -> Model -> Model
fail readAt notice model =
    { model
        | list =
            Stale
                { data = data model
                , readAt =
                    case model.list of
                        Loaded loaded ->
                            loaded.readAt

                        Stale stale ->
                            stale.readAt

                        _ ->
                            readAt
                , notice = notice
                }
    }


notServed : Model -> Model
notServed model =
    { model | list = NotServed, controls = Dict.empty, notices = Dict.empty }


{-| Why a click on Approve sends nothing, when it sends nothing: the name is empty,
the item is being sent, closed, or its descriptor says it is not available.
-}
blockedReason : String -> Approval -> Model -> Maybe String
blockedReason by item model =
    if not item.approve.available then
        Just (Maybe.withDefault "The console says this approval cannot be given from here." item.approve.reason)

    else if controlFor item.id model /= Waiting then
        Just "This approval is being sent or is closed."

    else if String.isEmpty (String.trim by) then
        Just "Type your name first."

    else
        Nothing


begin : Bool -> String -> Model -> Model
begin selecting id model =
    { model
        | controls =
            Dict.insert id
                (if selecting then
                    SelectingSpace

                 else
                    Sending
                )
                model.controls
        , notices = Dict.remove id model.notices
    }


{-| The space was selected: the approval itself goes next.
-}
closeSelect : String -> Model -> Model
closeSelect id model =
    { model | controls = Dict.insert id Sending model.controls }


selectFailed : String -> String -> Model -> Model
selectFailed id message model =
    { model
        | controls = Dict.remove id model.controls
        , notices = Dict.insert id message model.notices
    }


{-| Record what the console answered to the approval. `2xx` closes nothing by
itself: the next read drops the item. A `409` closes the control; any other
refusal re-opens it with the console's message next to the button.
-}
finish : String -> Result Api.Error Api.WriteOutcomeOf -> Model -> Model
finish id result model =
    case result of
        Ok Api.WriteDone ->
            { model
                | controls = Dict.insert id Sent model.controls
                , notices = Dict.insert id "The console recorded the approval. Reading the list again." model.notices
            }

        Ok (Api.WriteRefused refusal) ->
            { model
                | controls =
                    if refusal.status == 409 then
                        Dict.insert id GivenElsewhere model.controls

                    else
                        Dict.remove id model.controls
                , notices = Dict.insert id (refusalText refusal) model.notices
            }

        Err Api.Unauthorized ->
            { model
                | controls = Dict.remove id model.controls
                , notices = Dict.insert id "The session expired." model.notices
            }

        Err err ->
            { model
                | controls = Dict.remove id model.controls
                , notices = Dict.insert id (failureText err) model.notices
            }


refusalText : Decode.ApprovalRefusal -> String
refusalText refusal =
    let
        message =
            if String.isEmpty refusal.message then
                "it gave no message."

            else
                refusal.message
    in
    case ( refusal.status, refusal.given ) of
        ( 409, Just given ) ->
            "Already given by " ++ given.by ++ " at " ++ given.at ++ " (HTTP 409)."

        ( 409, Nothing ) ->
            "The console refused the approval (HTTP 409): " ++ message

        ( status, _ ) ->
            "The console refused the approval (HTTP " ++ String.fromInt status ++ "): " ++ message


failureText : Api.Error -> String
failureText err =
    case err of
        Api.Unauthorized ->
            "The session expired."

        Api.NotFound ->
            "404 from the approval route."

        Api.BadStatus code ->
            "HTTP " ++ String.fromInt code ++ " from the approval route."

        Api.BadBody message ->
            "The answer did not decode: " ++ message

        Api.Network ->
            "The console is unreachable."
