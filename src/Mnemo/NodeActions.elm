module Mnemo.NodeActions exposing (Action(..), actionsFor, help, label)

{-| The actions the rail of the node view offers, as a pure rule over the run,
the step, its step runs and the inbox the page already holds. Nothing here
renders or sends a request: `Mnemo.NodeView` draws the list and `Mnemo.State`
sends it.

The order is fixed (Stop, Run, Rerun, Retry, Accept or Answer, Negotiate, Debug) and an
action the rules do not allow is not shown. An unknown status allows Debug only,
so a console the page does not understand never offers a write.

-}

import Mnemo.Decode as Decode
import Set exposing (Set)


{-| One action of the rail. Accept and Answer are the two names of the decision
action, chosen by the kind of the waiting item. -}
type Action
    = Stop
    | Run
    | Rerun
    | Retry
    | Accept
    | Answer
    | Negotiate
    | Debug


{-| The actions to show for a node, in their fixed order. -}
actionsFor : Decode.Run -> Decode.Step -> List Decode.StepRun -> List Decode.Decision -> Set String -> List Action
actionsFor run step stepRuns decisions decided =
    if not (knownRunStatus run.status) || not (knownStepStatus step.status) then
        [ Debug ]

    else
        let
            latestStatus =
                stepRuns
                    |> List.reverse
                    |> List.head
                    |> Maybe.map .status

            rerunAllowed =
                (latestStatus == Just "passed" || latestStatus == Just "failed")
                    && run.status
                    /= "cancelled"

            retryAllowed =
                latestStatus == Just "failed" && step.status == "failed" && run.status == "failed"

            decision =
                waitingDecision run step decisions

            runAllowed =
                (List.member run.status [ "stopped", "abandoned" ]
                    && not (List.member step.status [ "passed", "failed", "skipped" ])
                )
                    || (Set.member step.id decided
                            && step.status
                            == "waiting"
                            && not run.held
                       )

            stopAllowed =
                List.member step.status [ "running", "waiting" ]
                    && not (List.member run.status [ "passed", "failed", "cancelled" ])
        in
        List.filterMap identity
            [ if stopAllowed then
                Just Stop

              else
                Nothing
            , if runAllowed then
                Just Run

              else
                Nothing
            , if rerunAllowed then
                Just Rerun

              else
                Nothing
            , if retryAllowed then
                Just Retry

              else
                Nothing
            , case decision of
                Just item ->
                    if item.kind == Decode.Approval then
                        Just Accept

                    else
                        Just Answer

                Nothing ->
                    Nothing
            , if rerunAllowed then
                Just Negotiate

              else
                Nothing
            , Just Debug
            ]


{-| The waiting item of the inbox that decides this step, if any. -}
waitingDecision : Decode.Run -> Decode.Step -> List Decode.Decision -> Maybe Decode.Decision
waitingDecision run step decisions =
    List.head
        (List.filter
            (\item ->
                item.step == step.id && (item.run == run.key || String.isEmpty item.run)
            )
            decisions
        )


{-| The run statuses the page understands. A run status outside it allows no
action but Debug. -}
knownRunStatus : String -> Bool
knownRunStatus status =
    List.member status
        [ "running"
        , "waiting"
        , "queued"
        , "stopped"
        , "abandoned"
        , "passed"
        , "failed"
        , "cancelled"
        ]


{-| The step statuses the page understands. A step status outside it allows no
action but Debug. -}
knownStepStatus : String -> Bool
knownStepStatus status =
    List.member status
        [ "pending"
        , "running"
        , "waiting"
        , "queued"
        , "passed"
        , "failed"
        , "skipped"
        ]


{-| The text of the button. -}
label : Action -> String
label action =
    case action of
        Stop ->
            "Stop"

        Run ->
            "Run"

        Rerun ->
            "Rerun"

        Retry ->
            "Retry with a note"

        Accept ->
            "Accept"

        Answer ->
            "Answer"

        Negotiate ->
            "Negotiate"

        Debug ->
            "Debug"


{-| The help text shown with the button, so the effect of the action is read
before it is pressed. -}
help : Action -> String
help action =
    case action of
        Stop ->
            "Cancels the whole run, not the step alone."

        Run ->
            "Resumes the run: every step that is ready starts again."

        Rerun ->
            "Reopens the step and the steps that depend on it, then launches the run."

        Retry ->
            "Gives the failed step one more attempt that is told your note, then resumes the run from that step."

        Accept ->
            "Records your approval of this step."

        Answer ->
            "Records your answer to this step."

        Negotiate ->
            "Sends the step back with a note that says what to do differently."

        Debug ->
            "Shows the step's dependencies and its dialog with the model."
