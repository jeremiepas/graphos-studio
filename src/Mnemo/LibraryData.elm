module Mnemo.LibraryData exposing
    ( Candidate
    , Dependent
    , Listing
    , Outcome(..)
    , Proposal
    , Release
    , Status(..)
    , Watched
    , approveBody
    , lenientProposals
    , listingDecoder
    , outcomeFromResponse
    , proposalDecoder
    , pullRequestUrl
    , refuseBody
    , releaseUrl
    , startFailed
    , statusLabel
    , waiting
    )

{-| The shapes of the library proposal routes of the console (poc-graphos
`library-refactor-proposals`, #141, console API v6). When a watched Haskell
library publishes a release, mnemo lists the code of a dependent that the
library now replaces (the candidates), generates the OpenSpec change
`use-<lib>-<version>` and its `dev-<change>` workflow with a draft pull request,
and records a proposal. A person approves it (the console then starts the dev
workflow) or refuses it with a reason.

The decoders are tolerant: only `id`, `library`, `dependent` and `status` are
needed, a missing list is empty, a missing text is `Nothing`, and a status the
studio does not know is kept as text and never offered a control. Nothing here
sends anything.

-}

import Json.Decode as D exposing (Decoder)
import Json.Encode as E


type Status
    = Proposed
    | NoCandidate
    | Approved
    | Refused
    | Failed
    | OtherStatus String


{-| The release a proposal is about: its tag, its version, its commit and the
address of its GitHub release page.
-}
type alias Release =
    { tag : String
    , version : Maybe String
    , commit : Maybe String
    , url : Maybe String
    }


{-| A piece of the dependent's code that the library replaces: its file, the
symbols in it, what replaces them, the differences to mind, the risk the
analysis gave and the tests that cover it.
-}
type alias Candidate =
    { file : String
    , symbols : List String
    , replacement : String
    , differences : Maybe String
    , risk : Maybe String
    , tests : List String
    }


type alias Proposal =
    { id : String
    , space : Maybe String
    , run : Maybe String
    , library : String
    , libraryRepo : Maybe String
    , release : Release
    , dependent : String
    , dependentRepo : Maybe String
    , status : Status
    , change : Maybe String
    , workflow : Maybe String
    , slices : Maybe String
    , candidates : List Candidate
    , summary : Maybe String
    , branch : Maybe String
    , pullRequest : Maybe String
    , failure : Maybe String
    , checkedAt : Maybe String
    , decidedBy : Maybe String
    , decidedAt : Maybe String
    , reason : Maybe String
    , startedAt : Maybe String
    , startOutput : Maybe String
    , startError : Maybe String
    }


type alias Dependent =
    { name : String
    , repo : Maybe String
    , path : Maybe String
    , overlaps : List String
    }


{-| A library the space watches, with the projects that declare it.
-}
type alias Watched =
    { name : String
    , repo : Maybe String
    , pin : Maybe String
    , since : Maybe String
    , dependents : List Dependent
    }


{-| `GET /api/library-proposals`: the watched libraries of the space, the
count per status and the proposals.
-}
type alias Listing =
    { space : Maybe String
    , watched : List Watched
    , counts : List ( String, Int )
    , proposals : List Proposal
    }


{-| What an approve or a refuse answered, by status: `200` the decided
proposal; `409` the proposal already decided; `502` the approval recorded but
the start of the dev workflow failed (approving again retries the start);
anything else a refusal with the console's words.
-}
type Outcome
    = Decided Proposal
    | AlreadyDecided Proposal String
    | StartFailed Proposal String
    | Rejected Int String


statusFromString : String -> Status
statusFromString text =
    case text of
        "proposed" ->
            Proposed

        "no-candidate" ->
            NoCandidate

        "approved" ->
            Approved

        "refused" ->
            Refused

        "failed" ->
            Failed

        other ->
            OtherStatus other


statusLabel : Status -> String
statusLabel status =
    case status of
        Proposed ->
            "proposed"

        NoCandidate ->
            "no candidate"

        Approved ->
            "approved"

        Refused ->
            "refused"

        Failed ->
            "failed"

        OtherStatus other ->
            other


{-| A proposal waits for a person while it is `proposed`, or `approved` with a
start that never happened (the console lists it in `/api/approvals` so that
approving again retries the start).
-}
waiting : Proposal -> Bool
waiting proposal =
    proposal.status == Proposed || startFailed proposal


{-| Approved, but the dev workflow did not start.
-}
startFailed : Proposal -> Bool
startFailed proposal =
    proposal.status == Approved && proposal.startedAt == Nothing


optional : String -> Decoder a -> Decoder (Maybe a)
optional name decoder =
    D.oneOf [ D.field name (D.nullable decoder), D.succeed Nothing ]


stringList : String -> Decoder (List String)
stringList name =
    D.oneOf [ D.field name (D.list D.string), D.succeed [] ]


releaseDecoder : Decoder Release
releaseDecoder =
    D.map4 Release
        (D.oneOf [ D.field "tag" D.string, D.succeed "" ])
        (optional "version" D.string)
        (optional "commit" D.string)
        (optional "url" D.string)


candidateDecoder : Decoder Candidate
candidateDecoder =
    D.map6 Candidate
        (D.field "file" D.string)
        (stringList "symbols")
        (D.oneOf [ D.field "replacement" D.string, D.succeed "" ])
        (optional "differences" D.string)
        (optional "risk" D.string)
        (stringList "tests")


lenientList : Decoder a -> Decoder (List a)
lenientList decoder =
    D.list (D.oneOf [ D.map Just decoder, D.succeed Nothing ])
        |> D.map (List.filterMap identity)


proposalDecoder : Decoder Proposal
proposalDecoder =
    D.map8
        (\id library dependent status space run libraryRepo release ->
            { id = id
            , space = space
            , run = run
            , library = library
            , libraryRepo = libraryRepo
            , release = release
            , dependent = dependent
            , dependentRepo = Nothing
            , status = status
            , change = Nothing
            , workflow = Nothing
            , slices = Nothing
            , candidates = []
            , summary = Nothing
            , branch = Nothing
            , pullRequest = Nothing
            , failure = Nothing
            , checkedAt = Nothing
            , decidedBy = Nothing
            , decidedAt = Nothing
            , reason = Nothing
            , startedAt = Nothing
            , startOutput = Nothing
            , startError = Nothing
            }
        )
        (D.field "id" D.string)
        (D.field "library" D.string)
        (D.field "dependent" D.string)
        (D.map statusFromString (D.field "status" D.string))
        (optional "space" D.string)
        (optional "run" D.string)
        (optional "library_repo" D.string)
        (D.oneOf [ D.field "release" releaseDecoder, D.succeed { tag = "", version = Nothing, commit = Nothing, url = Nothing } ])
        |> D.andThen
            (\base ->
                D.map8
                    (\dependentRepo change workflow slices candidates summary branch pullRequest ->
                        { base
                            | dependentRepo = dependentRepo
                            , change = change
                            , workflow = workflow
                            , slices = slices
                            , candidates = candidates
                            , summary = summary
                            , branch = branch
                            , pullRequest = pullRequest
                        }
                    )
                    (optional "dependent_repo" D.string)
                    (optional "change" D.string)
                    (optional "workflow" D.string)
                    (optional "slices" D.string)
                    (D.oneOf [ D.field "candidates" (lenientList candidateDecoder), D.succeed [] ])
                    (optional "summary" D.string)
                    (optional "branch" D.string)
                    (optional "pull_request" D.string)
            )
        |> D.andThen
            (\base ->
                D.map8
                    (\failure checkedAt decidedBy decidedAt reason startedAt startOutput startError ->
                        { base
                            | failure = failure
                            , checkedAt = checkedAt
                            , decidedBy = decidedBy
                            , decidedAt = decidedAt
                            , reason = reason
                            , startedAt = startedAt
                            , startOutput = startOutput
                            , startError = startError
                        }
                    )
                    (optional "failure" D.string)
                    (optional "checked_at" D.string)
                    (optional "decided_by" D.string)
                    (optional "decided_at" D.string)
                    (optional "reason" D.string)
                    (optional "started_at" D.string)
                    (optional "start_output" D.string)
                    (optional "start_error" D.string)
            )


{-| A list of proposals where one that does not decode is left out rather than
failing the whole answer (and, in `GET /api/approvals`, the whole page).
-}
lenientProposals : Decoder (List Proposal)
lenientProposals =
    lenientList proposalDecoder


dependentDecoder : Decoder Dependent
dependentDecoder =
    D.map4 Dependent
        (D.field "name" D.string)
        (optional "repo" D.string)
        (optional "path" D.string)
        (stringList "overlaps")


watchedDecoder : Decoder Watched
watchedDecoder =
    D.map5 Watched
        (D.field "name" D.string)
        (optional "repo" D.string)
        (optional "pin" D.string)
        (optional "since" D.string)
        (D.oneOf [ D.field "dependents" (lenientList dependentDecoder), D.succeed [] ])


listingDecoder : Decoder Listing
listingDecoder =
    D.map4 Listing
        (optional "space" D.string)
        (D.oneOf [ D.field "watched" (lenientList watchedDecoder), D.succeed [] ])
        (D.oneOf [ D.field "counts" (D.keyValuePairs D.int), D.succeed [] ])
        (D.field "proposals" lenientProposals)


{-| The answer of an approve or a refuse, from its status and body.
-}
outcomeFromResponse : Int -> String -> Outcome
outcomeFromResponse status body =
    let
        message =
            D.decodeString (D.field "error" D.string) body
                |> Result.withDefault ("The console answered " ++ String.fromInt status ++ ".")

        withProposal toOutcome =
            case D.decodeString (D.field "proposal" proposalDecoder) body of
                Ok proposal ->
                    toOutcome proposal message

                Err _ ->
                    Rejected status message
    in
    case status of
        200 ->
            case D.decodeString proposalDecoder body of
                Ok proposal ->
                    Decided proposal

                Err _ ->
                    Rejected status "The console answered 200 with a proposal the page cannot read."

        409 ->
            withProposal AlreadyDecided

        502 ->
            withProposal StartFailed

        _ ->
            Rejected status message


{-| The body of `POST /api/library-proposals/<id>/approve`.
-}
approveBody : { by : String } -> E.Value
approveBody config =
    E.object [ ( "by", E.string config.by ) ]


{-| The body of `POST /api/library-proposals/<id>/refuse`.
-}
refuseBody : { by : String, reason : String } -> E.Value
refuseBody config =
    E.object
        [ ( "by", E.string config.by )
        , ( "reason", E.string config.reason )
        ]


safeGithub : String -> Maybe String
safeGithub url =
    if
        String.startsWith "https://github.com/" url
            && String.length url
            > 19
            && not (String.any (\c -> c == ' ' || c == '"' || c == '<' || c == '>' || c == '\n') url)
    then
        Just url

    else
        Nothing


{-| The release page the page may link: only a `https://github.com/...`
address; anything else is shown as text.
-}
releaseUrl : Proposal -> Maybe String
releaseUrl proposal =
    Maybe.andThen safeGithub proposal.release.url


{-| The generated draft pull request, under the same rule.
-}
pullRequestUrl : Proposal -> Maybe String
pullRequestUrl proposal =
    Maybe.andThen safeGithub proposal.pullRequest
