module Mnemo.Proposal exposing
    ( State(..)
    , active
    , last
    , message
    , proposal
    , readAt
    , requests
    )

{-| The state of the proposal section and how the run view shows it. A `404`
shows no section at all, another error shows the console's message in its place,
a loaded proposal shows as the console gave it, and the last one stays to be
retried. The section reads the proposal and writes nothing.
-}

import Mnemo.Decode exposing (Proposal)
import Time


{-| The states of decision 3, plus loading before the first answer.
-}
type State
    = Loading
    | NotFound
    | Loaded { proposal : Proposal, readAt : Time.Posix }
    | Error { message : String, readAt : Time.Posix, last : Maybe Proposal }


{-| The proposal held, whether fresh or the last one kept after a failed read.
-}
proposal : State -> Maybe Proposal
proposal state =
    case state of
        Loaded loaded ->
            Just loaded.proposal

        Error error ->
            error.last

        _ ->
            Nothing


{-| The last proposal kept in the model, so it stays across a later failed read.
-}
last : State -> Maybe Proposal
last =
    proposal


{-| The read time, when one is held.
-}
readAt : State -> Maybe Time.Posix
readAt state =
    case state of
        Loaded loaded ->
            Just loaded.readAt

        Error error ->
            Just error.readAt

        _ ->
            Nothing


{-| The console's message to show in place of the section, for another error
than a `404`.
-}
message : State -> Maybe String
message state =
    case state of
        Error error ->
            Just error.message

        _ ->
            Nothing


{-| The section is shown or refreshed while it holds or last held a proposal. A
`404` shows no section and is not refreshed; the first load is not refreshed
again.
-}
active : State -> Bool
active state =
    case state of
        Loaded _ ->
            True

        Error _ ->
            True

        _ ->
            False


{-| Every request the section can cause, listed so a test can find nothing but
a read. The page's only write, the space selection, is not the section's.
-}
requests : List String
requests =
    [ "GET /api/runs/<run>/proposal" ]
