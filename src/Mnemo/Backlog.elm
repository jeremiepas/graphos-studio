module Mnemo.Backlog exposing
    ( ListState(..)
    , Model
    , Outcome(..)
    , accept
    , actionBlocked
    , begin
    , count
    , data
    , empty
    , fail
    , finish
    , missingParams
    , notServed
    , paramValue
    , params
    , reset
    , sending
    , setParam
    )

{-| The Backlog view's state (`mnemo-backlog`): the last answer of
`GET /api/workflows/backlog`, the filter, the parameters typed per row, and the
outcome of the last Start or Queue of each row. The page repeats what the
console says: a failed read keeps the last answer marked stale, a console
without the route says so, and a row is never shown as started before the
console answered `202`; it leaves the list when the next read no longer holds
it.
-}

import Dict exposing (Dict)
import Mnemo.Api as Api
import Mnemo.BacklogData as Data exposing (Backlog, Filter, Item)
import Time


type ListState
    = Loading
    | NotServed
    | Loaded { data : Backlog, readAt : Time.Posix }
    | Stale { data : Maybe Backlog, readAt : Time.Posix, notice : String }


{-| What the console answered to the last Start or Queue of a row.
-}
type Outcome
    = Working Bool
    | Done { run : String, queued : Bool, launched : Bool }
    | Refusal { status : Int, message : String, live : Maybe String }
    | Unreached String


type alias Model =
    { list : ListState
    , filter : Filter
    , params : Dict ( String, String ) String
    , outcomes : Dict String Outcome
    }


empty : Model
empty =
    { list = Loading
    , filter = Data.NeverStarted
    , params = Dict.empty
    , outcomes = Dict.empty
    }


{-| A space change drops what was read and typed, and keeps the person's filter.
-}
reset : Model -> Model
reset model =
    { empty | filter = model.filter }


data : Model -> Maybe Backlog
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


{-| The count of the nav entry: the workflows never started, whatever the
filter. `Nothing` until a read answered, or when the console has no route.
-}
count : Model -> Maybe Int
count model =
    data model |> Maybe.map (.counts >> .neverStarted)


accept : Time.Posix -> Backlog -> Model -> Model
accept readAt answer model =
    case ( model.list, data model ) of
        ( Loaded _, Just previous ) ->
            if previous.digest /= Nothing && previous.digest == answer.digest then
                model

            else
                { model | list = Loaded { data = answer, readAt = readAt } }

        _ ->
            { model | list = Loaded { data = answer, readAt = readAt } }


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
    { model | list = NotServed, outcomes = Dict.empty }


paramValue : String -> String -> Model -> String
paramValue workflow name model =
    Dict.get ( workflow, name ) model.params |> Maybe.withDefault ""


setParam : String -> String -> String -> Model -> Model
setParam workflow name value model =
    { model | params = Dict.insert ( workflow, name ) value model.params }


{-| The parameters of a row, in the order the workflow declares them, with the
value typed or empty.
-}
params : Item -> Model -> List ( String, String )
params item model =
    List.map (\name -> ( name, paramValue item.workflow name model )) item.params


missingParams : Item -> Model -> List String
missingParams item model =
    params item model
        |> List.filter (\( _, value ) -> String.isEmpty (String.trim value))
        |> List.map Tuple.first


sending : String -> Model -> Bool
sending workflow model =
    case Dict.get workflow model.outcomes of
        Just (Working _) ->
            True

        _ ->
            False


{-| Why Start and Queue send nothing, when they send nothing: the console says
the workflow cannot start, a prerequisite has not passed, a write is in flight,
the name is empty, or a parameter is blank.
-}
actionBlocked : String -> Item -> Model -> Maybe String
actionBlocked by item model =
    if not item.available then
        Just (Maybe.withDefault "The console says this workflow cannot be started." item.reason)

    else if item.blocked then
        Just (Maybe.withDefault "Blocked by a prerequisite." (Data.blockedText item |> Maybe.map (\text -> String.toUpper (String.left 1 text) ++ String.dropLeft 1 text ++ ".")))

    else if sending item.workflow model then
        Just "A start is being sent."

    else if String.isEmpty (String.trim by) then
        Just "Type your name first."

    else
        case missingParams item model of
            [] ->
                Nothing

            missing ->
                Just ("Fill " ++ String.join ", " missing ++ " first.")


begin : String -> Bool -> Model -> Model
begin workflow queue model =
    { model | outcomes = Dict.insert workflow (Working queue) model.outcomes }


{-| Record what the console answered. A `202` is not a start of the page's own
making: the row stays until the next read no longer holds it.
-}
finish : String -> Bool -> Result Api.Error Api.BacklogOutcome -> Model -> Model
finish workflow queue result model =
    let
        put outcome =
            { model | outcomes = Dict.insert workflow outcome model.outcomes }
    in
    case result of
        Ok (Api.BacklogAccepted started) ->
            put (Done { run = started.run, queued = queue, launched = started.launched })

        Ok (Api.BacklogRefused refusal) ->
            put (Refusal { status = refusal.status, message = refusal.message, live = refusal.key })

        Err Api.Unauthorized ->
            put (Unreached "The session expired.")

        Err Api.NotFound ->
            put (Unreached "404 from /api/runs.")

        Err (Api.BadStatus code) ->
            put (Unreached ("HTTP " ++ String.fromInt code ++ " from /api/runs."))

        Err (Api.BadBody message) ->
            put (Unreached ("The answer did not decode: " ++ message))

        Err Api.Network ->
            put (Unreached "The console is unreachable.")
