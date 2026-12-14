module Mnemo.Status exposing (Tone(..), label, ofRun, tone, toneKey)

{-| The colours a status maps to, from the design system's existing tokens.
Every colour is accompanied by its text label, so status is never colour alone.
-}


type Tone
    = Success
    | Danger
    | Warning
    | Accent
    | Muted


tone : String -> Tone
tone status =
    case status of
        "passed" ->
            Success

        "failed" ->
            Danger

        "running" ->
            Accent

        "waiting" ->
            Warning

        "queued" ->
            Warning

        "pending" ->
            Muted

        "skipped" ->
            Muted

        _ ->
            Muted


{-| The status a run is shown with: a run the store keeps `stopped` by
`queued` waits for a worker or a slot, and reads `queued`, as does a console
that answers the status `queued` itself. Every other run keeps its status.
-}
ofRun : String -> Maybe String -> String
ofRun status stoppedBy =
    if status == "stopped" && stoppedBy == Just "queued" then
        "queued"

    else
        status


label : String -> String
label status =
    if String.isEmpty status then
        "unknown"

    else
        status


toneKey : Tone -> String
toneKey value =
    case value of
        Success ->
            "success"

        Danger ->
            "danger"

        Warning ->
            "warning"

        Accent ->
            "accent"

        Muted ->
            "muted"
