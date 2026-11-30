module Mnemo.HeartbeatsTest exposing (suite)

{-| The Heartbeats view: every configured orchestrator, the summary, the age of
a heartbeat that never changes the state, and the four states of the read
(served, empty, not served, stale). Every answer comes from a fixture; no test
reaches a console.
-}

import Expect
import Html.Attributes as A
import Json.Decode as D
import Json.Encode as E
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.State as State
import Mnemo.Decode as Decode exposing (Card, Orchestrators, Session)
import Mnemo.Fixtures as Fixtures
import Mnemo.Heartbeats as Heartbeats
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time


decode : a -> D.Decoder a -> String -> a
decode fallback decoder raw =
    D.decodeString decoder raw |> Result.withDefault fallback


session : Session
session =
    decode (Session "console" [] 2 "") Decode.sessionDecoder Fixtures.sessionJson


otherSession : Session
otherSession =
    { session | space = "graphos-studio" }


listAnswer : Orchestrators
listAnswer =
    decode { digest = Nothing, cards = [] } Decode.orchestratorsDecoder Fixtures.orchestratorsLiveAndDeadJson


emptyAnswer : Orchestrators
emptyAnswer =
    decode { digest = Nothing, cards = [] } Decode.orchestratorsDecoder Fixtures.orchestratorsNoneConfiguredJson


emptyCard : Card
emptyCard =
    { name = ""
    , space = ""
    , directory = ""
    , live = False
    , pid = Nothing
    , host = Nothing
    , lastHeartbeat = Nothing
    , sequence = Nothing
    , held = Nothing
    , launched = Nothing
    , leftToPerson = Nothing
    , causes = []
    , restarts = Nothing
    , lastExit = Nothing
    , log = Nothing
    , workflows = []
    , controls = { start = False, stop = False, beat = False }
    , holding = []
    }


liveCard : Card
liveCard =
    listAnswer.cards
        |> List.head
        |> Maybe.withDefault emptyCard


deadCard : Card
deadCard =
    listAnswer.cards
        |> List.drop 1
        |> List.head
        |> Maybe.withDefault emptyCard


writeOutcome : String -> Decode.WriteOutcome
writeOutcome raw =
    decode (Decode.Refused "") Decode.writeOutcomeDecoder raw


startAnswer : Decode.WriteOutcome
startAnswer =
    writeOutcome Fixtures.writeStartSuccessJson


stopAnswer : Decode.WriteOutcome
stopAnswer =
    writeOutcome Fixtures.writeStopSuccessJson


beatAnswer : Decode.WriteOutcome
beatAnswer =
    writeOutcome Fixtures.writeBeatSuccessJson


{-| 2026-11-26T22:25:08Z, the live card's heartbeat.
-}
atHeartbeat : Time.Posix
atHeartbeat =
    Time.millisToPosix 1795731908000


threeMinutesLater : Time.Posix
threeMinutesLater =
    Time.millisToPosix (1795731908000 + 180000)


anHourLater : Time.Posix
anHourLater =
    Time.millisToPosix (1795731908000 + 3600000)


loadedAnswer : Orchestrators -> Time.Posix -> Heartbeats.Model
loadedAnswer answer now =
    Heartbeats.accept now answer Heartbeats.empty


model : Orchestrators -> Time.Posix -> App.Model
model answer now =
    let
        base =
            App.initialModel
    in
    { base
        | session = Just session
        , origin = "http://localhost:8080"
        , now = now
        , heartbeats = loadedAnswer answer now
    }


suite : Test
suite =
    describe "Mnemo.Heartbeats"
        [ describe "summary"
            [ test "one live of two configured" <|
                \_ ->
                    Heartbeats.summary (Heartbeats.Loaded { data = listAnswer, readAt = atHeartbeat })
                        |> Expect.equal (Just "1 live of 2")
            , test "no orchestrator configured is zero of zero" <|
                \_ ->
                    Heartbeats.summary (Heartbeats.Loaded { data = emptyAnswer, readAt = atHeartbeat })
                        |> Expect.equal (Just "0 live of 0")
            , test "a dead orchestrator stays in the total" <|
                \_ ->
                    let
                        answer =
                            { listAnswer | cards = [ deadCard ] }
                    in
                    Heartbeats.summary (Heartbeats.Loaded { data = answer, readAt = atHeartbeat })
                        |> Expect.equal (Just "0 live of 1")
            , test "a console without the route shows no summary" <|
                \_ ->
                    Heartbeats.summary Heartbeats.NotServed
                        |> Expect.equal Nothing
            ]
        , describe "the age of a heartbeat"
            [ test "live: three minutes old and still live" <|
                \_ ->
                    let
                        text =
                            Heartbeats.heartbeatText threeMinutesLater liveCard
                    in
                    Expect.all
                        [ \_ -> Expect.equal True (String.contains "2026-11-26T22:25:08Z" text)
                        , \_ -> Expect.equal True (String.contains "3 minutes old" text)
                        , \_ -> Expect.equal "Live" (Heartbeats.liveText liveCard)
                        ]
                        ()
            , test "the age never changes the state: an hour old stays live" <|
                \_ ->
                    Expect.all
                        [ \_ -> Expect.equal "Live" (Heartbeats.liveText liveCard)
                        , \_ -> Expect.equal True (String.contains "1 hour old" (Heartbeats.heartbeatText anHourLater liveCard))
                        ]
                        ()
            , test "a dead orchestrator with a heartbeat is shown as dead" <|
                \_ ->
                    Expect.equal "Not live (dead)" (Heartbeats.liveText deadCard)
            , test "an orchestrator with no heartbeat is shown as never started" <|
                \_ ->
                    let
                        never =
                            { deadCard | lastHeartbeat = Nothing, pid = Nothing }
                    in
                    Expect.all
                        [ \_ -> Expect.equal "Never started" (Heartbeats.liveText never)
                        , \_ -> Expect.equal "No heartbeat has been recorded." (Heartbeats.heartbeatText anHourLater never)
                        ]
                        ()
            ]
        , describe "the answer"
            [ test "an unchanged digest replaces nothing" <|
                \_ ->
                    let
                        loaded =
                            Heartbeats.accept atHeartbeat listAnswer Heartbeats.empty
                    in
                    Heartbeats.accept threeMinutesLater listAnswer loaded
                        |> Expect.equal loaded
            , test "a changed digest replaces the list" <|
                \_ ->
                    let
                        loaded =
                            Heartbeats.accept atHeartbeat listAnswer Heartbeats.empty

                        changed =
                            { listAnswer | digest = Just "changed" }
                    in
                    Heartbeats.cards (Heartbeats.accept threeMinutesLater changed loaded |> .state)
                        |> Expect.equal changed.cards
            , test "a failed poll keeps the last list as stale" <|
                \_ ->
                    let
                        loaded =
                            Heartbeats.accept atHeartbeat listAnswer Heartbeats.empty

                        stale =
                            Heartbeats.fail threeMinutesLater "GET /api/orchestrators is unreachable." loaded
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just listAnswer) (Heartbeats.data stale.state)
                        , \_ -> Expect.equal (Just "1 live of 2") (Heartbeats.summary stale.state)
                        , \_ ->
                            case stale.state of
                                Heartbeats.Stale value ->
                                    Expect.equal atHeartbeat value.readAt

                                _ ->
                                    Expect.fail "a failed poll did not mark the state stale"
                        ]
                        ()
            , test "a console that does not serve the route has no state" <|
                \_ ->
                    let
                        notServed =
                            Heartbeats.notServed (Heartbeats.accept atHeartbeat listAnswer Heartbeats.empty)
                    in
                    Expect.all
                        [ \_ -> Expect.equal Nothing (Heartbeats.data notServed.state)
                        , \_ -> Expect.equal [] (Heartbeats.cards notServed.state)
                        ]
                        ()
            ]
        , describe "the held runs"
            [ test "two held runs on two spaces, with every column" <|
                \_ ->
                    let
                        rows =
                            Heartbeats.heldRuns (Heartbeats.Loaded { data = listAnswer, readAt = atHeartbeat })
                    in
                    Expect.equal
                        [ { run = "run|console|r1"
                          , workflow = "dev-plan"
                          , space = "console"
                          , pid = Just 4300
                          , host = Just "console.local"
                          , since = "2026-11-26T22:20:00Z"
                          , what = "the cause decided moves it"
                          }
                        , { run = "run|graphos-studio|r2"
                          , workflow = "build"
                          , space = "graphos-studio"
                          , pid = Just 4301
                          , host = Just "console.local"
                          , since = "2026-11-26T22:10:00Z"
                          , what = "the next heartbeat launches it"
                          }
                        ]
                        rows
            , test "no run process held now means no row" <|
                \_ ->
                    let
                        answer =
                            { listAnswer
                                | cards = List.map (\card -> { card | holding = [] }) listAnswer.cards
                            }
                    in
                    Heartbeats.heldRuns (Heartbeats.Loaded { data = answer, readAt = atHeartbeat })
                        |> Expect.equal []
            , test "the table shows both rows, each on its space and since when" <|
                \_ ->
                    App.view (model listAnswer threeMinutesLater)
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "run|console|r1"
                            , Selector.text "run|graphos-studio|r2"
                            , Selector.text "2026-11-26T22:20:00Z"
                            , Selector.text "the next heartbeat launches it"
                            ]
            , test "a row selects its run in the runs view of its space" <|
                \_ ->
                    App.view (model listAnswer threeMinutesLater)
                        |> Query.fromHtml
                        |> Query.findAll [ Selector.class "mnemo-held-row" ]
                        |> Query.index 0
                        |> Event.simulate Event.click
                        |> Event.expect (State.SelectHeldRun "console" "run|console|r1")
            , test "no held run shows no table row" <|
                \_ ->
                    let
                        answer =
                            { listAnswer
                                | cards = List.map (\card -> { card | holding = [] }) listAnswer.cards
                            }

                        base =
                            model answer threeMinutesLater
                    in
                    App.view base
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.class "mnemo-held-row" ]
            , test "a row on the selected space selects the run at once" <|
                \_ ->
                    let
                        base =
                            model listAnswer threeMinutesLater

                        updated =
                            App.update (State.SelectHeldRun "console" "run|console|r1") base
                                |> Tuple.first
                    in
                    Expect.equal (Just "run|console|r1") updated.selectedRun
            , test "a row on another space changes the space then selects the run" <|
                \_ ->
                    let
                        base =
                            model listAnswer threeMinutesLater

                        pending =
                            App.update (State.SelectHeldRun "graphos-studio" "run|graphos-studio|r2") base
                                |> Tuple.first

                        selected =
                            App.update (State.GotSpace (Ok otherSession)) pending
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just "run|graphos-studio|r2") pending.pendingHeldRun
                        , \_ -> Expect.equal (Just "graphos-studio") (Maybe.map .space selected.session)
                        , \_ -> Expect.equal (Just "run|graphos-studio|r2") selected.selectedRun
                        , \_ -> Expect.equal Nothing selected.pendingHeldRun
                        ]
                        ()
            ]
        , describe "the writes"
            [ test "start posts to /api/orchestrators/<name>/start with the CSRF header and by" <|
                \_ ->
                    Api.orchestratorWrite "console" "start" { csrf = "csrf-token", by = "alice" }
                        |> Expect.equal
                            { method = "POST"
                            , url = "/api/orchestrators/console/start"
                            , headers = [ ( "X-CSRF-Token", "csrf-token" ), ( "Accept", "application/json" ) ]
                            , body = [ ( "by", "alice" ) ]
                            }
            , test "stop and beat post to their own route" <|
                \_ ->
                    Expect.all
                        [ \_ ->
                            Expect.equal "/api/orchestrators/console/stop"
                                (Api.orchestratorWrite "console" "stop" { csrf = "c", by = "a" }).url
                        , \_ ->
                            Expect.equal "/api/orchestrators/console/beat"
                                (Api.orchestratorWrite "console" "beat" { csrf = "c", by = "a" }).url
                        ]
                        ()
            , test "the control waits before a click and is sending after one" <|
                \_ ->
                    let
                        waiting =
                            Heartbeats.empty

                        sending =
                            Heartbeats.begin "console" Heartbeats.Start waiting
                    in
                    Expect.all
                        [ \_ -> Expect.equal Heartbeats.Waiting (Heartbeats.controlFor "console" Heartbeats.Start waiting)
                        , \_ -> Expect.equal Heartbeats.Sending (Heartbeats.controlFor "console" Heartbeats.Start sending)
                        ]
                        ()
            , test "one click, one write: a sending control is not posted again" <|
                \_ ->
                    let
                        once =
                            Heartbeats.begin "console" Heartbeats.Start Heartbeats.empty

                        twice =
                            Heartbeats.begin "console" Heartbeats.Start once
                    in
                    Expect.equal once twice
            , test "a recorded start replaces the dead card with the console's live one" <|
                \_ ->
                    let
                        finished =
                            Heartbeats.finish "graphos-studio" Heartbeats.Start (Ok startAnswer)
                                (Heartbeats.accept atHeartbeat listAnswer Heartbeats.empty)
                    in
                    case List.filter (\card -> card.name == "graphos-studio") (Heartbeats.cards finished.state) of
                        [ card ] ->
                            Expect.all
                                [ \_ -> Expect.equal True card.live
                                , \_ ->
                                    Expect.equal (Just "The graphos-studio orchestrator is now live")
                                        (Heartbeats.controlText (Heartbeats.controlFor "graphos-studio" Heartbeats.Start finished))
                                ]
                                ()

                        _ ->
                            Expect.fail "the start answer did not replace the card"
            , test "a recorded stop shows the stopped orchestrator" <|
                \_ ->
                    let
                        finished =
                            Heartbeats.finish "console" Heartbeats.Stop (Ok stopAnswer)
                                (Heartbeats.accept atHeartbeat listAnswer Heartbeats.empty)
                    in
                    case List.head (Heartbeats.cards finished.state) of
                        Nothing ->
                            Expect.fail "no card"

                        Just card ->
                            Expect.equal ( False, "Not live (dead)" ) ( card.live, Heartbeats.liveText card )
            , test "a recorded beat refreshes the heartbeat and the sequence" <|
                \_ ->
                    let
                        finished =
                            Heartbeats.finish "console" Heartbeats.Beat (Ok beatAnswer)
                                (Heartbeats.accept atHeartbeat listAnswer Heartbeats.empty)
                    in
                    case List.head (Heartbeats.cards finished.state) of
                        Nothing ->
                            Expect.fail "no card"

                        Just card ->
                            Expect.equal ( Just "2026-11-26T22:27:08Z", Just 4 ) ( card.lastHeartbeat, card.sequence )
            , test "a refused write shows the console's decision and keeps the last card" <|
                \_ ->
                    let
                        finished =
                            Heartbeats.finish "console" Heartbeats.Stop
                                (Ok (Decode.Refused "the orchestrator is already running"))
                                (Heartbeats.accept atHeartbeat listAnswer Heartbeats.empty)
                    in
                    Expect.all
                        [ \_ ->
                            Expect.equal (Just "Refused: the orchestrator is already running")
                                (Heartbeats.controlText (Heartbeats.controlFor "console" Heartbeats.Stop finished))
                        , \_ -> Expect.equal (Just listAnswer) (Heartbeats.data finished.state)
                        ]
                        ()
            , test "no answer shows the error and offers to try again" <|
                \_ ->
                    let
                        finished =
                            Heartbeats.finish "console" Heartbeats.Stop (Err Api.Network)
                                (Heartbeats.accept atHeartbeat listAnswer Heartbeats.empty)

                        control =
                            Heartbeats.controlFor "console" Heartbeats.Stop finished
                    in
                    Expect.all
                        [ \_ -> Expect.equal False (Heartbeats.isSending control)
                        , \_ ->
                            Expect.equal (Just True)
                                (Maybe.map (String.contains "/api/orchestrators/console/stop") (Heartbeats.controlText control))
                        ]
                        ()
            , test "a control is offered only when the state and the console allow it" <|
                \_ ->
                    Expect.all
                        [ \_ -> Expect.equal True (Heartbeats.canOffer deadCard Heartbeats.Start)
                        , \_ -> Expect.equal False (Heartbeats.canOffer deadCard Heartbeats.Stop)
                        , \_ -> Expect.equal False (Heartbeats.canOffer deadCard Heartbeats.Beat)
                        , \_ -> Expect.equal True (Heartbeats.canOffer liveCard Heartbeats.Stop)
                        , \_ -> Expect.equal True (Heartbeats.canOffer liveCard Heartbeats.Beat)
                        , \_ -> Expect.equal False (Heartbeats.canOffer liveCard Heartbeats.Start)
                        ]
                        ()
            ]
        , describe "the view"
            [ test "several spaces: both orchestrators are listed, each on its space" <|
                \_ ->
                    App.view (model listAnswer threeMinutesLater)
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "console"
                            , Selector.text "graphos-studio"
                            , Selector.text " · 1 live of 2 orchestrators"
                            ]
            , test "live: the card is live and its heartbeat is three minutes old" <|
                \_ ->
                    App.view (model listAnswer threeMinutesLater)
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "Live"
                            , Selector.text "Last heartbeat 2026-11-26T22:25:08Z (3 minutes old), sequence 3"
                            ]
            , test "the age never changes the state: an hour old is still live" <|
                \_ ->
                    App.view (model listAnswer anHourLater)
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "Live"
                            , Selector.text "Last heartbeat 2026-11-26T22:25:08Z (1 hour old), sequence 3"
                            ]
            , test "a dead orchestrator is shown as dead, never hidden" <|
                \_ ->
                    App.view (model listAnswer threeMinutesLater)
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "Not live (dead)", Selector.text "graphos-studio" ]
            , test "a never-started orchestrator is shown with no heartbeat" <|
                \_ ->
                    let
                        never =
                            { deadCard | lastHeartbeat = Nothing, pid = Nothing, host = Nothing }
                    in
                    App.view (model { listAnswer | cards = [ never ] } threeMinutesLater)
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "Never started"
                            , Selector.text "No heartbeat has been recorded."
                            ]
            , test "a console without the route says so, with no state and no summary" <|
                \_ ->
                    let
                        base =
                            model listAnswer threeMinutesLater

                        html =
                            App.view { base | heartbeats = Heartbeats.notServed Heartbeats.empty }
                                |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.text "This console does not serve the orchestrators (GET /api/orchestrators)." ]
                        , \_ -> html |> Query.hasNot [ Selector.id "heartbeats-summary" ]
                        , \_ -> html |> Query.hasNot [ Selector.class "mnemo-heartbeat-card" ]
                        ]
                        ()
            , test "no orchestrator configured says so and shows zero of zero" <|
                \_ ->
                    App.view (model emptyAnswer threeMinutesLater)
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "No orchestrator is configured."
                            , Selector.text " · 0 live of 0 orchestrators"
                            ]
            , test "a failed poll keeps the last list with a stale notice and a retry" <|
                \_ ->
                    let
                        stale =
                            Heartbeats.fail threeMinutesLater "GET /api/orchestrators is unreachable. The last state stays."
                                (loadedAnswer listAnswer atHeartbeat)

                        base =
                            model listAnswer threeMinutesLater
                    in
                    App.view { base | heartbeats = stale }
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "console"
                            , Selector.text "GET /api/orchestrators is unreachable. The last state stays."
                            , Selector.text "Stale: last read 2026-11-26T22:25:08Z."
                            , Selector.text "Retry"
                            ]
            , test "a dead orchestrator is offered Start, the live one Stop and Beat now" <|
                \_ ->
                    App.view (model listAnswer threeMinutesLater)
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "Start"
                            , Selector.text "Stop"
                            , Selector.text "Beat now"
                            ]
            , test "the view shows the console's origin beside the writes" <|
                \_ ->
                    App.view (model listAnswer threeMinutesLater)
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.id "heartbeats-origin"
                            , Selector.text "Writes go to the console at http://localhost:8080"
                            ]
            , test "a control the console does not list is not shown" <|
                \_ ->
                    let
                        quiet =
                            { liveCard | controls = { start = False, stop = False, beat = False } }

                        base =
                            model { listAnswer | cards = [ quiet ] } threeMinutesLater
                    in
                    App.view base
                        |> Query.fromHtml
                        |> Query.hasNot [ Selector.text "Stop" ]
            , test "one click disables the control while the write is posted" <|
                \_ ->
                    let
                        given =
                            model listAnswer threeMinutesLater

                        base =
                            { given | by = "alice" }

                        posted =
                            App.update (State.StartOrchestrator "graphos-studio") base
                                |> Tuple.first
                    in
                    App.view posted
                        |> Query.fromHtml
                        |> Query.find [ Selector.class "mnemo-control-start" ]
                        |> Query.find [ Selector.tag "button" ]
                        |> Query.has [ Selector.attribute (A.disabled True) ]
            , test "loading says it is loading before the first answer" <|
                \_ ->
                    let
                        base =
                            model listAnswer threeMinutesLater
                    in
                    App.view { base | heartbeats = Heartbeats.empty }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "Loading the orchestrators…" ]
            , test "every state has a text, so status is not colour alone" <|
                \_ ->
                    let
                        never =
                            { deadCard | lastHeartbeat = Nothing }

                        answer =
                            { listAnswer | cards = [ liveCard, deadCard, never ] }
                    in
                    App.view (model answer threeMinutesLater)
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "Live"
                            , Selector.text "Not live (dead)"
                            , Selector.text "Never started"
                            ]
            , test "keyboard: a card, a held row and its control are reachable" <|
                \_ ->
                    App.view (model listAnswer threeMinutesLater)
                        |> Query.fromHtml
                        |> Query.findAll [ Selector.attribute (A.tabindex 0) ]
                        |> Query.count (\count -> Expect.atLeast 3 count)
            , test "keyboard: activating Start sends the Start write" <|
                \_ ->
                    App.view (model listAnswer threeMinutesLater)
                        |> Query.fromHtml
                        |> Query.find [ Selector.class "mnemo-control-start" ]
                        |> Query.find [ Selector.tag "button" ]
                        |> Event.simulate Event.click
                        |> Event.expect (State.StartOrchestrator "graphos-studio")
            , test "the session expiring keeps the last state behind the message" <|
                \_ ->
                    let
                        base =
                            model listAnswer threeMinutesLater

                        expired =
                            App.update
                                (State.GotOrchestratorWrite "console" Heartbeats.Stop (Err Api.Unauthorized))
                                base
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal True expired.sessionExpired
                        , \_ -> Expect.equal (Just listAnswer) (Heartbeats.data expired.heartbeats.state)
                        , \_ ->
                            App.view expired
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "The session expired" ]
                        , \_ ->
                            App.view expired
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "console" ]
                        ]
                        ()
            ]
        , describe "update"
            [ test "the entry takes the page's origin as a flag" <|
                \_ ->
                    App.init (E.object [ ( "origin", E.string "http://localhost:8080" ) ])
                        |> Tuple.first
                        |> .origin
                        |> Expect.equal "http://localhost:8080"
            , test "a successful answer loads the cards and the summary" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotOrchestrators threeMinutesLater (Ok listAnswer)) App.initialModel
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal 2 (List.length (Heartbeats.cards updated.heartbeats.state))
                        , \_ -> Expect.equal (Just "1 live of 2") (Heartbeats.summary updated.heartbeats.state)
                        ]
                        ()
            , test "a 404 makes the view say the console does not serve the route" <|
                \_ ->
                    let
                        base =
                            App.initialModel

                        updated =
                            App.update (State.GotOrchestrators threeMinutesLater (Err Api.NotFound))
                                { base | heartbeats = loadedAnswer listAnswer threeMinutesLater }
                                |> Tuple.first
                    in
                    Expect.equal Heartbeats.NotServed updated.heartbeats.state
            , test "a failed poll keeps the last answer" <|
                \_ ->
                    let
                        base =
                            App.initialModel

                        updated =
                            App.update (State.GotOrchestrators threeMinutesLater (Err (Api.BadStatus 503)))
                                { base | heartbeats = loadedAnswer listAnswer threeMinutesLater }
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just listAnswer) (Heartbeats.data updated.heartbeats.state)
                        , \_ -> Expect.equal True (Heartbeats.summary updated.heartbeats.state /= Nothing)
                        ]
                        ()
            ]
        ]
