module Mnemo.ApprovalsTest exposing (suite)

{-| The To approve view (`mnemo-to-approve`): the decoder against the pinned
`GET /api/approvals` answer, the requests built from the `approve` descriptor
(form and JSON, with and without `select_space`), the control rules (409, other
refusals, never approved before the console answered), and the page. No test
reaches a console.
-}

import Dict
import Expect
import Html.Attributes as A
import Json.Decode as D
import Json.Encode as E
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.ApprovalData as Data exposing (Approval, Approvals, Kind(..), RequestBody(..))
import Mnemo.Approvals as Approvals
import Mnemo.Decode as Decode exposing (Session)
import Mnemo.Fixtures as Fixtures
import Mnemo.State as State
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time


empty : Approvals
empty =
    { count = 0, digest = Nothing, items = [], spaces = [], issueProposals = [], libraryProposals = [] }


answer : Approvals
answer =
    D.decodeString Data.approvalsDecoder Fixtures.approvalsJson
        |> Result.withDefault empty


blank : Approval
blank =
    { id = "missing"
    , kind = RunStep
    , space = ""
    , title = "missing"
    , since = Nothing
    , effect = { text = "", unblocks = [] }
    , links = Dict.empty
    , pullRequests = Nothing
    , planFiles = Nothing
    , evidence = Nothing
    , openPoints = { tasks = Nothing, personTasks = Nothing, checks = Nothing }
    , summary = Nothing
    , refuse = Nothing
    , approve = { method = "POST", path = "/", bodyKind = "form", selectSpace = Nothing, available = False, reason = Nothing }
    , unavailable = Dict.empty
    }


runStep : Approval
runStep =
    List.head answer.items |> Maybe.withDefault blank


deliveryGate : Approval
deliveryGate =
    List.drop 1 answer.items |> List.head |> Maybe.withDefault blank


session : Session
session =
    D.decodeString Decode.sessionDecoder Fixtures.sessionJson
        |> Result.withDefault { space = "console", spaces = [], poll = 2, csrf = "", apiVersion = Nothing }


at : Time.Posix
at =
    Time.millisToPosix 1796119920000


loaded : Approvals.Model
loaded =
    Approvals.accept at answer Approvals.empty


model : Approvals.Model -> App.Model
model approvals =
    let
        base =
            App.initialModel
    in
    { base | session = Just { session | csrf = "csrf-of-the-session" }, now = at, approvals = approvals }


withName : String -> App.Model -> App.Model
withName name app =
    let
        proposal =
            app.proposal
    in
    { app | proposal = { proposal | by = name } }


onApprovals : App.Model -> App.Model
onApprovals app =
    { app | listView = "approvals" }


withApprove : (Data.Route -> Data.Route) -> Approval -> Approval
withApprove change item =
    { item | approve = change item.approve }


replaceItem : Approval -> Approvals.Model -> Approvals.Model
replaceItem item approvals =
    Approvals.accept at
        { answer
            | items =
                List.map
                    (\other ->
                        if other.id == item.id then
                            item

                        else
                            other
                    )
                    answer.items
            , digest = Just "changed"
        }
        approvals


bodyText : Data.Request -> String
bodyText request =
    case request.body of
        FormBody text ->
            text

        JsonBody value ->
            E.encode 0 value


page : Approvals.Model -> Query.Single State.Msg
page approvals =
    App.view (model approvals |> withName "ana" |> onApprovals) |> Query.fromHtml


suite : Test
suite =
    describe "the To approve view"
        [ describe "the decoder"
            [ test "the pinned answer holds two items, oldest first, and the count" <|
                \_ ->
                    Expect.all
                        [ \_ -> Expect.equal 2 answer.count
                        , \_ -> Expect.equal 2 (List.length answer.items)
                        , \_ -> Expect.equal [ RunStep, DeliveryGate ] (List.map .kind answer.items)
                        , \_ -> Expect.equal (Just "92a56fb29346a26f5925ac9c5009c670") answer.digest
                        , \_ -> Expect.equal [ ( "poc", 2, Nothing ) ] (List.map (\s -> ( s.space, s.count, s.error )) answer.spaces)
                        ]
                        ()
            , test "a run step names its pull request, its plan files and its effect" <|
                \_ ->
                    Expect.all
                        [ \_ -> Expect.equal "dev-c / approve-s1" runStep.title
                        , \_ -> Expect.equal (Just "2026-12-01T10:12:00Z") runStep.since
                        , \_ -> Expect.equal [ "merge-s1", "done" ] runStep.effect.unblocks
                        , \_ ->
                            Expect.equal
                                (Just [ ( "acme/repo#87", ( Just "failed", Just True ) ) ])
                                (Maybe.map (List.map (\pr -> ( pr.repo ++ "#" ++ String.fromInt pr.number, ( pr.ci, pr.mergeable ) ))) runStep.pullRequests)
                        , \_ ->
                            Expect.equal
                                (Just "https://github.com/acme/repo/blob/abc1234/openspec/changes/c/proposal.md")
                                (runStep.planFiles |> Maybe.andThen (.files >> List.head) |> Maybe.andThen .url)
                        , \_ -> Expect.equal (Just [ "3.1 run it against the real gh" ]) runStep.openPoints.personTasks
                        , \_ -> Expect.equal 3 (runStep.evidence |> Maybe.map List.length |> Maybe.withDefault 0)
                        ]
                        ()
            , test "a delivery gate has an unknown since, no plan files, and says why" <|
                \_ ->
                    Expect.all
                        [ \_ -> Expect.equal Nothing deliveryGate.since
                        , \_ -> Expect.equal Nothing deliveryGate.planFiles
                        , \_ -> Expect.equal Nothing deliveryGate.openPoints.tasks
                        , \_ -> Expect.equal (Just "a delivery records no time for reaching a gate, only for approving it") (Data.unavailableReason "since" deliveryGate)
                        , \_ -> Expect.equal (Just "the GitHub sync linked no OpenSpec change to this delivery") (Data.unavailableReason "plan_files" deliveryGate)
                        ]
                        ()
            , test "summary and refuse are null with their reasons, for both kinds" <|
                \_ ->
                    Expect.all
                        (List.concatMap
                            (\item ->
                                [ \_ -> Expect.equal Nothing item.summary
                                , \_ -> Expect.equal Nothing item.refuse
                                , \_ -> Expect.equal True (Data.unavailableReason "refuse" item /= Nothing)
                                , \_ -> Expect.equal True (Data.unavailableReason "summary" item /= Nothing)
                                ]
                            )
                            answer.items
                        )
                        ()
            , test "a renamed required field is an error" <|
                \_ ->
                    Expect.err (D.decodeString Data.approvalsDecoder (String.replace "\"approvals\"" "\"pending\"" Fixtures.approvalsJson))
            ]
        , describe "the requests of the approve descriptor"
            [ test "a form body posts by=<name> to the descriptor path with the session's CSRF" <|
                \_ ->
                    case Data.requestsFor { csrf = "csrf-of-the-session", by = "ana b" } runStep.approve of
                        Just requests ->
                            Expect.all
                                [ \_ -> Expect.equal Nothing requests.select
                                , \_ -> Expect.equal "POST" requests.approve.method
                                , \_ -> Expect.equal "/inbox/steprun%7Cpoc%7Cr1%2Fapprove-s1%2F-%2F1/approve" requests.approve.url
                                , \_ -> Expect.equal "by=ana%20b" (bodyText requests.approve)
                                , \_ ->
                                    Expect.equal
                                        [ ( "X-CSRF-Token", "csrf-of-the-session" ), ( "Accept", "application/json" ) ]
                                        requests.approve.headers
                                ]
                                ()

                        Nothing ->
                            Expect.fail "no request for an available descriptor"
            , test "a json body posts {by} to the delivery route" <|
                \_ ->
                    case Data.requestsFor { csrf = "c", by = "ana" } deliveryGate.approve of
                        Just requests ->
                            Expect.all
                                [ \_ -> Expect.equal "/api/deliveries/SOL-2/approvals/w3" requests.approve.url
                                , \_ -> Expect.equal "{\"by\":\"ana\"}" (bodyText requests.approve)
                                ]
                                ()

                        Nothing ->
                            Expect.fail "no request for an available descriptor"
            , test "select_space is sent first, as the descriptor says" <|
                \_ ->
                    let
                        route =
                            deliveryGate.approve

                        other =
                            { route
                                | selectSpace =
                                    Just
                                        { method = "POST"
                                        , path = "/api/session/space"
                                        , body = E.object [ ( "space", E.string "poc" ) ]
                                        }
                            }
                    in
                    case Data.requestsFor { csrf = "c", by = "ana" } other of
                        Just { select, approve } ->
                            Expect.all
                                [ \_ -> Expect.equal (Just "/api/session/space") (Maybe.map .url select)
                                , \_ -> Expect.equal (Just "{\"space\":\"poc\"}") (Maybe.map bodyText select)
                                , \_ -> Expect.equal (Just [ ( "X-CSRF-Token", "c" ), ( "Accept", "application/json" ) ]) (Maybe.map .headers select)
                                , \_ -> Expect.equal "/api/deliveries/SOL-2/approvals/w3" approve.url
                                ]
                                ()

                        Nothing ->
                            Expect.fail "no requests"
            , test "an unavailable descriptor, a foreign path or an unknown body kind builds nothing" <|
                \_ ->
                    let
                        route =
                            runStep.approve

                        build r =
                            Data.requestsFor { csrf = "c", by = "ana" } r
                    in
                    Expect.all
                        [ \_ -> Expect.equal Nothing (build { route | available = False })
                        , \_ -> Expect.equal Nothing (build { route | path = "//evil.example/approve" })
                        , \_ -> Expect.equal Nothing (build { route | path = "https://evil.example/approve" })
                        , \_ -> Expect.equal Nothing (build { route | bodyKind = "xml" })
                        , \_ -> Expect.equal Nothing (build { route | method = "DELETE" })
                        ]
                        ()
            ]
        , describe "the control"
            [ test "approving needs a name, an available descriptor and a waiting control" <|
                \_ ->
                    Expect.all
                        [ \_ -> Expect.equal (Just "Type your name first.") (Approvals.blockedReason "" runStep loaded)
                        , \_ -> Expect.equal Nothing (Approvals.blockedReason "ana" runStep loaded)
                        , \_ ->
                            Expect.equal (Just "the console cannot write")
                                (Approvals.blockedReason "ana" (withApprove (\r -> { r | available = False, reason = Just "the console cannot write" }) runStep) loaded)
                        ]
                        ()
            , test "ApproveItem without a name sends nothing" <|
                \_ ->
                    let
                        ( next, _ ) =
                            State.update (State.ApproveItem runStep.id) (model loaded)
                    in
                    Expect.equal Approvals.Waiting (Approvals.controlFor runStep.id next.approvals)
            , test "ApproveItem with a name marks the item sending" <|
                \_ ->
                    let
                        ( next, _ ) =
                            State.update (State.ApproveItem runStep.id) (model loaded |> withName "ana")
                    in
                    Expect.equal Approvals.Sending (Approvals.controlFor runStep.id next.approvals)
            , test "ApproveItem of an item with select_space selects the space first" <|
                \_ ->
                    let
                        selecting =
                            withApprove
                                (\r -> { r | selectSpace = Just { method = "POST", path = "/api/session/space", body = E.object [ ( "space", E.string "poc" ) ] } })
                                deliveryGate

                        ( next, _ ) =
                            State.update (State.ApproveItem deliveryGate.id) (model (replaceItem selecting loaded) |> withName "ana")
                    in
                    Expect.equal Approvals.SelectingSpace (Approvals.controlFor deliveryGate.id next.approvals)
            , test "a 2xx is not shown as approved: the item stays until the next read drops it" <|
                \_ ->
                    let
                        done =
                            Approvals.finish runStep.id (Ok Api.WriteDone) loaded
                    in
                    Expect.all
                        [ \_ -> Expect.equal Approvals.Sent (Approvals.controlFor runStep.id done)
                        , \_ -> Expect.equal 2 (List.length (Approvals.items done))
                        , \_ ->
                            Expect.equal 1
                                (Approvals.accept at { answer | items = [ deliveryGate ], digest = Just "after" } done
                                    |> Approvals.items
                                    |> List.length
                                )
                        ]
                        ()
            , test "a 409 closes the control and says who gave it first" <|
                \_ ->
                    let
                        refusal =
                            Decode.approvalRefusalFrom 409 "{\"error\":\"already given\",\"given\":{\"by\":\"bob\",\"at\":\"2026-12-01T11:00:00Z\"}}"

                        closed =
                            Approvals.finish runStep.id (Ok (Api.WriteRefused refusal)) loaded
                    in
                    Expect.all
                        [ \_ -> Expect.equal Approvals.GivenElsewhere (Approvals.controlFor runStep.id closed)
                        , \_ -> Expect.equal (Just "Already given by bob at 2026-12-01T11:00:00Z (HTTP 409).") (Approvals.noticeFor runStep.id closed)
                        ]
                        ()
            , test "another refusal re-opens the control with the console's message" <|
                \_ ->
                    let
                        refusal =
                            Decode.approvalRefusalFrom 403 "{\"error\":\"no write space\"}"

                        reopened =
                            Approvals.finish runStep.id (Ok (Api.WriteRefused refusal)) loaded
                    in
                    Expect.all
                        [ \_ -> Expect.equal Approvals.Waiting (Approvals.controlFor runStep.id reopened)
                        , \_ -> Expect.equal (Just "The console refused the approval (HTTP 403): no write space") (Approvals.noticeFor runStep.id reopened)
                        ]
                        ()
            , test "an unchanged digest redraws nothing and 404 is not served" <|
                \_ ->
                    Expect.all
                        [ \_ -> Expect.equal loaded.list (Approvals.accept (Time.millisToPosix 5) answer loaded).list
                        , \_ ->
                            Expect.equal Approvals.NotServed (Approvals.notServed loaded).list
                        ]
                        ()
            ]
        , describe "the page"
            [ test "the nav carries the count while Runs is open" <|
                \_ ->
                    App.view (model loaded)
                        |> Query.fromHtml
                        |> Query.findAll [ Selector.class "segmented" ]
                        |> Query.index 0
                        |> Query.has [ Selector.text "To approve (2)" ]
            , test "the nav has no count before a read answered" <|
                \_ ->
                    App.view (model Approvals.empty)
                        |> Query.fromHtml
                        |> Query.findAll [ Selector.class "segmented" ]
                        |> Query.index 0
                        |> Query.has [ Selector.exactText "To approve" ]
            , test "choosing To approve sends SelectListView approvals" <|
                \_ ->
                    App.view (model loaded)
                        |> Query.fromHtml
                        |> Query.findAll [ Selector.class "segmented" ]
                        |> Query.index 0
                        |> Query.find [ Selector.containing [ Selector.text "To approve" ] ]
                        |> Event.simulate Event.click
                        |> Event.expect (State.SelectListView "approvals")
            , test "one card per approval, with title, space, kind and effect" <|
                \_ ->
                    let
                        cards =
                            page loaded |> Query.findAll [ Selector.class "mnemo-approval-card" ]
                    in
                    Expect.all
                        [ \_ -> cards |> Query.count (Expect.equal 2)
                        , \_ -> cards |> Query.index 0 |> Query.has [ Selector.text "dev-c / approve-s1", Selector.text "run step", Selector.text "poc", Selector.text "Approving lets the run pass approve-s1" ]
                        , \_ -> cards |> Query.index 1 |> Query.has [ Selector.text "W.3. Approbation", Selector.text "delivery gate" ]
                        ]
                        ()
            , test "the pull request is linked with state, CI and mergeability, and plan files link at the head" <|
                \_ ->
                    let
                        card =
                            page loaded |> Query.findAll [ Selector.class "mnemo-approval-card" ] |> Query.index 0
                    in
                    Expect.all
                        [ \_ -> card |> Query.has [ hrefOf "https://github.com/acme/repo/pull/87", Selector.text "open · CI failed · mergeable" ]
                        , \_ -> card |> Query.has [ hrefOf "https://github.com/acme/repo/blob/abc1234/openspec/changes/c/design.md" ]
                        , \_ -> card |> Query.has [ Selector.text "3.1 run it against the real gh", Selector.text "acme/repo#87: failed check test" ]
                        ]
                        ()
            , test "what the console did not read is shown muted with its reason" <|
                \_ ->
                    let
                        card =
                            page loaded |> Query.findAll [ Selector.class "mnemo-approval-card" ] |> Query.index 1
                    in
                    card
                        |> Expect.all
                            [ Query.has [ Selector.text "the GitHub sync linked no OpenSpec change to this delivery" ]
                            , Query.has [ Selector.text "a delivery records no time for reaching a gate, only for approving it" ]
                            , Query.has [ Selector.text "a delivery gate has no tasks.md of its own" ]
                            , Query.has [ Selector.text "no model summary is generated" ]
                            , Query.has [ Selector.text "Refusing is not available (no gate records a refusal" ]
                            , Query.has [ Selector.class "mnemo-unavailable" ]
                            ]
            , test "there is no refuse button" <|
                \_ ->
                    page loaded
                        |> Query.findAll [ Selector.tag "button", Selector.containing [ Selector.text "Refuse" ] ]
                        |> Query.count (Expect.equal 0)
            , test "Approve is enabled with a name and sends ApproveItem" <|
                \_ ->
                    page loaded
                        |> Query.findAll [ Selector.class "mnemo-approval-control" ]
                        |> Query.index 0
                        |> Query.find [ Selector.tag "button" ]
                        |> Event.simulate Event.click
                        |> Event.expect (State.ApproveItem runStep.id)
            , test "Approve is disabled without a name, and says why" <|
                \_ ->
                    let
                        control =
                            App.view (model loaded |> onApprovals)
                                |> Query.fromHtml
                                |> Query.findAll [ Selector.class "mnemo-approval-control" ]
                                |> Query.index 0
                    in
                    Expect.all
                        [ \_ -> control |> Query.find [ Selector.tag "button" ] |> Query.has [ Selector.disabled True ]
                        , \_ -> control |> Query.has [ Selector.text "Type your name first." ]
                        ]
                        ()
            , test "Approve is disabled with the console's reason when available is false" <|
                \_ ->
                    let
                        blocked =
                            withApprove (\r -> { r | available = False, reason = Just "this step belongs to another space" }) runStep

                        control =
                            page (replaceItem blocked loaded)
                                |> Query.findAll [ Selector.class "mnemo-approval-control" ]
                                |> Query.index 0
                    in
                    Expect.all
                        [ \_ -> control |> Query.find [ Selector.tag "button" ] |> Query.has [ Selector.disabled True ]
                        , \_ -> control |> Query.has [ Selector.text "this step belongs to another space" ]
                        ]
                        ()
            , test "a refused approval shows the console's message inline on its card" <|
                \_ ->
                    let
                        refusal =
                            Decode.approvalRefusalFrom 409 "{\"error\":\"already given\"}"
                    in
                    page (Approvals.finish runStep.id (Ok (Api.WriteRefused refusal)) loaded)
                        |> Query.findAll [ Selector.class "mnemo-approval-card" ]
                        |> Query.index 0
                        |> Expect.all
                            [ Query.has [ Selector.text "The console refused the approval (HTTP 409): already given" ]
                            , Query.find [ Selector.tag "button" ] >> Query.has [ Selector.disabled True ]
                            ]
            , test "a space that could not be read shows its error and the others stay" <|
                \_ ->
                    let
                        broken =
                            { answer | spaces = [ { space = "poc", count = 2, error = Nothing }, { space = "homelab", count = 0, error = Just "the graph is down." } ] }
                    in
                    page (Approvals.accept at broken Approvals.empty)
                        |> Expect.all
                            [ Query.has [ Selector.text "The space homelab could not be read: the graph is down." ]
                            , Query.findAll [ Selector.class "mnemo-approval-card" ] >> Query.count (Expect.equal 2)
                            ]
            , test "a console without the route says it does not offer approvals yet" <|
                \_ ->
                    page (Approvals.notServed Approvals.empty)
                        |> Query.has [ Selector.text "This console does not offer approvals yet" ]
            , test "an empty list says nothing waits" <|
                \_ ->
                    page (Approvals.accept at { answer | items = [], count = 0, digest = Just "none" } Approvals.empty)
                        |> Query.has [ Selector.text "Nothing waits for your approval." ]
            , test "a failed read keeps the last approvals and says so" <|
                \_ ->
                    page (Approvals.fail at "GET /api/approvals: unreachable." loaded)
                        |> Expect.all
                            [ Query.has [ Selector.text "unreachable" ]
                            , Query.findAll [ Selector.class "mnemo-approval-card" ] >> Query.count (Expect.equal 2)
                            ]
            , test "a link that is not http(s) is text, never a link" <|
                \_ ->
                    Expect.equal Nothing (Data.httpUrl (Just "javascript:alert(1)"))
            ]
        , test "the writes the page sends are the ones the page already lists" <|
            \_ ->
                Expect.equal True
                    (List.all (\route -> List.member route Api.writes)
                        [ "POST /api/session/space", "POST /inbox/<step-run>/approve", "POST /api/deliveries/<issue>/approvals/<approval>" ]
                    )
        ]


hrefOf : String -> Selector.Selector
hrefOf url =
    Selector.attribute (A.href url)
