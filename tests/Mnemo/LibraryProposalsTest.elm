module Mnemo.LibraryProposalsTest exposing (suite)

{-| `mnemo-library-proposals`: the decoders against the byte copies of the
console's fixtures (poc-graphos `library-refactor-proposals`, #141), the answers
of an approve or a refuse, the request bodies, the approve and refuse flows, the
card, and the blocks of the Backlog and of To approve. No test reaches a
console, and none sends an approval or a refusal.
-}

import Dict
import Expect
import Html.Attributes as A
import Json.Decode as D
import Json.Encode as E
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.ApprovalData as ApprovalData
import Mnemo.Approvals as Approvals
import Mnemo.Decode as Decode
import Mnemo.Fixtures as Fixtures
import Mnemo.LibraryData as LibraryData exposing (Outcome(..), Status(..))
import Mnemo.LibraryProposals as Libraries exposing (Listing(..), Mode(..), Msg(..))
import Mnemo.LibraryProposalsView as View
import Mnemo.State as State
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time


decodeWith : D.Decoder a -> String -> Result String a
decodeWith decoder raw =
    D.decodeString decoder raw |> Result.mapError D.errorToString


listing : LibraryData.Listing
listing =
    decodeWith LibraryData.listingDecoder Fixtures.libraryProposalsJson
        |> Result.withDefault { space = Nothing, watched = [], counts = [], proposals = [] }


waitingProposal : LibraryData.Proposal
waitingProposal =
    List.head listing.proposals |> Maybe.withDefault blank


approvedProposal : LibraryData.Proposal
approvedProposal =
    decodeWith LibraryData.proposalDecoder Fixtures.libraryProposalApprovedJson |> Result.withDefault blank


refusedProposal : LibraryData.Proposal
refusedProposal =
    decodeWith LibraryData.proposalDecoder Fixtures.libraryProposalRefusedJson |> Result.withDefault blank


{-| Approved, but the dev workflow did not start: what a `502` carries.
-}
startFailedProposal : LibraryData.Proposal
startFailedProposal =
    { approvedProposal | startedAt = Nothing, startOutput = Nothing, startError = Just "mnemo import failed" }


blank : LibraryData.Proposal
blank =
    { id = "missing"
    , space = Nothing
    , run = Nothing
    , library = "missing"
    , libraryRepo = Nothing
    , release = { tag = "", version = Nothing, commit = Nothing, url = Nothing }
    , dependent = "missing"
    , dependentRepo = Nothing
    , status = OtherStatus "missing"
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


proposalId : String
proposalId =
    waitingProposal.id


context : Libraries.Context
context =
    { csrf = Just "csrf-of-the-session", by = "ana" }


step : Libraries.Msg -> Libraries.Model -> Libraries.Model
step msg model =
    Libraries.update context msg model |> Tuple.first


loadedModel : Libraries.Model
loadedModel =
    step (GotListing (Ok listing)) Libraries.empty


backlogHtml : Libraries.Model -> Query.Single Libraries.Msg
backlogHtml model =
    Query.fromHtml (View.backlogSection model)


approvalsWithProposals : Approvals.Model
approvalsWithProposals =
    case decodeWith ApprovalData.approvalsDecoder Fixtures.approvalsLibraryProposalsJson of
        Ok answer ->
            Approvals.accept (Time.millisToPosix 1796119920000) answer Approvals.empty

        Err _ ->
            Approvals.empty


pageModel : String -> Libraries.Model -> Approvals.Model -> App.Model
pageModel listView libraries approvals =
    let
        base =
            App.initialModel

        proposal =
            base.proposal
    in
    { base
        | session = Just (Decode.Session "poc" [ "poc" ] 2 "csrf" Nothing)
        , now = Time.millisToPosix 1796119920000
        , approvals = approvals
        , libraries = libraries
        , listView = listView
        , proposal = { proposal | by = "ana" }
    }


suite : Test
suite =
    describe "mnemo-library-proposals"
        [ describe "the decoders, against the console's fixtures"
            [ test "the listing: the space, the watched library with its dependent, the counts" <|
                \_ ->
                    Expect.equal
                        { space = Just "poc"
                        , watched = [ ( "fixture-lib", Just "acme/fixture-lib", [ "mnemo" ] ) ]
                        , proposed = Just 1
                        , proposals = [ "refactor-proposal-fixture-lib-0.2.0.0-for-mnemo" ]
                        }
                        { space = listing.space
                        , watched = List.map (\w -> ( w.name, w.repo, List.map .name w.dependents )) listing.watched
                        , proposed = Dict.get "proposed" (Dict.fromList listing.counts)
                        , proposals = List.map .id listing.proposals
                        }
            , test "a watched dependent carries its overlap hints" <|
                \_ ->
                    Expect.equal [ [ "Mnemo.Infrastructure.Process" ] ]
                        (List.concatMap (\w -> List.map .overlaps w.dependents) listing.watched)
            , test "a proposal carries its release, its dependent and what was generated" <|
                \_ ->
                    Expect.equal
                        { status = Proposed
                        , tag = "v0.2.0.0"
                        , version = Just "0.2.0.0"
                        , dependent = ( "mnemo", Just "jeremiepas/poc-graphos" )
                        , change = Just "use-fixture-lib-0-2-0-0"
                        , workflow = Just "dev-use-fixture-lib-0-2-0-0"
                        , slices = Just "1,2"
                        , pullRequest = Just "https://github.com/jeremiepas/poc-graphos/pull/200"
                        }
                        { status = waitingProposal.status
                        , tag = waitingProposal.release.tag
                        , version = waitingProposal.release.version
                        , dependent = ( waitingProposal.dependent, waitingProposal.dependentRepo )
                        , change = waitingProposal.change
                        , workflow = waitingProposal.workflow
                        , slices = waitingProposal.slices
                        , pullRequest = waitingProposal.pullRequest
                        }
            , test "a candidate names its file, symbols, replacement, differences, risk and tests" <|
                \_ ->
                    Expect.equal
                        [ { file = "mnemo/src/Mnemo/Infrastructure/Process.hs"
                          , symbols = [ "runProgram" ]
                          , replacement = "System.Process.Argv.run"
                          , differences = Just "start-error texts"
                          , risk = Just "medium"
                          , tests = [ "ProcessSpec" ]
                          }
                        ]
                        waitingProposal.candidates
            , test "an approved proposal says who approved it and that the dev workflow started" <|
                \_ ->
                    Expect.equal
                        ( Approved, Just "ana", Just "started dev-use-fixture-lib-0-2-0-0" )
                        ( approvedProposal.status, approvedProposal.decidedBy, approvedProposal.startOutput )
            , test "a refused proposal carries its reason" <|
                \_ ->
                    Expect.equal ( Refused, Just "the differences matter" ) ( refusedProposal.status, refusedProposal.reason )
            , test "the approvals answer lists the library proposals that wait, each with its space" <|
                \_ ->
                    case decodeWith ApprovalData.approvalsDecoder Fixtures.approvalsLibraryProposalsJson of
                        Ok answer ->
                            Expect.equal [ ( proposalId, Just "poc", Proposed ) ]
                                (List.map (\p -> ( p.id, p.space, p.status )) answer.libraryProposals)

                        Err err ->
                            Expect.fail err
            , test "an approvals answer of an older console, with no library_proposals, lists none" <|
                \_ ->
                    decodeWith ApprovalData.approvalsDecoder
                        """{"approvals":[],"count":0,"digest":"d","issue_proposals":[],"spaces":[]}"""
                        |> Result.map .libraryProposals
                        |> Expect.equal (Ok [])
            , test "a proposal that does not decode is left out, an unknown status is kept as text" <|
                \_ ->
                    decodeWith LibraryData.listingDecoder
                        """{"proposals":[{"id":"a"},{"id":"b","library":"l","dependent":"d","status":"archived"}]}"""
                        |> Result.map (.proposals >> List.map (\p -> { id = p.id, status = p.status, candidates = p.candidates, tag = p.release.tag }))
                        |> Expect.equal (Ok [ { id = "b", status = OtherStatus "archived", candidates = [], tag = "" } ])
            , test "waiting: proposed, or approved with no start; nothing else" <|
                \_ ->
                    Expect.equal [ True, True, False, False ]
                        (List.map LibraryData.waiting [ waitingProposal, startFailedProposal, approvedProposal, refusedProposal ])
            ]
        , describe "the answers of an approve or a refuse"
            [ test "200 is the decided proposal" <|
                \_ ->
                    Expect.equal (Decided approvedProposal) (LibraryData.outcomeFromResponse 200 Fixtures.libraryProposalApprovedJson)
            , test "409 is a proposal decided elsewhere, with the console's words" <|
                \_ ->
                    case LibraryData.outcomeFromResponse 409 Fixtures.libraryProposalDecidedJson of
                        AlreadyDecided proposal message ->
                            Expect.equal ( Approved, True ) ( proposal.status, String.contains "already approved by ana" message )

                        other ->
                            Expect.fail (Debug.toString other)
            , test "502 with a proposal is an approval recorded whose start failed" <|
                \_ ->
                    let
                        body =
                            E.encode 0
                                (E.object
                                    [ ( "error", E.string "mnemo import failed" )
                                    , ( "proposal", E.object [ ( "id", E.string "x" ), ( "library", E.string "l" ), ( "dependent", E.string "d" ), ( "status", E.string "approved" ) ] )
                                    ]
                                )
                    in
                    case LibraryData.outcomeFromResponse 502 body of
                        StartFailed proposal message ->
                            Expect.equal ( "x", Approved, "mnemo import failed" ) ( proposal.id, proposal.status, message )

                        other ->
                            Expect.fail (Debug.toString other)
            , test "409 or 502 without a proposal, and 400, 403, 503, are rejections that keep the error text" <|
                \_ ->
                    Expect.equal
                        [ Rejected 409 "busy", Rejected 502 "gh failed", Rejected 400 "bad body", Rejected 403 "csrf", Rejected 503 "no write" ]
                        (List.map
                            (\( code, text ) -> LibraryData.outcomeFromResponse code ("{\"error\":\"" ++ text ++ "\"}"))
                            [ ( 409, "busy" ), ( 502, "gh failed" ), ( 400, "bad body" ), ( 403, "csrf" ), ( 503, "no write" ) ]
                        )
            , test "a body that is not JSON is still a rejection that names the status" <|
                \_ ->
                    Expect.equal (Rejected 500 "The console answered 500.") (LibraryData.outcomeFromResponse 500 "<html>")
            , test "a 200 the page cannot read is a rejection, never a decision" <|
                \_ ->
                    case LibraryData.outcomeFromResponse 200 "{}" of
                        Rejected 200 _ ->
                            Expect.pass

                        other ->
                            Expect.fail (Debug.toString other)
            ]
        , describe "the request bodies"
            [ test "approve sends the name only" <|
                \_ ->
                    Expect.equal "{\"by\":\"ana\"}" (E.encode 0 (LibraryData.approveBody { by = "ana" }))
            , test "refuse sends the name and the reason" <|
                \_ ->
                    Expect.equal "{\"by\":\"ana\",\"reason\":\"the differences matter\"}"
                        (E.encode 0 (LibraryData.refuseBody { by = "ana", reason = "the differences matter" }))
            , test "the two writes are listed among the page's writes" <|
                \_ ->
                    Expect.equal [ True, True ]
                        (List.map (\route -> List.member route Api.writes)
                            [ "POST /api/library-proposals/<id>/approve", "POST /api/library-proposals/<id>/refuse" ]
                        )
            ]
        , describe "the approve and refuse flows"
            [ test "opening Approve sends nothing and starts the form with the page's name" <|
                \_ ->
                    let
                        form =
                            step (OpenApprove proposalId) loadedModel |> Libraries.formFor proposalId
                    in
                    Expect.equal { mode = Approving, sending = False, by = "ana" } { mode = form.mode, sending = form.sending, by = form.by }
            , test "an approval is sent with a name and a session, and never twice" <|
                \_ ->
                    let
                        opened =
                            step (OpenApprove proposalId) loadedModel

                        sendingOf model =
                            (Libraries.formFor proposalId model).sending

                        sent =
                            step (SubmitApprove proposalId) opened
                    in
                    Expect.equal [ False, False, True, False ]
                        [ sendingOf (step (SubmitApprove proposalId) (step (SetBy proposalId "  ") opened))
                        , sendingOf (Libraries.update { context | csrf = Nothing } (SubmitApprove proposalId) opened |> Tuple.first)
                        , sendingOf sent
                        , Libraries.canApprove (Libraries.formFor proposalId sent)
                        ]
            , test "a refusal needs a name and a reason" <|
                \_ ->
                    let
                        opened =
                            step (OpenRefuse proposalId) loadedModel

                        canWith by reason =
                            Libraries.canRefuse (opened |> step (SetBy proposalId by) |> step (SetReason proposalId reason) |> Libraries.formFor proposalId)
                    in
                    Expect.equal [ False, False, False, True ]
                        [ canWith "ana" "", canWith "ana" "   ", canWith "" "the differences matter", canWith "ana" "the differences matter" ]
            , test "a refusal is sent with what was typed" <|
                \_ ->
                    loadedModel
                        |> step (OpenRefuse proposalId)
                        |> step (SetReason proposalId "the differences matter")
                        |> step (SubmitRefuse proposalId)
                        |> Libraries.formFor proposalId
                        |> .sending
                        |> Expect.equal True
            , test "a 200 settles the proposal and closes the form" <|
                \_ ->
                    let
                        done =
                            loadedModel
                                |> step (OpenApprove proposalId)
                                |> step (SubmitApprove proposalId)
                                |> step (GotOutcome proposalId (Ok (Decided approvedProposal)))
                    in
                    Expect.equal ( Approved, Idle ) ( (Libraries.current done waitingProposal).status, (Libraries.formFor proposalId done).mode )
            , test "a 409 settles the proposal with the decision made elsewhere" <|
                \_ ->
                    let
                        done =
                            step (GotOutcome proposalId (Ok (AlreadyDecided refusedProposal "already refused"))) loadedModel
                    in
                    Expect.equal Refused (Libraries.current done waitingProposal).status
            , test "a 502 keeps the card waiting, keeps the approve form open and says the start failed" <|
                \_ ->
                    let
                        answered =
                            loadedModel
                                |> step (OpenApprove proposalId)
                                |> step (SubmitApprove proposalId)
                                |> step (GotOutcome proposalId (Ok (StartFailed startFailedProposal "mnemo import failed")))

                        form =
                            Libraries.formFor proposalId answered
                    in
                    Expect.equal
                        { waiting = True, mode = Approving, sending = False, canRetry = True, error = Just "The approval is recorded, the dev workflow did not start (502): mnemo import failed" }
                        { waiting = LibraryData.waiting (Libraries.current answered waitingProposal)
                        , mode = form.mode
                        , sending = form.sending
                        , canRetry = Libraries.canApprove form
                        , error = form.error
                        }
            , test "a rejection keeps the form open and says why; a network failure too" <|
                \_ ->
                    let
                        opened =
                            step (OpenApprove proposalId) loadedModel

                        errorOf outcome =
                            (step (GotOutcome proposalId outcome) opened |> Libraries.formFor proposalId).error
                    in
                    Expect.equal
                        [ Just "The console has no write environment or no watched library (503): off"
                        , Just "The console refused the request (403): csrf"
                        , Just "The console could not be reached."
                        ]
                        [ errorOf (Ok (Rejected 503 "off"))
                        , errorOf (Ok (Rejected 403 "csrf"))
                        , errorOf (Err Api.Network)
                        ]
            , test "Cancel closes the form without sending" <|
                \_ ->
                    loadedModel
                        |> step (OpenRefuse proposalId)
                        |> step (Close proposalId)
                        |> Libraries.formFor proposalId
                        |> .mode
                        |> Expect.equal Idle
            , test "the listing: a 404 is a console that does not serve it, another error is said" <|
                \_ ->
                    Expect.equal
                        [ True, True ]
                        [ step (GotListing (Err Api.NotFound)) Libraries.empty |> .listing |> (==) ListingNotServed
                        , step (GotListing (Err Api.Network)) Libraries.empty |> .listing |> (==) (ListingFailed "The console could not be reached.")
                        ]
            , test "reading again keeps the last listing in view" <|
                \_ ->
                    Expect.equal
                        [ True, True ]
                        [ Libraries.fetch Libraries.empty |> Tuple.first |> .listing |> (==) ListingLoading
                        , Libraries.fetch loadedModel |> Tuple.first |> .listing |> (==) (ListingLoaded listing)
                        ]
            ]
        , describe "the Backlog block"
            [ test "names the watched library, its dependent and the counts" <|
                \_ ->
                    backlogHtml loadedModel
                        |> Expect.all
                            [ Query.has [ Selector.id "backlog-library-proposals" ]
                            , Query.has [ Selector.text "Library refactorings" ]
                            , Query.has [ Selector.text "fixture-lib (acme/fixture-lib) → mnemo" ]
                            , Query.has [ Selector.text "proposed 1" ]
                            ]
            , test "a card shows the release link, the candidate and what was generated" <|
                \_ ->
                    backlogHtml loadedModel
                        |> Expect.all
                            [ Query.has [ Selector.text "fixture-lib 0.2.0.0 → mnemo" ]
                            , Query.has
                                [ Selector.tag "a"
                                , Selector.attribute (A.href "https://github.com/acme/fixture-lib/releases/tag/v0.2.0.0")
                                , Selector.attribute (A.target "_blank")
                                , Selector.attribute (A.rel "noopener noreferrer")
                                ]
                            , Query.has [ Selector.text "mnemo/src/Mnemo/Infrastructure/Process.hs" ]
                            , Query.has [ Selector.text "runProgram" ]
                            , Query.has [ Selector.text "System.Process.Argv.run" ]
                            , Query.has [ Selector.text "differences: start-error texts" ]
                            , Query.has [ Selector.text "ProcessSpec" ]
                            , Query.has [ Selector.text "use-fixture-lib-0-2-0-0" ]
                            , Query.has [ Selector.text "dev-use-fixture-lib-0-2-0-0" ]
                            , Query.has [ Selector.tag "a", Selector.attribute (A.href "https://github.com/jeremiepas/poc-graphos/pull/200") ]
                            ]
            , test "a waiting proposal offers Approve and Refuse, and no form yet" <|
                \_ ->
                    backlogHtml loadedModel
                        |> Expect.all
                            [ Query.has [ Selector.tag "button", Selector.containing [ Selector.text "Approve…" ] ]
                            , Query.has [ Selector.tag "button", Selector.containing [ Selector.text "Refuse…" ] ]
                            , Query.hasNot [ Selector.attribute (A.attribute "data-library-form" "approve") ]
                            ]
            , test "pressing Approve opens the form, it does not approve" <|
                \_ ->
                    backlogHtml loadedModel
                        |> Query.find [ Selector.tag "button", Selector.containing [ Selector.text "Approve…" ] ]
                        |> Event.simulate Event.click
                        |> Event.expect (OpenApprove proposalId)
            , test "the approve form names the workflow it starts; its button waits for a name" <|
                \_ ->
                    backlogHtml (loadedModel |> step (OpenApprove proposalId) |> step (SetBy proposalId ""))
                        |> Expect.all
                            [ Query.has [ Selector.text "Approving starts dev-use-fixture-lib-0-2-0-0 on the console, which works on the draft pull request." ]
                            , Query.has [ Selector.tag "button", Selector.disabled True, Selector.containing [ Selector.text "Approve and start" ] ]
                            ]
            , test "the refuse form asks a name and a reason" <|
                \_ ->
                    backlogHtml (step (OpenRefuse proposalId) loadedModel)
                        |> Expect.all
                            [ Query.has [ Selector.text "Your name" ]
                            , Query.has [ Selector.text "Reason" ]
                            , Query.has [ Selector.tag "button", Selector.disabled True, Selector.containing [ Selector.text "Refuse" ] ]
                            ]
            , test "a refused proposal shows who refused it and why, and offers no control" <|
                \_ ->
                    backlogHtml (step (GotOutcome proposalId (Ok (Decided refusedProposal))) loadedModel)
                        |> Expect.all
                            [ Query.has [ Selector.text "refused by ana: the differences matter" ]
                            , Query.hasNot [ Selector.tag "button", Selector.containing [ Selector.text "Approve…" ] ]
                            ]
            , test "an approved and started proposal says so, and offers no control" <|
                \_ ->
                    backlogHtml (step (GotOutcome proposalId (Ok (Decided approvedProposal))) loadedModel)
                        |> Expect.all
                            [ Query.has [ Selector.text "approved by ana, dev workflow started 2026-12-29T00:00:00Z: started dev-use-fixture-lib-0-2-0-0" ]
                            , Query.hasNot [ Selector.tag "button", Selector.containing [ Selector.text "Approve…" ] ]
                            ]
            , test "a start that failed offers Retry the start, not Refuse" <|
                \_ ->
                    backlogHtml (step (GotOutcome proposalId (Ok (Decided startFailedProposal))) loadedModel)
                        |> Expect.all
                            [ Query.has [ Selector.text "approved, not started" ]
                            , Query.has [ Selector.tag "button", Selector.containing [ Selector.text "Retry the start…" ] ]
                            , Query.hasNot [ Selector.tag "button", Selector.containing [ Selector.text "Refuse…" ] ]
                            ]
            , test "a release or pull request address that is not https://github.com is shown as text, never linked" <|
                \_ ->
                    let
                        release =
                            waitingProposal.release

                        hostile =
                            { waitingProposal
                                | release = { release | url = Just "https://github.com.evil.example/x" }
                                , pullRequest = Just "javascript:alert(1)"
                            }
                    in
                    Expect.equal ( Nothing, Nothing ) ( LibraryData.releaseUrl hostile, LibraryData.pullRequestUrl hostile )
            , test "a console that does not serve the route, or a space that watches nothing, shows no block" <|
                \_ ->
                    Expect.all
                        [ \_ -> Query.hasNot [ Selector.id "backlog-library-proposals" ] (backlogHtml (step (GotListing (Err Api.NotFound)) Libraries.empty))
                        , \_ ->
                            Query.hasNot [ Selector.id "backlog-library-proposals" ]
                                (backlogHtml (step (GotListing (Ok { space = Just "poc", watched = [], counts = [], proposals = [] })) Libraries.empty))
                        ]
                        ()
            , test "a failed read says so in the block" <|
                \_ ->
                    backlogHtml (step (GotListing (Err Api.Network)) Libraries.empty)
                        |> Query.has [ Selector.text "The library proposals could not be read: The console could not be reached." ]
            , test "a watched library with no proposal yet says none was proposed" <|
                \_ ->
                    backlogHtml (step (GotListing (Ok { listing | proposals = [] })) Libraries.empty)
                        |> Query.has [ Selector.text "No release of a watched library was proposed yet." ]
            , test "the Backlog page shows the block" <|
                \_ ->
                    App.view (pageModel "backlog" loadedModel Approvals.empty)
                        |> Query.fromHtml
                        |> Query.has [ Selector.id "backlog-library-proposals" ]
            ]
        , describe "the To approve page"
            [ test "lists the proposals that wait, with their space, Approve and Refuse" <|
                \_ ->
                    App.view (pageModel "approvals" Libraries.empty approvalsWithProposals)
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.id "approvals-library-proposals" ]
                            , Query.has [ Selector.text "fixture-lib 0.2.0.0 → mnemo" ]
                            , Query.has [ Selector.text "poc" ]
                            , Query.has [ Selector.tag "button", Selector.containing [ Selector.text "Approve…" ] ]
                            , Query.has [ Selector.tag "button", Selector.containing [ Selector.text "Refuse…" ] ]
                            ]
            , test "a proposal decided on this page leaves the block at once" <|
                \_ ->
                    App.view (pageModel "approvals" (step (GotOutcome proposalId (Ok (Decided approvedProposal))) Libraries.empty) approvalsWithProposals)
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.id "approvals-library-proposals" ]
            , test "with no library proposal the block is absent" <|
                \_ ->
                    App.view
                        (pageModel "approvals"
                            Libraries.empty
                            (Approvals.accept (Time.millisToPosix 0) { count = 0, digest = Nothing, items = [], spaces = [], issueProposals = [], libraryProposals = [] } Approvals.empty)
                        )
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.id "approvals-library-proposals" ]
            , test "the actions are wired to the page's messages" <|
                \_ ->
                    App.view (pageModel "approvals" Libraries.empty approvalsWithProposals)
                        |> Query.fromHtml
                        |> Query.find [ Selector.tag "button", Selector.containing [ Selector.text "Refuse…" ] ]
                        |> Event.simulate Event.click
                        |> Event.expect (State.LibraryMsg (OpenRefuse proposalId))
            ]
        , describe "the page state"
            [ test "a decision through the page's update keeps the answer" <|
                \_ ->
                    let
                        ( next, _ ) =
                            State.update (State.LibraryMsg (GotOutcome proposalId (Ok (Decided approvedProposal)))) (pageModel "approvals" loadedModel approvalsWithProposals)
                    in
                    Expect.equal Approved (Libraries.current next.libraries waitingProposal).status
            , test "an expired session on a decision or a read is shown as an expired session" <|
                \_ ->
                    let
                        expiredAfter msg =
                            State.update (State.LibraryMsg msg) (pageModel "approvals" loadedModel approvalsWithProposals)
                                |> Tuple.first
                                |> .sessionExpired
                    in
                    Expect.equal [ True, True ]
                        [ expiredAfter (GotOutcome proposalId (Err Api.Unauthorized))
                        , expiredAfter (GotListing (Err Api.Unauthorized))
                        ]
            , test "reading the Backlog also reads the library proposals" <|
                \_ ->
                    State.update (State.FetchBacklog (Time.millisToPosix 0)) (pageModel "backlog" Libraries.empty Approvals.empty)
                        |> Tuple.first
                        |> .libraries
                        |> .listing
                        |> Expect.equal ListingLoading
            ]
        ]
