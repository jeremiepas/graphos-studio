module Mnemo.IssueProposalsTest exposing (suite)

{-| `mnemo-issue-proposals`: the decoders against the byte copies of the console's
fixtures, the request bodies, the create flow with its `409` similar issues, and
the views (a step run's "Proposed issues" and the block of To approve). No test
reaches a console, and none sends a create or a discard.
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
import Mnemo.IssueData as IssueData exposing (Outcome(..), Status(..))
import Mnemo.IssueProposals as Issues exposing (Msg(..), SimilarState(..))
import Mnemo.IssueProposalsView as View
import Mnemo.State as State
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time


decodeWith : D.Decoder a -> String -> Result String a
decodeWith decoder raw =
    D.decodeString decoder raw |> Result.mapError D.errorToString


proposals : List IssueData.Proposal
proposals =
    decodeWith IssueData.stepRunProposalsDecoder Fixtures.stepRunIssueProposalsJson
        |> Result.withDefault []


waitingProposal : IssueData.Proposal
waitingProposal =
    List.head proposals |> Maybe.withDefault blank


createdProposal : IssueData.Proposal
createdProposal =
    decodeWith IssueData.proposalDecoder Fixtures.issueProposalCreatedJson |> Result.withDefault blank


discardedProposal : IssueData.Proposal
discardedProposal =
    decodeWith IssueData.proposalDecoder Fixtures.issueProposalDiscardedJson |> Result.withDefault blank


blank : IssueData.Proposal
blank =
    { id = "missing"
    , space = Nothing
    , repo = ""
    , title = "missing"
    , body = ""
    , labels = []
    , evidence = []
    , status = Proposed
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


similarIssues : List IssueData.Similar
similarIssues =
    decodeWith IssueData.similarDecoder Fixtures.issueProposalSimilarJson |> Result.withDefault []


stepRunKey : String
stepRunKey =
    "steprun|poc|r1/think/-/1"


context : Issues.Context
context =
    { csrf = Just "csrf-of-the-session", by = "ana" }


{-| A model holding the step run's proposals, as `GotStepRunProposals` left it.
-}
loadedModel : Issues.Model
loadedModel =
    Issues.update context (GotStepRunProposals stepRunKey (Ok proposals)) Issues.empty |> Tuple.first


step : Issues.Msg -> Issues.Model -> Issues.Model
step msg model =
    Issues.update context msg model |> Tuple.first


stepRunHtml : Issues.Model -> Query.Single Issues.Msg
stepRunHtml model =
    Query.fromHtml (View.stepRunSection stepRunKey model)


proposalId : String
proposalId =
    waitingProposal.id


pageModel : Issues.Model -> Approvals.Model -> App.Model
pageModel issues approvals =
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
        , issues = issues
        , listView = "approvals"
        , proposal = { proposal | by = "ana" }
    }


approvalsWithProposals : Approvals.Model
approvalsWithProposals =
    case decodeWith ApprovalData.approvalsDecoder Fixtures.approvalsIssueProposalsJson of
        Ok answer ->
            Approvals.accept (Time.millisToPosix 1796119920000) answer Approvals.empty

        Err _ ->
            Approvals.empty


suite : Test
suite =
    describe "mnemo-issue-proposals"
        [ describe "the decoders, against the console's fixtures"
            [ test "the list of the space: counts, two proposals, the second an auto repository" <|
                \_ ->
                    case decodeWith IssueData.proposalsDecoder Fixtures.issueProposalsJson of
                        Ok listed ->
                            Expect.equal
                                [ { id = "p-39f7f949135d", repo = "acme/lib", labels = [ "from-agent" ], mode = Just "propose" }
                                , { id = "p-abdcf25c82a1", repo = "acme/auto", labels = [], mode = Just "create" }
                                ]
                                (List.map (\p -> { id = p.id, repo = p.repo, labels = p.labels, mode = p.mode }) listed)

                        Err err ->
                            Expect.fail err
            , test "a step run's proposal carries its body, evidence and the step run it was made in" <|
                \_ ->
                    Expect.equal
                        { body = "The build fails on GHC 9.8.", evidence = [ "lib.hs:3" ], stepRun = Just stepRunKey, step = Just "think" }
                        { body = waitingProposal.body, evidence = waitingProposal.evidence, stepRun = waitingProposal.stepRun, step = waitingProposal.step }
            , test "a created proposal has its issue address and number and who decided it" <|
                \_ ->
                    Expect.equal
                        { status = Created, url = Just "https://github.com/acme/lib/issues/7", number = Just 7, by = Just "ana" }
                        { status = createdProposal.status, url = createdProposal.issueUrl, number = createdProposal.issueNumber, by = createdProposal.decidedBy }
            , test "a discarded proposal has its reason and no issue" <|
                \_ ->
                    Expect.equal
                        ( Discarded, Just "known problem", Nothing )
                        ( discardedProposal.status, discardedProposal.reason, discardedProposal.issueUrl )
            , test "the similar issues of a proposal" <|
                \_ ->
                    Expect.equal
                        [ { number = Just 3, title = "Build fails on GHC 9.8", url = Just "https://github.com/acme/lib/issues/3" } ]
                        similarIssues
            , test "the approvals answer lists the proposals that wait, each with its space" <|
                \_ ->
                    case decodeWith ApprovalData.approvalsDecoder Fixtures.approvalsIssueProposalsJson of
                        Ok answer ->
                            Expect.equal [ ( "p-39f7f949135d", Just "poc", Proposed ) ]
                                (List.map (\p -> ( p.id, p.space, p.status )) answer.issueProposals)

                        Err err ->
                            Expect.fail err
            , test "an approvals answer of an older console, with no issue_proposals, lists none" <|
                \_ ->
                    case decodeWith ApprovalData.approvalsDecoder Fixtures.approvalsJson of
                        Ok answer ->
                            Expect.equal [] answer.issueProposals

                        Err err ->
                            Expect.fail err
            , test "a proposal that does not decode is left out, an unknown status is kept as text" <|
                \_ ->
                    decodeWith IssueData.stepRunProposalsDecoder
                        """{"proposals":[{"id":"a"},{"id":"b","repo":"o/r","title":"t","status":"merged"}]}"""
                        |> Result.map (List.map (\p -> { id = p.id, status = p.status, body = p.body, labels = p.labels }))
                        |> Expect.equal (Ok [ { id = "b", status = OtherStatus "merged", body = "", labels = [] } ])
            ]
        , describe "the answers of a create or a discard"
            [ test "200 is the decided proposal" <|
                \_ ->
                    Expect.equal (Decided createdProposal) (IssueData.outcomeFromResponse 200 Fixtures.issueProposalCreatedJson)
            , test "409 with similar issues creates nothing and carries them" <|
                \_ ->
                    Expect.equal (NeedsAcknowledgement similarIssues) (IssueData.outcomeFromResponse 409 Fixtures.issueProposalCreateSimilarJson)
            , test "409 with a proposal is a proposal decided elsewhere, with the console's words" <|
                \_ ->
                    case IssueData.outcomeFromResponse 409 Fixtures.issueProposalDecidedJson of
                        AlreadyDecided proposal message ->
                            Expect.equal ( Created, True )
                                ( proposal.status, String.contains "already created by ana" message )

                        other ->
                            Expect.fail (Debug.toString other)
            , test "422, 502, 503 and 400 are refusals that keep the error text" <|
                \_ ->
                    Expect.equal
                        [ Refused 422 "gone", Refused 502 "gh failed", Refused 503 "no write", Refused 400 "bad body" ]
                        (List.map
                            (\( code, text ) -> IssueData.outcomeFromResponse code ("{\"error\":\"" ++ text ++ "\"}"))
                            [ ( 422, "gone" ), ( 502, "gh failed" ), ( 503, "no write" ), ( 400, "bad body" ) ]
                        )
            , test "a body that is not JSON is still a refusal that names the status" <|
                \_ ->
                    Expect.equal (Refused 502 "The console answered 502.") (IssueData.outcomeFromResponse 502 "<html>")
            ]
        , describe "the request bodies"
            [ test "create sends the name only, and acknowledge_similar only when the person chose it" <|
                \_ ->
                    Expect.equal
                        [ "{\"by\":\"ana\"}", "{\"by\":\"ana\",\"acknowledge_similar\":true}" ]
                        [ E.encode 0 (IssueData.createBody { by = "ana", acknowledgeSimilar = False })
                        , E.encode 0 (IssueData.createBody { by = "ana", acknowledgeSimilar = True })
                        ]
            , test "discard sends the name and the reason" <|
                \_ ->
                    Expect.equal "{\"by\":\"ana\",\"reason\":\"known problem\"}"
                        (E.encode 0 (IssueData.discardBody { by = "ana", reason = "known problem" }))
            , test "the two writes are listed among the page's writes" <|
                \_ ->
                    Expect.equal [ True, True ]
                        (List.map (\route -> List.member route Api.writes)
                            [ "POST /api/issue-proposals/<id>/create", "POST /api/issue-proposals/<id>/discard" ]
                        )
            ]
        , describe "the create flow"
            [ test "opening Create reads the similar issues and sends nothing: the form is not sending" <|
                \_ ->
                    let
                        form =
                            step (OpenCreate proposalId) loadedModel |> Issues.formFor proposalId
                    in
                    Expect.equal
                        { mode = Issues.Creating, similar = SimilarLoading, sending = False, by = "ana" }
                        { mode = form.mode, similar = form.similar, sending = form.sending, by = form.by }
            , test "with no similar issue, a name is all it takes and no acknowledgement is sent" <|
                \_ ->
                    let
                        form =
                            loadedModel
                                |> step (OpenCreate proposalId)
                                |> step (GotSimilar proposalId (Ok []))
                                |> Issues.formFor proposalId
                    in
                    Expect.equal ( True, False ) ( Issues.canCreate form, Issues.acknowledging form.similar )
            , test "with similar issues, the create anyway request carries acknowledge_similar" <|
                \_ ->
                    let
                        form =
                            loadedModel
                                |> step (OpenCreate proposalId)
                                |> step (GotSimilar proposalId (Ok similarIssues))
                                |> Issues.formFor proposalId
                    in
                    Expect.equal ( True, True ) ( Issues.canCreate form, Issues.acknowledging form.similar )
            , test "a similar read that failed also needs the explicit anyway" <|
                \_ ->
                    let
                        form =
                            loadedModel
                                |> step (OpenCreate proposalId)
                                |> step (GotSimilar proposalId (Err Api.Network))
                                |> Issues.formFor proposalId
                    in
                    Expect.equal ( True, True ) ( Issues.canCreate form, Issues.acknowledging form.similar )
            , test "nothing is sent before the similar read settled, without a name, or without a session" <|
                \_ ->
                    let
                        opened =
                            step (OpenCreate proposalId) loadedModel

                        settled =
                            step (GotSimilar proposalId (Ok [])) opened

                        sendingOf model =
                            (Issues.formFor proposalId model).sending

                        noName =
                            step (SetBy proposalId "  ") settled
                    in
                    Expect.equal [ False, False, False, True ]
                        [ sendingOf (step (SubmitCreate proposalId) opened)
                        , sendingOf (step (SubmitCreate proposalId) noName)
                        , sendingOf (Issues.update { context | csrf = Nothing } (SubmitCreate proposalId) settled |> Tuple.first)
                        , sendingOf (step (SubmitCreate proposalId) settled)
                        ]
            , test "a 409 with similar issues returns the form to the create anyway state and creates nothing" <|
                \_ ->
                    let
                        sent =
                            loadedModel
                                |> step (OpenCreate proposalId)
                                |> step (GotSimilar proposalId (Ok []))
                                |> step (SubmitCreate proposalId)

                        answered =
                            step (GotOutcome proposalId (Ok (NeedsAcknowledgement similarIssues))) sent

                        form =
                            Issues.formFor proposalId answered
                    in
                    Expect.equal
                        { sentWhileSending = True, sending = False, similar = SimilarLoaded similarIssues, anyway = True, decided = Nothing }
                        { sentWhileSending = (Issues.formFor proposalId sent).sending
                        , sending = form.sending
                        , similar = form.similar
                        , anyway = Issues.acknowledging form.similar
                        , decided = Dict.get proposalId answered.decided
                        }
            , test "a 200 settles the proposal as created and closes the form" <|
                \_ ->
                    let
                        done =
                            loadedModel
                                |> step (OpenCreate proposalId)
                                |> step (GotOutcome proposalId (Ok (Decided createdProposal)))
                    in
                    Expect.equal ( Created, Issues.Idle ) ( (Issues.current done waitingProposal).status, (Issues.formFor proposalId done).mode )
            , test "a refusal keeps the form open and says why; a network failure too" <|
                \_ ->
                    let
                        opened =
                            step (OpenCreate proposalId) loadedModel

                        errorOf outcome =
                            (step (GotOutcome proposalId outcome) opened |> Issues.formFor proposalId).error
                    in
                    Expect.equal
                        [ Just "GitHub did not create the issue (502): gh failed"
                        , Just "The console has no write environment (503): off"
                        , Just "The console could not be reached."
                        ]
                        [ errorOf (Ok (Refused 502 "gh failed"))
                        , errorOf (Ok (Refused 503 "off"))
                        , errorOf (Err Api.Network)
                        ]
            , test "a discard needs a name and a reason" <|
                \_ ->
                    let
                        opened =
                            step (OpenDiscard proposalId) loadedModel

                        canWith reason =
                            Issues.canDiscard (step (SetReason proposalId reason) opened |> Issues.formFor proposalId)
                    in
                    Expect.equal [ False, False, True ] [ canWith "", canWith "   ", canWith "known problem" ]
            ]
        , describe "a step run's Proposed issues"
            [ test "a proposal shows its repository, title, labels, evidence, status and a folded body" <|
                \_ ->
                    stepRunHtml loadedModel
                        |> Expect.all
                            [ Query.has [ Selector.text "Proposed issues" ]
                            , Query.has [ Selector.text "acme/lib" ]
                            , Query.has [ Selector.text "Build fails on GHC 9.8" ]
                            , Query.has [ Selector.text "from-agent" ]
                            , Query.has [ Selector.text "lib.hs:3" ]
                            , Query.has [ Selector.text "proposed" ]
                            , Query.has [ Selector.tag "details", Selector.containing [ Selector.text "The build fails on GHC 9.8." ] ]
                            , Query.hasNot [ Selector.attribute (A.attribute "open" "") ]
                            ]
            , test "a proposal that waits offers Create and Discard, and no form yet" <|
                \_ ->
                    stepRunHtml loadedModel
                        |> Expect.all
                            [ Query.has [ Selector.tag "button", Selector.containing [ Selector.text "Create…" ] ]
                            , Query.has [ Selector.tag "button", Selector.containing [ Selector.text "Discard…" ] ]
                            , Query.hasNot [ Selector.attribute (A.attribute "data-issue-form" "create") ]
                            ]
            , test "pressing Create asks for the similar issues, not for the creation" <|
                \_ ->
                    stepRunHtml loadedModel
                        |> Query.find [ Selector.tag "button", Selector.containing [ Selector.text "Create…" ] ]
                        |> Event.simulate Event.click
                        |> Event.expect (OpenCreate proposalId)
            , test "the create form shows the similar issues first and the button says Create anyway" <|
                \_ ->
                    let
                        model =
                            loadedModel
                                |> step (OpenCreate proposalId)
                                |> step (GotSimilar proposalId (Ok similarIssues))
                    in
                    stepRunHtml model
                        |> Expect.all
                            [ Query.has [ Selector.text "#3 Build fails on GHC 9.8" ]
                            , Query.has [ Selector.tag "a", Selector.attribute (A.href "https://github.com/acme/lib/issues/3"), Selector.attribute (A.rel "noopener noreferrer") ]
                            , Query.has [ Selector.tag "button", Selector.containing [ Selector.text "Create anyway" ] ]
                            , Query.hasNot [ Selector.tag "button", Selector.containing [ Selector.text "Create issue" ] ]
                            ]
            , test "with no similar issue the button says Create issue, disabled until a name is typed" <|
                \_ ->
                    let
                        model =
                            loadedModel
                                |> step (OpenCreate proposalId)
                                |> step (GotSimilar proposalId (Ok []))
                                |> step (SetBy proposalId "")
                    in
                    stepRunHtml model
                        |> Expect.all
                            [ Query.has [ Selector.text "No similar open issue found." ]
                            , Query.has [ Selector.tag "button", Selector.disabled True, Selector.containing [ Selector.text "Create issue" ] ]
                            ]
            , test "the discard form asks a name and a reason" <|
                \_ ->
                    stepRunHtml (step (OpenDiscard proposalId) loadedModel)
                        |> Expect.all
                            [ Query.has [ Selector.text "Your name" ]
                            , Query.has [ Selector.text "Reason" ]
                            , Query.has [ Selector.tag "button", Selector.disabled True, Selector.containing [ Selector.text "Discard" ] ]
                            ]
            , test "a created proposal links its GitHub issue in a new tab and offers no control" <|
                \_ ->
                    let
                        model =
                            step (GotOutcome proposalId (Ok (Decided createdProposal))) loadedModel
                    in
                    stepRunHtml model
                        |> Expect.all
                            [ Query.has
                                [ Selector.tag "a"
                                , Selector.attribute (A.href "https://github.com/acme/lib/issues/7")
                                , Selector.attribute (A.target "_blank")
                                , Selector.attribute (A.rel "noopener noreferrer")
                                , Selector.text "acme/lib#7"
                                ]
                            , Query.hasNot [ Selector.tag "button", Selector.containing [ Selector.text "Create…" ] ]
                            ]
            , test "an issue address that is not https://github.com is shown as text, never linked" <|
                \_ ->
                    let
                        hostile =
                            { createdProposal | issueUrl = Just "https://github.com.evil.example/x", issueNumber = Nothing }

                        scheme =
                            { createdProposal | id = "other", issueUrl = Just "javascript:alert(1)", issueNumber = Nothing }
                    in
                    Expect.equal [ Nothing, Nothing, Nothing, Just "https://github.com/a/b/issues/1" ]
                        [ Maybe.andThen IssueData.githubIssueUrl hostile.issueUrl
                        , Maybe.andThen IssueData.githubIssueUrl scheme.issueUrl
                        , IssueData.githubIssueUrl "https://github.com/"
                        , IssueData.githubIssueUrl "https://github.com/a/b/issues/1"
                        ]
            , test "a discarded proposal shows who discarded it and why" <|
                \_ ->
                    stepRunHtml (step (GotOutcome proposalId (Ok (Decided discardedProposal))) loadedModel)
                        |> Query.has [ Selector.text "discarded by ana: known problem" ]
            , test "a step run with no proposal shows no section, and a failed read says so" <|
                \_ ->
                    let
                        none =
                            step (GotStepRunProposals stepRunKey (Ok [])) Issues.empty

                        failed =
                            step (GotStepRunProposals stepRunKey (Err Api.NotFound)) Issues.empty
                    in
                    Expect.all
                        [ \_ -> Query.hasNot [ Selector.text "Proposed issues" ] (stepRunHtml none)
                        , \_ -> Query.has [ Selector.text "does not serve issue proposals" ] (stepRunHtml failed)
                        ]
                        ()
            , test "proposals read for another step run are not shown" <|
                \_ ->
                    Query.fromHtml (View.stepRunSection "steprun|poc|r1/other/-/1" loadedModel)
                        |> Query.hasNot [ Selector.text "Proposed issues" ]
            , test "showing a step run reads its proposals and forgets the previous ones" <|
                \_ ->
                    let
                        ( model, _ ) =
                            Issues.stepRunChanged "steprun|poc|r1/other/-/1" loadedModel
                    in
                    Expect.equal ( Issues.NotAsked, Issues.Loading "steprun|poc|r1/other/-/1" )
                        ( Issues.stepRunProposals stepRunKey model, model.stepRun )
            ]
        , describe "the To approve page"
            [ test "lists the proposals that wait, with Create and Discard" <|
                \_ ->
                    App.view (pageModel Issues.empty approvalsWithProposals)
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.has [ Selector.id "approvals-issue-proposals" ]
                            , Query.has [ Selector.text "Build fails on GHC 9.8" ]
                            , Query.has [ Selector.text "poc" ]
                            , Query.has [ Selector.tag "button", Selector.containing [ Selector.text "Create…" ] ]
                            , Query.has [ Selector.tag "button", Selector.containing [ Selector.text "Discard…" ] ]
                            ]
            , test "a proposal decided on this page leaves the block at once" <|
                \_ ->
                    let
                        decided =
                            step (GotOutcome proposalId (Ok (Decided createdProposal))) Issues.empty
                    in
                    App.view (pageModel decided approvalsWithProposals)
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.id "approvals-issue-proposals" ]
            , test "with no proposal the page is the one it was" <|
                \_ ->
                    App.view (pageModel Issues.empty (Approvals.accept (Time.millisToPosix 0) (emptyAnswer ()) Approvals.empty))
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.id "approvals-issue-proposals" ]
            , test "the actions are wired to the page's messages" <|
                \_ ->
                    App.view (pageModel Issues.empty approvalsWithProposals)
                        |> Query.fromHtml
                        |> Query.find [ Selector.tag "button", Selector.containing [ Selector.text "Discard…" ] ]
                        |> Event.simulate Event.click
                        |> Event.expect (State.IssueMsg (OpenDiscard proposalId))
            ]
        , describe "the page state"
            [ test "a decision through the page's update keeps the answer and asks for the approvals again" <|
                \_ ->
                    let
                        ( next, _ ) =
                            State.update (State.IssueMsg (GotOutcome proposalId (Ok (Decided createdProposal)))) (pageModel loadedModel approvalsWithProposals)
                    in
                    Expect.equal Created (Issues.current next.issues waitingProposal).status
            , test "an expired session on a decision is shown as an expired session" <|
                \_ ->
                    let
                        ( next, _ ) =
                            State.update (State.IssueMsg (GotOutcome proposalId (Err Api.Unauthorized))) (pageModel loadedModel approvalsWithProposals)
                    in
                    Expect.equal True next.sessionExpired
            ]
        ]


emptyAnswer : () -> ApprovalData.Approvals
emptyAnswer () =
    { count = 0, digest = Nothing, items = [], spaces = [], issueProposals = [], libraryProposals = [] }
