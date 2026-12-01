module Mnemo.Proposal exposing
    ( State(..)
    , active
    , isAcceptProposalGate
    , last
    , message
    , proposal
    , readAt
    , requests
    )

{-| The state of the proposal section and how the run view shows it. A `404`
shows no section at all, another error shows the console's message in its place,
a loaded proposal shows as the console gave it, and the last one stays to be
retried. The gate that asks a person to accept a proposal shows the same
section. The section reads the proposal and writes nothing.
-}

import Mnemo.Decode as Decode exposing (Proposal)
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


{-| Whether a question or gate of the thread is the one that asks a person to
accept the proposal: the `accept-proposal` step of the change's workflow. The
section is shown at that gate, and at no other.
-}
isAcceptProposalGate : Decode.Decision -> Bool
isAcceptProposalGate decision =
    decision.step == "accept-proposal"
