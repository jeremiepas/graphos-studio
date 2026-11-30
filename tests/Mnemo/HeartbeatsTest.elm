module Mnemo.HeartbeatsTest exposing (suite)

{-| The Heartbeats view: every configured orchestrator, the summary, the age of
a heartbeat that never changes the state, and the four states of the read
(served, empty, not served, stale). Every answer comes from a fixture; no test
reaches a console.
-}

import Expect
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.App as App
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
                        |> Event.expect (App.SelectHeldRun "console" "run|console|r1")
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
                            App.update (App.SelectHeldRun "console" "run|console|r1") base
                                |> Tuple.first
                    in
                    Expect.equal (Just "run|console|r1") updated.selectedRun
            , test "a row on another space changes the space then selects the run" <|
                \_ ->
                    let
                        base =
                            model listAnswer threeMinutesLater

                        pending =
                            App.update (App.SelectHeldRun "graphos-studio" "run|graphos-studio|r2") base
                                |> Tuple.first

                        selected =
                            App.update (App.GotSpace (Ok otherSession)) pending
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
                                (loadedAnswer listAnswer threeMinutesLater)

                        base =
                            model listAnswer threeMinutesLater
                    in
                    App.view { base | heartbeats = stale }
                        |> Query.fromHtml
                        |> Query.has
                            [ Selector.text "console"
                            , Selector.text "GET /api/orchestrators is unreachable. The last state stays."
                            , Selector.text "Retry"
                            ]
            ]
        , describe "update"
            [ test "a successful answer loads the cards and the summary" <|
                \_ ->
                    let
                        updated =
                            App.update (App.GotOrchestrators threeMinutesLater (Ok listAnswer)) App.initialModel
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
                            App.update (App.GotOrchestrators threeMinutesLater (Err Api.NotFound))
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
                            App.update (App.GotOrchestrators threeMinutesLater (Err (Api.BadStatus 503)))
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
