module Mnemo.NewProposal exposing
    ( StartState(..)
    , State
    , chosenEntry
    , fieldsFor
    , initial
    , orderedWorkflows
    , requests
    , startParams
    , startReady
    , suggestName
    )

{-| The New proposal panel's state and its pure rules (`mnemo-new-proposal`,
design decisions 2 and 3): the startable workflows in the console's order with
the unavailable ones last, the kebab-case name suggested from the prompt, and
the fields the chosen workflow's parameters draw.

The start itself is never optimistic (decision 7): `StartState` holds what the
console answered, and the view changes only when `GotStart` arrives.
-}

import Dict exposing (Dict)
import Mnemo.Decode exposing (Refusal, StartAnswer, WorkflowEntry)


{-| What the panel knows about the last start: nothing sent, one write in
flight, the console's `202` (and its run), its refusal, or no answer at all. -}
type StartState
    = Idle
    | Sending
    | Accepted StartAnswer
    | Refused Refusal
    | Failed String


type alias State =
    { workflows : List WorkflowEntry
    , loaded : Bool
    , notServed : Bool
    , notice : Maybe String
    , chosen : Maybe String
    , prompt : String
    , params : Dict String String
    , by : String
    , start : StartState
    }


initial : State
initial =
    { workflows = []
    , loaded = False
    , notServed = False
    , notice = Nothing
    , chosen = Nothing
    , prompt = ""
    , params = Dict.empty
    , by = ""
    , start = Idle
    }


{-| Every non-`GET` request the panel can produce. The page starts a run and
nothing else: it never cancels, resumes or retries one (`mnemo-workbench`, *A
start or an answer is refused*).
-}
requests : List String
requests =
    [ "POST /api/runs" ]


{-| The console's configuration order, with the workflows a person may start
first and the ones it would refuse, with their reason, after them. The order
inside each group is the one the console gives. -}
orderedWorkflows : List WorkflowEntry -> List WorkflowEntry
orderedWorkflows entries =
    let
        ( available, unavailable ) =
            List.partition .available entries
    in
    available ++ unavailable


chosenEntry : State -> Maybe WorkflowEntry
chosenEntry state =
    state.chosen
        |> Maybe.andThen
            (\name -> List.filter (\entry -> entry.workflow == name) state.workflows |> List.head)


{-| The fields the chosen workflow's parameters draw, filled from the prompt:
`change` with the suggested kebab-case name, `idea` with the prompt for a
workflow that asks for an idea (`openspec-release`), `topic` with the prompt
for one that asks for a topic (`mnemo-plan`), every other parameter empty. -}
fieldsFor : { params : List String, prompt : String } -> Dict String String
fieldsFor config =
    let
        fill name =
            case name of
                "change" ->
                    suggestName config.prompt

                "idea" ->
                    if List.member "idea" config.params then
                        config.prompt

                    else
                        ""

                "topic" ->
                    if List.member "topic" config.params then
                        config.prompt

                    else

                        ""

                _ ->
                    ""
    in
    config.params
        |> List.map (\name -> ( name, fill name ))
        |> Dict.fromList


{-| A kebab-case change name from the prompt: lower-case ASCII letters, digits
and single hyphens, no leading or trailing hyphen and no repeated hyphen. -}
suggestName : String -> String
suggestName prompt =
    prompt
        |> String.toLower
        |> String.toList
        |> List.foldl step ( False, [] )
        |> Tuple.second
        |> List.reverse
        |> String.fromList
        |> dropTrailingHyphen


step : Char -> ( Bool, List Char ) -> ( Bool, List Char )
step char ( previousHyphen, reversed ) =
    if keeps char then
        ( False, char :: reversed )

    else if previousHyphen || List.isEmpty reversed then
        ( True, reversed )

    else
        ( True, '-' :: reversed )


keeps : Char -> Bool
keeps char =
    (char >= 'a' && char <= 'z') || (char >= '0' && char <= '9')


dropTrailingHyphen : String -> String
dropTrailingHyphen name =
    if String.endsWith "-" name then
        String.dropRight 1 name

    else
        name


{-| The start's parameters, in the order the workflow declares them, with the
value the person typed or left empty. The console validates them; the page
only refuses to post a blank one. -}
startParams : State -> List ( String, String )
startParams state =
    case chosenEntry state of
        Nothing ->
            []

        Just entry ->
            List.map (\name -> ( name, Maybe.withDefault "" (Dict.get name state.params) )) entry.params


{-| A start is ready when a workflow is chosen and available, every declared
parameter is filled, the person typed a name and no write is in flight. -}
startReady : State -> Bool
startReady state =
    not (isSending state.start)
        && not (String.isEmpty (String.trim state.by))
        && (case chosenEntry state of
                Nothing ->
                    False

                Just entry ->
                    entry.available
                        && List.all
                            (\name ->
                                Maybe.withDefault "" (Dict.get name state.params)
                                    |> String.trim
                                    |> String.isEmpty
                                    |> not
                            )
                            entry.params
           )


isSending : StartState -> Bool
isSending start =
    case start of
        Sending ->
            True

        _ ->
            False
