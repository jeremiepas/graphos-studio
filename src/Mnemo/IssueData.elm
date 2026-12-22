module Mnemo.IssueData exposing
    ( Outcome(..)
    , Proposal
    , Similar
    , Status(..)
    , createBody
    , discardBody
    , githubIssueUrl
    , lenientProposals
    , outcomeFromResponse
    , proposalDecoder
    , proposalsDecoder
    , similarDecoder
    , stepRunProposalsDecoder
    )

{-| The shapes of the issue proposal routes of the console (poc-graphos
`issue-proposals`, console API v3): a proposal an agent recorded for another
repository, the open issues that look like it, and what a create or a discard
answered.

The decoders are tolerant: only `id`, `repo`, `title` and `status` are needed, a
missing list is empty, and a status the studio does not know is kept as text and
never offered a control. Nothing here sends anything.

-}

import Json.Decode as D exposing (Decoder)
import Json.Encode as E


type Status
    = Proposed
    | Created
    | Discarded
    | OtherStatus String


{-| One issue proposal. `issueUrl` is what the console said; the page links it
only through `githubIssueUrl`.
-}
type alias Proposal =
    { id : String
    , space : Maybe String
    , repo : String
    , title : String
    , body : String
    , labels : List String
    , evidence : List String
    , status : Status
    , mode : Maybe String
    , run : Maybe String
    , step : Maybe String
    , stepRun : Maybe String
    , proposedAt : Maybe String
    , decidedAt : Maybe String
    , decidedBy : Maybe String
    , reason : Maybe String
    , issueUrl : Maybe String
    , issueNumber : Maybe Int
    }


{-| An open issue of the target repository that looks like the proposal.
-}
type alias Similar =
    { number : Maybe Int
    , title : String
    , url : Maybe String
    }


{-| What a create or a discard answered, by status: `200` the decided proposal;
`409` the similar issues (nothing was created) or the proposal that was already
decided; anything else a refusal with the console's words.
-}
type Outcome
    = Decided Proposal
    | NeedsAcknowledgement (List Similar)
    | AlreadyDecided Proposal String
    | Refused Int String


statusFromString : String -> Status
statusFromString text =
    case text of
        "proposed" ->
            Proposed

        "created" ->
            Created

        "discarded" ->
            Discarded

        other ->
            OtherStatus other


proposalDecoder : Decoder Proposal
proposalDecoder =
    let
        optional name decoder =
            D.oneOf [ D.field name (D.nullable decoder), D.succeed Nothing ]

        list name =
            D.oneOf [ D.field name (D.list D.string), D.succeed [] ]
    in
    D.map8
        (\id repo title status body labels evidence space ->
            { id = id
            , space = space
            , repo = repo
            , title = title
            , body = body
            , labels = labels
            , evidence = evidence
            , status = status
            , mode = Nothing
            , run = Nothing
            , step = Nothing
            , stepRun = Nothing
            , proposedAt = Nothing
            , decidedAt = Nothing
            , decidedBy = Nothing
            , reason = Nothing
            , issueUrl = Nothing
            , issueNumber = Nothing
            }
        )
        (D.field "id" D.string)
        (D.field "repo" D.string)
        (D.field "title" D.string)
        (D.map statusFromString (D.field "status" D.string))
        (D.oneOf [ D.field "body" D.string, D.succeed "" ])
        (list "labels")
        (list "evidence")
        (optional "space" D.string)
        |> D.andThen
            (\base ->
                D.map8
                    (\mode run step stepRun proposedAt decidedAt decidedBy reason ->
                        { base
                            | mode = mode
                            , run = run
                            , step = step
                            , stepRun = stepRun
                            , proposedAt = proposedAt
                            , decidedAt = decidedAt
                            , decidedBy = decidedBy
                            , reason = reason
                        }
                    )
                    (optional "mode" D.string)
                    (optional "run" D.string)
                    (optional "step" D.string)
                    (optional "step_run" D.string)
                    (optional "proposed_at" D.string)
                    (optional "decided_at" D.string)
                    (optional "decided_by" D.string)
                    (optional "reason" D.string)
            )
        |> D.andThen
            (\base ->
                D.map2 (\url number -> { base | issueUrl = url, issueNumber = number })
                    (optional "issue_url" D.string)
                    (optional "issue_number" D.int)
            )


{-| `GET /api/issue-proposals`: the proposals of the space, oldest first.
-}
proposalsDecoder : Decoder (List Proposal)
proposalsDecoder =
    D.field "proposals" lenientProposals


{-| `GET /api/step-runs/<key>/issue-proposals`.
-}
stepRunProposalsDecoder : Decoder (List Proposal)
stepRunProposalsDecoder =
    D.field "proposals" lenientProposals


{-| A list of proposals where one that does not decode is left out rather than
failing the whole answer (and, in `GET /api/approvals`, the whole page).
-}
lenientProposals : Decoder (List Proposal)
lenientProposals =
    D.list (D.oneOf [ D.map Just proposalDecoder, D.succeed Nothing ])
        |> D.map (List.filterMap identity)


{-| `GET /api/issue-proposals/<id>/similar`.
-}
similarDecoder : Decoder (List Similar)
similarDecoder =
    D.field "similar" (D.list similarItemDecoder)


similarItemDecoder : Decoder Similar
similarItemDecoder =
    D.map3 Similar
        (D.oneOf [ D.field "number" (D.nullable D.int), D.succeed Nothing ])
        (D.field "title" D.string)
        (D.oneOf [ D.field "url" (D.nullable D.string), D.succeed Nothing ])


{-| The answer of a create or a discard, from its status and body.
-}
outcomeFromResponse : Int -> String -> Outcome
outcomeFromResponse status body =
    let
        message =
            D.decodeString (D.field "error" D.string) body
                |> Result.withDefault ("The console answered " ++ String.fromInt status ++ ".")
    in
    case status of
        200 ->
            case D.decodeString proposalDecoder body of
                Ok proposal ->
                    Decided proposal

                Err _ ->
                    Refused status "The console answered 200 with a proposal the page cannot read."

        409 ->
            case D.decodeString (D.field "similar" (D.list similarItemDecoder)) body of
                Ok similar ->
                    NeedsAcknowledgement similar

                Err _ ->
                    case D.decodeString (D.field "proposal" proposalDecoder) body of
                        Ok proposal ->
                            AlreadyDecided proposal message

                        Err _ ->
                            Refused status message

        _ ->
            Refused status message


{-| The body of `POST /api/issue-proposals/<id>/create`: `acknowledge_similar`
is sent only when the person chose to create anyway.
-}
createBody : { by : String, acknowledgeSimilar : Bool } -> E.Value
createBody config =
    E.object
        (( "by", E.string config.by )
            :: (if config.acknowledgeSimilar then
                    [ ( "acknowledge_similar", E.bool True ) ]

                else
                    []
               )
        )


{-| The body of `POST /api/issue-proposals/<id>/discard`.
-}
discardBody : { by : String, reason : String } -> E.Value
discardBody config =
    E.object
        [ ( "by", E.string config.by )
        , ( "reason", E.string config.reason )
        ]


{-| An address the page may link: `https://github.com/` and something after it,
no whitespace. Anything else is shown as text.
-}
githubIssueUrl : String -> Maybe String
githubIssueUrl url =
    if
        String.startsWith "https://github.com/" url
            && String.length url
            > 19
            && not (String.any (\c -> c == ' ' || c == '"' || c == '<' || c == '>' || c == '\n') url)
    then
        Just url

    else
        Nothing
