module Mnemo.RunControl exposing
    ( Availability(..)
    , Outcome(..)
    , Phase(..)
    , RerunRequest
    , RetryRequest
    , State
    , Target(..)
    , answerDecoder
    , begin
    , controlRoute
    , finish
    , initial
    , isSending
    , outcomeFrom
    , phaseFor
    , requeueAvailability
    , requeueSemantics
    , retryAvailability
    , retryRequest
    , retryRoute
    , rerunRequest
    , rerunRoute
    , stepAvailability
    , targetKey
    , writeSpaceHint
    )

{-| The two reruns of `mnemo-step-run-actions`, as pure rules: whether the
step panel offers **Rerun step** and the run header **Put back in queue**, the
request each sends to the console's `POST /api/runs/<run>/rerun`, and what the
console answered. Nothing here sends a request or changes a status; the page
shows only the console's answer.
-}

import Json.Decode as D
import Json.Encode as E
import Mnemo.Decode as Decode
import Url


{-| What a rerun names: one step of the run, or its last failed step.
-}
type Target
    = RerunStep String
    | NegotiateStep String
    | RetryStep String
    | RerunLastFailed
    | CancelRun
    | ResumeRun


{-| One key per target, so the step panel and the run header keep their own
answer apart.
-}
targetKey : Target -> String
targetKey target =
    case target of
        RerunStep step ->
            "step:" ++ step

        NegotiateStep step ->
            "negotiate:" ++ step

        RetryStep step ->
            "retry:" ++ step

        RerunLastFailed ->
            "last-failed"

        CancelRun ->
            "cancel"

        ResumeRun ->
            "resume"


{-| Whether a control is offered: not at all, disabled with the reason, or
enabled.
-}
type Availability
    = Absent
    | Disabled String
    | Offered


{-| What the console answered to a rerun: the run it stored and the launch it
started, or its refusal with the status and the reason it gave.
-}
type Outcome
    = Accepted { run : Decode.Run, steps : Maybe (List Decode.Step), launch : Maybe Decode.Launch }
    | Refused { status : Int, message : String }


type Phase
    = Idle
    | Sending
    | Answered Outcome
    | Failed String


{-| The run the controls belong to, the target last pressed and where it is,
and the optional note a person typed. The state is dropped when another run is
selected.
-}
type alias State =
    { run : Maybe String
    , target : Maybe Target
    , phase : Phase
    , note : String
    }


initial : State
initial =
    { run = Nothing, target = Nothing, phase = Idle, note = "" }


{-| The phase of a target on a run: the last answer is shown only beside the
control that asked for it, on the run it was asked for.
-}
phaseFor : String -> Target -> State -> Phase
phaseFor run target state =
    if state.run == Just run && state.target == Just target then
        state.phase

    else
        Idle


isSending : State -> Bool
isSending state =
    state.phase == Sending


begin : String -> Target -> State -> State
begin run target state =
    { state | run = Just run, target = Just target, phase = Sending }


finish : Phase -> State -> State
finish phase state =
    { state | phase = phase }


{-| Rerun step, for the step open in the panel, read from the step's status on
the run's board, not from an older step run: a step a rerun reopened is
`pending` again. A step that never ran,
runs, or waits for a person offers nothing; a cancelled run, or a run a
process holds, shows the control disabled with the reason; a missing name
disables it too.
-}
stepAvailability : { runStatus : String, held : Bool, stepStatus : String, by : String } -> Availability
stepAvailability given =
    if not (List.member given.stepStatus [ "failed", "passed" ]) then
        Absent

    else if given.runStatus == "cancelled" then
        Disabled "The run is cancelled: a cancelled run cannot be rerun."

    else if given.held || given.runStatus == "running" then
        Disabled "A process is running this run: pause it or wait for it to stop, then rerun."

    else if String.isEmpty (String.trim given.by) then
        Disabled "Type your name to rerun: every write names who made it."

    else
        Offered


{-| Put back in queue, for the selected run: offered on a failed run only.
-}
requeueAvailability : { runStatus : String, held : Bool, by : String } -> Availability
requeueAvailability given =
    if given.runStatus /= "failed" then
        Absent

    else if given.held then
        Disabled "A process still holds this run: wait for it to stop."

    else if String.isEmpty (String.trim given.by) then
        Disabled "Type your name to put the run back: every write names who made it."

    else
        Offered


{-| Why a `404` refusal of a rerun is most often seen: the console writes only
the space it was started with, whatever space the session reads.
-}
writeSpaceHint : String
writeSpaceHint =
    "The console writes only the space it was started with: a run of another selected space is refused (HTTP 404) and must be rerun from a console started on that space."


{-| What Put back in queue does, said on the page next to the control.
-}
requeueSemantics : String
requeueSemantics =
    "Reruns the last failed step: the console reopens it and the steps after it, then launches the run at once. It is not left waiting in the queue."


{-| The rerun request, as values a test can read: the route, the session's
CSRF header, and the JSON body `{"by", "step"}` or `{"by", "last_failed":
true}`, with `note` when one was typed.
-}
type alias RerunRequest =
    { method : String
    , url : String
    , headers : List ( String, String )
    , body : E.Value
    }


rerunRoute : String -> String
rerunRoute run =
    "/api/runs/" ++ Url.percentEncode run ++ "/rerun"


{-| The console's retry route. It is the form route `POST /runs/<run>/retry`
(the console has no `/api` retry yet, poc-graphos #93): the studio sends the
form fields and asks for JSON with `Accept`, so a refusal is `{"error"}`.
-}
retryRoute : String -> String
retryRoute run =
    "/runs/" ++ Url.percentEncode run ++ "/retry"


{-| The retry request: the route, the session's CSRF header, and the
URL-encoded form `by`, `step` and, when one was typed, `note`.
-}
type alias RetryRequest =
    { method : String
    , url : String
    , headers : List ( String, String )
    , contentType : String
    , body : String
    }


retryRequest : String -> String -> { csrf : String, by : String, note : String } -> RetryRequest
retryRequest run step config =
    let
        note =
            String.trim config.note

        field ( name, value ) =
            name ++ "=" ++ Url.percentEncode value
    in
    { method = "POST"
    , url = retryRoute run
    , headers =
        [ ( "X-CSRF-Token", config.csrf )
        , ( "Accept", "application/json" )
        ]
    , contentType = "application/x-www-form-urlencoded"
    , body =
        ([ ( "by", String.trim config.by ), ( "step", step ) ]
            ++ (if String.isEmpty note then
                    []

                else
                    [ ( "note", note ) ]
               )
        )
            |> List.map field
            |> String.join "&"
    }


{-| Retry with a note, for the failed step of a failed run, read from the
board: a step that did not fail, a run that did not fail, a run a process
holds, or a missing name offers nothing or disables the control.
-}
retryAvailability : { runStatus : String, held : Bool, stepStatus : String, by : String } -> Availability
retryAvailability given =
    if given.stepStatus /= "failed" || given.runStatus /= "failed" then
        Absent

    else if given.held then
        Disabled "A process still holds this run: wait for it to stop, then retry."

    else if String.isEmpty (String.trim given.by) then
        Disabled "Type your name to retry: every write names who made it."

    else
        Offered


{-| The route of a control of the whole run: Stop cancels, Run resumes. -}
controlRoute : Target -> String -> String
controlRoute target run =
    case target of
        CancelRun ->
            "/api/runs/" ++ Url.percentEncode run ++ "/cancel"

        ResumeRun ->
            "/api/runs/" ++ Url.percentEncode run ++ "/resume"

        RetryStep _ ->
            retryRoute run

        _ ->
            rerunRoute run


rerunRequest : String -> Target -> { csrf : String, by : String, note : String } -> RerunRequest
rerunRequest run target config =
    let
        note =
            String.trim config.note

        named what =
            E.object
                (( "by", E.string (String.trim config.by) )
                    :: (what
                            ++ (if String.isEmpty note then
                                    []

                                else
                                    [ ( "note", E.string note ) ]
                               )
                       )
                )
    in
    { method = "POST"
    , url = controlRoute target run
    , headers =
        [ ( "X-CSRF-Token", config.csrf )
        , ( "Accept", "application/json" )
        ]
    , body =
        case target of
            RerunStep step ->
                named [ ( "step", E.string step ) ]

            NegotiateStep step ->
                named [ ( "step", E.string step ) ]

            RetryStep step ->
                named [ ( "step", E.string step ) ]

            RerunLastFailed ->
                named [ ( "last_failed", E.bool True ) ]

            CancelRun ->
                -- The cancel route calls the optional note the reason.
                named []

            ResumeRun ->
                E.object [ ( "by", E.string (String.trim config.by) ) ]
    }


{-| The `200` answer: the run object of `/api/runs/<run>` and the launch when
the console started one.
-}
answerDecoder : D.Decoder Outcome
answerDecoder =
    D.map3 (\run steps launch -> Accepted { run = run, steps = steps, launch = launch })
        (D.field "run" Decode.runDecoder)
        (D.oneOf [ D.map Just (D.field "steps" (D.list Decode.stepDecoder)), D.succeed Nothing ])
        (D.oneOf [ D.field "launch" (D.nullable Decode.launchDecoder), D.succeed Nothing ])


{-| The outcome of a status and a body: a `2xx` is decoded as the answer, any
other status as a refusal carrying the console's `error`, or the status alone
when the body says nothing readable.
-}
outcomeFrom : Int -> String -> Result String Outcome
outcomeFrom status body =
    if status >= 200 && status < 300 then
        D.decodeString answerDecoder body
            |> Result.mapError D.errorToString

    else
        Ok
            (Refused
                { status = status
                , message =
                    case D.decodeString (D.field "error" D.string) body of
                        Ok message ->
                            message

                        Err _ ->
                            String.trim body
                }
            )
