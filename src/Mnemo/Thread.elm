module Mnemo.Thread exposing
    ( State
    , TextItem
    , Texts
    , ThreadStep
    , WriteState(..)
    , decisionKindText
    , inboxFor
    , initial
    , paths
    , requests
    , stepsOf
    , texts
    )

{-| The conversation thread of the run the person follows (`mnemo-new-proposal`,
design decisions 4 and 5): its steps in workflow order, the question or gate
each waiting step holds, and the brainstorm and proposal texts a step output
names. The page reads the steps from the run it already polls and joins the
inbox items whose `run` is that run.
-}

import Dict exposing (Dict)
import Mnemo.Decode exposing (Decision, DecisionKind(..), Step, StepRunDetail, Write)


type alias State =
    { inbox : List Decision
    , notice : Maybe String
    , stepRuns : Dict String StepRunDetail
    , drafts : Dict String (Dict String String)
    , writes : Dict String WriteState
    }


type WriteState
    = WriteIdle
    | WriteSending
    | WriteDone Write
    | WriteFailed String


initial : State
initial =
    { inbox = []
    , notice = Nothing
    , stepRuns = Dict.empty
    , drafts = Dict.empty
    , writes = Dict.empty
    }


{-| Every non-`GET` request the thread can produce: an answer and an approval
on the console's own inbox paths. It never cancels, resumes or retries a run,
which `mnemo-workbench` requires.
-}
requests : List String
requests =
    [ "POST /inbox/<step-run>/answer"
    , "POST /inbox/<step-run>/approve"
    ]


{-| The word the thread shows for the kind of item a step waits on. -}
decisionKindText : DecisionKind -> String
decisionKindText kind =
    case kind of
        Question ->
            "Question"

        Approval ->
            "Approval"


{-| The inbox items of one run, oldest first as the console gives them. -}
inboxFor : String -> List Decision -> List Decision
inboxFor run items =
    List.filter (\item -> item.run == run) items


{-| One step of the thread: its identifier, its status as the run reports it,
and the question or gate it waits on, when the inbox holds one for it. A step
is shown as waiting when its status is `waiting` or when a question or gate
names it, so the view never has to guess from a colour. -}
type alias ThreadStep =
    { id : String
    , status : String
    , reason : Maybe String
    , waiting : Bool
    , decision : Maybe Decision
    }


stepsOf : List Step -> List Decision -> List ThreadStep
stepsOf steps decisions =
    List.map
        (\step ->
            let
                decision =
                    List.filter (\item -> item.step == step.id) decisions
                        |> List.head
            in
            { id = step.id
            , status = step.status
            , reason = step.reason
            , waiting = decision /= Nothing || step.status == "waiting"
            , decision = decision
            }
        )
        steps


{-| A text the thread shows, as the console wrote it: the path the output named
and the body after it. -}
type alias TextItem =
    { path : String
    , body : String
    }


type alias Texts =
    { brainstorm : Maybe TextItem
    , proposal : Maybe TextItem
    }


{-| The brainstorm and the proposal from the step-run outputs of the run. An
output names a file when it carries `brainstorm.md` or `proposal.md`; the text
after the first `: ` or newline is the body the thread shows read-only. Until
an output names one, the thread says it is not written yet.
-}
texts : Dict String StepRunDetail -> Texts
texts stepRuns =
    let
        outputs =
            Dict.values stepRuns
                |> List.filterMap .output

        find name =
            List.filter (\output -> String.contains name output) outputs
                |> List.head
                |> Maybe.map (textItem name)
    in
    { brainstorm = find "brainstorm.md"
    , proposal = find "proposal.md"
    }


textItem : String -> String -> TextItem
textItem name output =
    let
        ( beforeColon, afterColon ) =
            splitOnce ": " output

        ( beforeLine, afterLine ) =
            splitOnce "\n" output
    in
    if String.contains name beforeColon then
        { path = beforeColon, body = afterColon }

    else if String.contains name beforeLine then
        { path = beforeLine, body = afterLine }

    else
        { path = name, body = output }


splitOnce : String -> String -> ( String, String )
splitOnce separator text =
    case String.indexes separator text |> List.head of
        Nothing ->
            ( text, "" )

        Just index ->
            ( String.left index text
            , String.dropLeft (index + String.length separator) text
            )


{-| The paths of the texts the thread holds, for the view and its tests. -}
paths : Texts -> List String
paths found =
    List.filterMap (\item -> Maybe.map .path item) [ found.brainstorm, found.proposal ]
