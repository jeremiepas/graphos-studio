module Mnemo.InspectorDecisionTest exposing (suite)

{-| `mnemo-inspector-decisions`: the Decision section of the node inspector.
The write states are the ones of the thread (`Mnemo.Thread`); the tests open the
node first and read what the inspector shows.
-}

import Dict
import Expect
import Html.Attributes
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.Decode as Decode
import Mnemo.Fixtures as Fixtures
import Mnemo.State as State
import Mnemo.Thread as Thread
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector


runKey : String
runKey =
    "run|poc|waiting-1"


questionStepRun : String
questionStepRun =
    "steprun|poc|waiting-1/ask/-/1"


approvalStepRun : String
approvalStepRun =
    "steprun|poc|waiting-1/gate/-/1"


otherStepRun : String
otherStepRun =
    "steprun|poc|waiting-1/other/-/1"


stepRunKeyOf : String -> String
stepRunKeyOf id =
    case id of
        "ask" ->
            questionStepRun

        "gate" ->
            approvalStepRun

        _ ->
            otherStepRun


stepIdOf : String -> String
stepIdOf key =
    if key == questionStepRun then
        "ask"

    else if key == approvalStepRun then
        "gate"

    else
        "other"


step : String -> String -> Decode.Step
step id status =
    { id = id
    , status = status
    , reason = Nothing
    , stepRuns =
        [ { key = stepRunKeyOf id
          , item = Nothing
          , attempt = 1
          , status = status
          , reason = Nothing
          , started = "2026-11-22T00:00:00Z"
          , ended = Nothing
          }
        ]
    , gate = Nothing
    }


inbox : List Decode.Decision
inbox =
    D.decodeString Decode.inboxDecoder Fixtures.inboxJson
        |> Result.withDefault []


detailOf : String -> Decode.StepRunDetail
detailOf key =
    { key = key
    , status = "waiting"
    , attempt = 1
    , reason = Nothing
    , started = Just "2026-11-22T00:00:00Z"
    , ended = Nothing
    , cardTokens = 10
    , promptTokens = 20
    , output = Nothing
    , outputText = Nothing
    , page = Nothing
    , log = Nothing
    , traceId = Nothing
    , spanId = Nothing
    , grafanaUrl = Nothing
    , logPruned = False
    , evidenceChecks = []
    , changes = Nothing
    , grants = []
    , trace = Nothing
    }


{-| The page with the run `waiting-1` selected, its inbox loaded and the node
`stepRun` open. The person has typed the name `ana`.
-}
openOn : String -> State.Model
openOn stepRun =
    let
        base =
            State.initialModel

        proposal =
            base.proposal

        thread =
            base.thread

        run =
            { key = runKey
            , workflow = "dev-plan"
            , status = "waiting"
            , started = "2026-11-22T00:00:00Z"
            , ended = Nothing
            , stepRuns = 2
            , waiting = 2
            , tokens = Nothing
            , params = Nothing
            , stoppedBy = Nothing
            , held = False
            }
    in
    { base
        | session = Just (Decode.Session "console" [ "console" ] 2 "csrf" Nothing)
        , selectedRun = Just runKey
        , runDetail = Just { run = run, steps = [ step "ask" "waiting", step "gate" "waiting", step "other" "done" ] }
        , graph = Just (Decode.Graph runKey "dev-plan" [] [])
        , proposal = { proposal | by = "ana" }
        , thread = { thread | inbox = inbox }
        , selectedStep = Just (stepIdOf stepRun)
        , stepRun = Just (detailOf stepRun)
    }


recordedWrite : Int -> String -> Maybe String -> Api.WriteResult
recordedWrite status message author =
    { status = status
    , message = message
    , author = author
    , time = Just "2026-11-22T04:00:00Z"
    }


inspector : State.Model -> Query.Single State.Msg
inspector model =
    App.view model
        |> Query.fromHtml
        |> Query.find [ Selector.id "mnemo-inspector" ]


suite : Test
suite =
    describe "mnemo-inspector-decisions"
        [ test "a question draws the field of its answer schema and an answer control" <|
            \_ ->
                inspector (openOn questionStepRun)
                    |> Expect.all
                        [ Query.has [ Selector.text "Decision", Selector.text "Which files hold the rules?" ]
                        , Query.has [ Selector.text "Files *", Selector.text "Send the answer" ]
                        ]
        , test "an approval draws an approve control and no answer field" <|
            \_ ->
                inspector (openOn approvalStepRun)
                    |> Expect.all
                        [ Query.has [ Selector.tag "button", Selector.text "Approve" ]
                        , Query.hasNot [ Selector.text "Files *" ]
                        ]
        , test "an approval shows the summary of what is approved before its control" <|
            \_ ->
                let
                    html =
                        inspector (openOn approvalStepRun)
                in
                Expect.all
                    [ \_ ->
                        html
                            |> Query.find [ Selector.class "mnemo-approval-summary" ]
                            |> Expect.all
                                [ Query.has [ Selector.text approvalStepRun ]
                                , Query.has [ Selector.text "Sign the report." ]
                                ]
                    , \_ ->
                        html
                            |> Query.find [ Selector.class "mnemo-thread-controls" ]
                            |> Query.children []
                            |> Query.first
                            |> Query.has [ Selector.class "mnemo-approval-summary" ]
                    ]
                    ()
        , test "the Decision section comes before Status" <|
            \_ ->
                inspector (openOn approvalStepRun)
                    |> Query.findAll [ Selector.class "mnemo-inspector-section" ]
                    |> Query.first
                    |> Query.has [ Selector.attribute (Html.Attributes.attribute "aria-label" "Decision") ]
        , test "a node with no pending decision shows no Decision section" <|
            \_ ->
                let
                    model =
                        openOn "steprun|poc|waiting-1/other/-/1"
                in
                inspector model
                    |> Expect.all
                        [ Query.hasNot [ Selector.text "Decision" ]
                        , Query.hasNot [ Selector.text "Approve" ]
                        , Query.has [ Selector.text "Status" ]
                        ]
        , test "no node open shows no inspector and so no decision" <|
            \_ ->
                let
                    model =
                        openOn approvalStepRun
                in
                App.view { model | selectedStep = Nothing, stepRun = Nothing }
                    |> Query.fromHtml
                    |> Query.hasNot [ Selector.text "Approve" ]
        , test "an approval sends one write and is shown after the console recorded it" <|
            \_ ->
                let
                    ( sending, cmd ) =
                        State.update (State.Approve approvalStepRun) (openOn approvalStepRun)

                    ( updated, refresh ) =
                        State.update
                            (State.GotApprove approvalStepRun (Ok (recordedWrite 200 "" (Just "ana"))))
                            sending
                in
                Expect.all
                    [ \_ -> Expect.equal Thread.WriteSending (Thread.writeFor approvalStepRun sending.thread)
                    , \_ -> Expect.notEqual Cmd.none cmd
                    , \_ -> Expect.notEqual Cmd.none refresh
                    , \_ ->
                        inspector updated
                            |> Query.has [ Selector.text "The console recorded the approval of ana at 2026-11-22T04:00:00Z." ]
                    , \_ ->
                        inspector updated
                            |> Query.hasNot [ Selector.text "Approve" ]
                    ]
                    ()
        , test "while an approval is in flight the control is disabled and says so" <|
            \_ ->
                let
                    ( sending, _ ) =
                        State.update (State.Approve approvalStepRun) (openOn approvalStepRun)
                in
                inspector sending
                    |> Expect.all
                        [ Query.has [ Selector.text "Sending the approval…" ]
                        , Query.has [ Selector.tag "button", Selector.disabled True, Selector.text "Approve" ]
                        ]
        , test "an approval without a name sends nothing" <|
            \_ ->
                let
                    model =
                        openOn approvalStepRun

                    proposal =
                        model.proposal

                    ( same, cmd ) =
                        State.update (State.Approve approvalStepRun) { model | proposal = { proposal | by = "" } }
                in
                Expect.all
                    [ \_ -> Expect.equal Thread.WriteIdle (Thread.writeFor approvalStepRun same.thread)
                    , \_ -> Expect.equal Cmd.none cmd
                    ]
                    ()
        , test "a 200 answer is shown only after the console recorded it" <|
            \_ ->
                let
                    ( updated, _ ) =
                        State.update
                            (State.GotAnswer questionStepRun (Ok (recordedWrite 200 "" (Just "ana"))))
                            (openOn questionStepRun)
                in
                Expect.all
                    [ \_ ->
                        case Thread.writeFor questionStepRun updated.thread of
                            Thread.WriteDone write ->
                                Expect.equal 200 write.status

                            _ ->
                                Expect.fail "the answer is not shown as recorded"
                    , \_ ->
                        inspector updated
                            |> Query.has [ Selector.text "The console recorded the answer of ana at 2026-11-22T04:00:00Z." ]
                    ]
                    ()
        , test "a 409 answer shows the decision that won and offers no action again" <|
            \_ ->
                let
                    ( updated, cmd ) =
                        State.update
                            (State.GotAnswer questionStepRun (Ok (recordedWrite 409 "ana answered first" (Just "ana"))))
                            (openOn questionStepRun)
                in
                Expect.all
                    [ \_ ->
                        case Thread.writeFor questionStepRun updated.thread of
                            Thread.WriteRefused write ->
                                Expect.equal 409 write.status

                            _ ->
                                Expect.fail "the conflict is not shown as a refusal"
                    , \_ -> Expect.equal Cmd.none cmd
                    , \_ ->
                        inspector updated
                            |> Query.has [ Selector.text "Another decision won (HTTP 409), of ana. ana answered first" ]
                    , \_ -> inspector updated |> Query.hasNot [ Selector.text "Send the answer" ]
                    ]
                    ()
        , test "a 422 answer keeps the typed answer and shows the message next to the form" <|
            \_ ->
                let
                    ( typed, _ ) =
                        State.update (State.SetAnswer questionStepRun "files" "rules.md") (openOn questionStepRun)

                    ( updated, cmd ) =
                        State.update
                            (State.GotAnswer questionStepRun (Ok (recordedWrite 422 "files must be an array" Nothing)))
                            typed
                in
                Expect.all
                    [ \_ -> Expect.equal (Dict.fromList [ ( "files", "rules.md" ) ]) (Thread.draftFor questionStepRun updated.thread)
                    , \_ -> Expect.equal Cmd.none cmd
                    , \_ ->
                        inspector updated
                            |> Query.find [ Selector.class "mnemo-thread-controls" ]
                            |> Expect.all
                                [ Query.has [ Selector.text "files must be an array" ]
                                , Query.has [ Selector.text "Send the answer" ]
                                ]
                    ]
                    ()
        , test "a 401 answer says the session expired" <|
            \_ ->
                let
                    ( updated, _ ) =
                        State.update
                            (State.GotAnswer questionStepRun (Err Api.Unauthorized))
                            (openOn questionStepRun)
                in
                inspector updated
                    |> Query.has [ Selector.text "401 from /inbox/<step-run>/answer: the session expired." ]
        , test "the fields and controls are labelled and reachable by keyboard" <|
            \_ ->
                inspector (openOn questionStepRun)
                    |> Expect.all
                        [ Query.has [ Selector.tag "label", Selector.text "Files *" ]
                        , Query.has [ Selector.tag "label", Selector.text "Your name" ]
                        , Query.has [ Selector.tag "input" ]
                        , Query.has [ Selector.tag "button", Selector.text "Send the answer" ]
                        , Query.has [ Selector.attribute (Html.Attributes.attribute "aria-label" "Decision") ]
                        ]
        ]
