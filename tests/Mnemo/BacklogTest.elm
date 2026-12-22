module Mnemo.BacklogTest exposing (suite)

{-| The Backlog view (`mnemo-backlog`): the decoder against the pinned
`GET /api/workflows/backlog` answer, the filters and the order, the bodies of a
start and of a queued start, the control rules and the page. No test reaches a
console.
-}

import Dict
import Expect
import Html.Attributes as A
import Json.Decode as D
import Json.Encode as E
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.Backlog as Backlog exposing (Outcome(..))
import Mnemo.BacklogData as Data exposing (Backlog, Filter(..), Item)
import Mnemo.Decode as Decode exposing (Session)
import Mnemo.Fixtures as Fixtures
import Mnemo.State as State
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time


noCounts : Data.RunCounts
noCounts =
    { passed = 0, failed = 0, cancelled = 0, running = 0, queued = 0, waiting = 0, stopped = 0, abandoned = 0, total = 0 }


empty : Backlog
empty =
    { counts = { workflows = 0, neverStarted = 0, allCancelled = 0 }, digest = Nothing, workflows = [] }


answer : Backlog
answer =
    D.decodeString Data.backlogDecoder Fixtures.backlogJson
        |> Result.withDefault empty


item : String -> Item
item name =
    answer.workflows
        |> List.filter (\w -> w.workflow == name)
        |> List.head
        |> Maybe.withDefault
            { workflow = "missing"
            , description = Nothing
            , available = False
            , params = []
            , reason = Nothing
            , source = Nothing
            , change = Nothing
            , created = Nothing
            , runs = noCounts
            , lastRun = Nothing
            , neverStarted = False
            , allCancelled = False
            , requires = []
            , blocked = False
            , queuedBy = []
            }


names : List Item -> List String
names =
    List.map .workflow


session : Session
session =
    D.decodeString Decode.sessionDecoder Fixtures.sessionJson
        |> Result.withDefault { space = "console", spaces = [], poll = 2, csrf = "", apiVersion = Nothing }


at : Time.Posix
at =
    Time.millisToPosix 1796119920000


loaded : Backlog.Model
loaded =
    Backlog.accept at answer Backlog.empty


model : Backlog.Model -> App.Model
model backlog =
    let
        base =
            App.initialModel
    in
    { base | session = Just { session | csrf = "csrf-of-the-session" }, now = at, backlog = backlog, listView = "backlog" }


withName : String -> App.Model -> App.Model
withName name app =
    let
        proposal =
            app.proposal
    in
    { app | proposal = { proposal | by = name } }


page : Backlog.Model -> Query.Single State.Msg
page backlog =
    App.view (model backlog |> withName "ana") |> Query.fromHtml


withItems : List Item -> Backlog.Model
withItems items =
    Backlog.accept at { answer | digest = Just "x", workflows = items } Backlog.empty


suite : Test
suite =
    describe "the Backlog view"
        [ describe "the decoder"
            [ test "the pinned answer holds five workflows, the counts and the digest" <|
                \_ ->
                    Expect.all
                        [ \_ -> Expect.equal { workflows = 5, neverStarted = 3, allCancelled = 1 } answer.counts
                        , \_ -> Expect.equal (Just "3a9f31122b40fe8fa276d2c0908d4248") answer.digest
                        , \_ ->
                            Expect.equal [ "hlib-build-a", "hlib-build-b", "hlib-build-c", "hlib-build-d", "mnemo-plan" ]
                                (names answer.workflows)
                        ]
                        ()
            , test "hlib-build-a counts its runs by status and names its last run" <|
                \_ ->
                    let
                        a =
                            item "hlib-build-a"
                    in
                    Expect.all
                        [ \_ -> Expect.equal [ 1, 1, 1, 3 ] [ a.runs.passed, a.runs.failed, a.runs.queued, a.runs.total ]
                        , \_ -> Expect.equal (Just ( "run|poc|r3", "queued", "2026-12-01T08:14:00Z" )) (Maybe.map (\l -> ( l.run, l.status, l.started )) a.lastRun)
                        , \_ -> Expect.equal [ "hlib-build-a" ] (item "hlib-build-b").queuedBy
                        , \_ -> Expect.equal (Just "a") a.change
                        , \_ -> Expect.equal Nothing a.source
                        ]
                        ()
            , test "hlib-build-d is blocked by hlib-build-c, whose only run was cancelled" <|
                \_ ->
                    let
                        d =
                            item "hlib-build-d"
                    in
                    Expect.all
                        [ \_ -> Expect.equal True d.blocked
                        , \_ -> Expect.equal [ { workflow = "hlib-build-c", passed = False, lastStatus = Just "cancelled" } ] d.requires
                        , \_ -> Expect.equal (Just "blocked by hlib-build-c (last run cancelled)") (Data.blockedText d)
                        ]
                        ()
            , test "a workflow with a passed prerequisite is not blocked and has no blocker text" <|
                \_ ->
                    Expect.equal ( False, Nothing )
                        (let
                            b =
                                item "hlib-build-b"
                         in
                         ( b.blocked, Data.blockedText b )
                        )
            , test "mnemo-plan has no change and no requirement" <|
                \_ ->
                    Expect.equal ( Nothing, [] )
                        (let
                            p =
                                item "mnemo-plan"
                         in
                         ( p.change, p.requires )
                        )
            , test "a source object decodes to its path, and null to nothing" <|
                \_ ->
                    let
                        withSource =
                            String.replace "\"source\":null,\"workflow\":\"mnemo-plan\"" "\"source\":{\"path\":\"mnemo/workflows/mnemo-plan.yaml\"},\"workflow\":\"mnemo-plan\"" Fixtures.backlogJson
                    in
                    Expect.equal (Ok (Just "mnemo/workflows/mnemo-plan.yaml"))
                        (D.decodeString Data.backlogDecoder withSource
                            |> Result.map (\b -> b.workflows |> List.reverse |> List.head |> Maybe.andThen .source)
                        )
            , test "a renamed required field is an error" <|
                \_ ->
                    Expect.err (D.decodeString Data.backlogDecoder (String.replace "\"never_started\":3" "\"unstarted\":3" Fixtures.backlogJson))
            , test "the start answers decode: a launch is launched, a null launch is queued" <|
                \_ ->
                    Expect.all
                        [ \_ -> Expect.equal (Ok { run = "run|poc|r1", status = "stopped", launched = True }) (D.decodeString Data.startedDecoder Fixtures.startJson)
                        , \_ ->
                            Expect.equal (Ok { run = "run|poc|r1", status = "stopped", launched = False })
                                (D.decodeString Data.startedDecoder (String.replace "\"launch\":{\"log\":\"/log/r1.log\",\"pid\":4242}" "\"launch\":null" Fixtures.startJson))
                        ]
                        ()
            ]
        , describe "filters and order"
            [ test "never started is the default and keeps the workflows with no run" <|
                \_ ->
                    Expect.equal [ "hlib-build-b", "hlib-build-d", "mnemo-plan" ]
                        (names (Data.visible Backlog.empty.filter answer.workflows))
            , test "the toggle adds the workflows whose runs were all cancelled" <|
                \_ ->
                    Expect.equal [ "hlib-build-b", "hlib-build-c", "hlib-build-d", "mnemo-plan" ]
                        (names (Data.visible NeverOrCancelled answer.workflows))
            , test "show all keeps every workflow" <|
                \_ ->
                    Expect.equal 5 (List.length (Data.visible All answer.workflows))
            , test "the filter keys round trip, and an unknown key is the default" <|
                \_ ->
                    Expect.equal [ NeverStarted, NeverOrCancelled, All, NeverStarted ]
                        (List.map Data.filterFromKey [ "never", "cancelled", "all", "other" ])
            , test "unblocked comes first, then the oldest created, a missing date last" <|
                \_ ->
                    let
                        base =
                            item "mnemo-plan"

                        make name blocked created =
                            { base | workflow = name, blocked = blocked, created = created }
                    in
                    Expect.equal [ "old", "new", "undated", "blocked-old" ]
                        (names
                            (Data.sorted
                                [ make "blocked-old" True (Just "2026-01-01T00:00:00Z")
                                , make "undated" False Nothing
                                , make "new" False (Just "2026-12-01T00:00:00Z")
                                , make "old" False (Just "2026-02-01T00:00:00Z")
                                ]
                            )
                        )
            , test "equal rank keeps the console's order" <|
                \_ ->
                    Expect.equal [ "hlib-build-b", "mnemo-plan", "hlib-build-d" ]
                        (names (Data.sorted (Data.visible NeverStarted answer.workflows)))
            , test "the nav count is counts.never_started, whatever the filter" <|
                \_ ->
                    let
                        all =
                            { loaded | filter = All }
                    in
                    Expect.equal ( Just 3, Just 3, Nothing ) ( Backlog.count loaded, Backlog.count all, Backlog.count Backlog.empty )
            ]
        , describe "the start and the queue"
            [ test "a start sends workflow, params and by, and nothing else" <|
                \_ ->
                    Expect.equal "{\"workflow\":\"mnemo-plan\",\"params\":{\"topic\":\"x\"},\"by\":\"ana\"}"
                        (E.encode 0 (Api.startBody { workflow = "mnemo-plan", params = [ ( "topic", "x" ) ], by = "ana" }))
            , test "a queue sends the same body and \"queue\": true" <|
                \_ ->
                    Expect.equal "{\"workflow\":\"mnemo-plan\",\"params\":{\"topic\":\"x\"},\"by\":\"ana\",\"queue\":true}"
                        (E.encode 0 (Api.queueBody { workflow = "mnemo-plan", params = [ ( "topic", "x" ) ], by = "ana" }))
            , test "both go to POST /api/runs, the one write route of the New proposal panel" <|
                \_ ->
                    Expect.equal True (List.member "POST /api/runs" Api.writes)
            , test "Start sets the row sending and leaves the list as it was" <|
                \_ ->
                    let
                        ( next, _ ) =
                            App.update (State.SendBacklog False "mnemo-plan") (model loaded |> withName "ana")
                    in
                    Expect.equal (Just (Working False)) (Dict.get "mnemo-plan" next.backlog.outcomes)
            , test "Queue sets the row sending as a queue" <|
                \_ ->
                    let
                        ( next, _ ) =
                            App.update (State.SendBacklog True "mnemo-plan") (model loaded |> withName "ana")
                    in
                    Expect.equal (Just (Working True)) (Dict.get "mnemo-plan" next.backlog.outcomes)
            , test "nothing is sent for a blocked workflow, a missing name or a blank parameter" <|
                \_ ->
                    let
                        sent name app =
                            App.update (State.SendBacklog False name) app |> Tuple.first |> .backlog |> .outcomes |> Dict.isEmpty |> not

                        withParam =
                            withItems
                                [ let
                                    p =
                                        item "mnemo-plan"
                                  in
                                  { p | params = [ "topic" ] }
                                ]
                    in
                    Expect.equal [ False, False, False ]
                        [ sent "hlib-build-d" (model loaded |> withName "ana")
                        , sent "mnemo-plan" (model loaded)
                        , sent "mnemo-plan" (model withParam |> withName "ana")
                        ]
            , test "an unavailable workflow is disabled with the console's reason" <|
                \_ ->
                    let
                        p =
                            { available = False, reason = Just "the definition is not imported", params = [] }

                        base =
                            item "mnemo-plan"
                    in
                    Expect.equal (Just "the definition is not imported")
                        (Backlog.actionBlocked "ana" { base | available = p.available, reason = p.reason } loaded)
            , test "a blocked workflow is disabled and says by what" <|
                \_ ->
                    Expect.equal (Just "Blocked by hlib-build-c (last run cancelled).")
                        (Backlog.actionBlocked "ana" (item "hlib-build-d") loaded)
            , test "the typed parameters go out in the order the workflow declares them" <|
                \_ ->
                    let
                        base =
                            item "mnemo-plan"

                        wf =
                            { base | params = [ "topic", "change" ] }

                        typed =
                            loaded |> Backlog.setParam "mnemo-plan" "change" "c" |> Backlog.setParam "mnemo-plan" "topic" "t"
                    in
                    Expect.equal [ ( "topic", "t" ), ( "change", "c" ) ] (Backlog.params wf typed)
            ]
        , describe "the answers"
            [ test "202 is shown as accepted and 202 queued as queued, with the run" <|
                \_ ->
                    Expect.equal
                        [ Done { run = "run|poc|r1", queued = False, launched = True }
                        , Done { run = "run|poc|r1", queued = True, launched = False }
                        ]
                        (List.filterMap identity
                            [ Backlog.finish "w" False (Ok (Api.BacklogAccepted { run = "run|poc|r1", status = "stopped", launched = True })) loaded |> .outcomes |> Dict.get "w"
                            , Backlog.finish "w" True (Ok (Api.BacklogAccepted { run = "run|poc|r1", status = "stopped", launched = False })) loaded |> .outcomes |> Dict.get "w"
                            ]
                        )
            , test "409 names the live run, 400 carries the console's message" <|
                \_ ->
                    let
                        refusal status message key =
                            Backlog.finish "w" False (Ok (Api.BacklogRefused { status = status, message = message, key = key, run = Nothing })) loaded
                                |> .outcomes
                                |> Dict.get "w"
                    in
                    Expect.equal
                        [ Just (Refusal { status = 409, message = "a run is live", live = Just "run|poc|r9" })
                        , Just (Refusal { status = 400, message = "bad body", live = Nothing })
                        ]
                        [ refusal 409 "a run is live" (Just "run|poc|r9"), refusal 400 "bad body" Nothing ]
            , test "a 404 of the route says the console does not offer the backlog" <|
                \_ ->
                    let
                        ( next, _ ) =
                            App.update (State.GotBacklog at (Err Api.NotFound)) (model Backlog.empty)
                    in
                    Expect.equal Backlog.NotServed next.backlog.list
            , test "a failed read keeps the last answer, marked stale" <|
                \_ ->
                    let
                        ( next, _ ) =
                            App.update (State.GotBacklog at (Err Api.Network)) (model loaded)
                    in
                    Expect.equal (Just 5) (Backlog.data next.backlog |> Maybe.map (.workflows >> List.length))
            , test "an accepted start asks for the backlog again" <|
                \_ ->
                    let
                        ( next, _ ) =
                            App.update
                                (State.GotBacklogSend "mnemo-plan" True (Ok (Api.BacklogAccepted { run = "r", status = "stopped", launched = False })))
                                (model loaded)
                    in
                    Expect.equal (Just (Done { run = "r", queued = True, launched = False })) (Dict.get "mnemo-plan" next.backlog.outcomes)
            ]
        , describe "the page"
            [ test "the nav entry carries the count of workflows never started" <|
                \_ ->
                    page loaded |> Query.has [ Selector.text "Backlog (3)" ]
            , test "the default view lists the three workflows never started, not the others" <|
                \_ ->
                    Expect.all
                        [ \_ -> page loaded |> Query.findAll [ Selector.class "mnemo-backlog-card" ] |> Query.count (Expect.equal 3)
                        , \_ -> page loaded |> Query.hasNot [ card "hlib-build-c" ]
                        , \_ -> page loaded |> Query.has [ card "hlib-build-d" ]
                        ]
                        ()
            , test "the toggle shows the workflow whose runs were all cancelled" <|
                \_ ->
                    page { loaded | filter = NeverOrCancelled }
                        |> Query.has [ card "hlib-build-c" ]
            , test "unblocked workflows are listed before blocked ones" <|
                \_ ->
                    page loaded
                        |> Query.findAll [ Selector.class "mnemo-backlog-card" ]
                        |> Query.index -1
                        |> Query.has [ card "hlib-build-d" ]
            , test "a row shows its description, change, source, requirement and queued_by" <|
                \_ ->
                    page loaded
                        |> Query.find [ card "hlib-build-b" ]
                        |> Query.has
                            [ Selector.text "Build hlib-build-b"
                            , Selector.text "change b"
                            , Selector.text "source not found"
                            , Selector.text "hlib-build-a (passed)"
                            , Selector.text "Queued by hlib-build-a"
                            ]
            , test "a blocked row says by what and disables Start and Queue" <|
                \_ ->
                    let
                        row =
                            page loaded |> Query.find [ card "hlib-build-d" ]
                    in
                    Expect.all
                        [ \_ -> row |> Query.has [ Selector.text "Blocked by hlib-build-c (last run cancelled)" ]
                        , \_ -> row |> Query.find [ Selector.tag "button", Selector.containing [ Selector.text "Start" ] ] |> Query.has [ Selector.disabled True ]
                        , \_ -> row |> Query.find [ Selector.tag "button", Selector.containing [ Selector.text "Queue" ] ] |> Query.has [ Selector.disabled True ]
                        ]
                        ()
            , test "Start and Queue of a free row send their own messages" <|
                \_ ->
                    let
                        row =
                            page loaded |> Query.find [ card "mnemo-plan" ]

                        press label =
                            row
                                |> Query.find [ Selector.tag "button", Selector.containing [ Selector.text label ] ]
                                |> Event.simulate Event.click
                                |> Event.toResult
                    in
                    Expect.equal [ Ok (State.SendBacklog False "mnemo-plan"), Ok (State.SendBacklog True "mnemo-plan") ]
                        [ press "Start", press "Queue" ]
            , test "without a name both are disabled and ask for it" <|
                \_ ->
                    let
                        row =
                            App.view (model loaded) |> Query.fromHtml |> Query.find [ card "mnemo-plan" ]
                    in
                    Expect.all
                        [ \_ -> row |> Query.has [ Selector.text "Type your name first." ]
                        , \_ -> row |> Query.find [ Selector.tag "button", Selector.containing [ Selector.text "Start" ] ] |> Query.has [ Selector.disabled True ]
                        ]
                        ()
            , test "a workflow with parameters draws a field each" <|
                \_ ->
                    let
                        base =
                            item "mnemo-plan"
                    in
                    page (withItems [ { base | params = [ "topic", "change" ] } ])
                        |> Query.find [ card "mnemo-plan" ]
                        |> Query.findAll [ Selector.tag "input" ]
                        |> Query.count (Expect.equal 2)
            , test "the last run links to the run in the Runs view" <|
                \_ ->
                    page { loaded | filter = NeverOrCancelled }
                        |> Query.find [ card "hlib-build-c" ]
                        |> Query.find [ Selector.tag "button", Selector.containing [ Selector.text "r4" ] ]
                        |> Event.simulate Event.click
                        |> Event.expect (State.OpenBacklogRun "run|poc|r4")
            , test "the console's answer is shown inline: queued, refused" <|
                \_ ->
                    let
                        queued =
                            Backlog.finish "mnemo-plan" True (Ok (Api.BacklogAccepted { run = "run|poc|r1", status = "stopped", launched = False })) loaded

                        refused =
                            Backlog.finish "mnemo-plan" False (Ok (Api.BacklogRefused { status = 409, message = "a run is live", key = Just "run|poc|r9", run = Nothing })) loaded
                    in
                    Expect.all
                        [ \_ -> page queued |> Query.has [ Selector.text "The console queued the run run|poc|r1 (202)" ]
                        , \_ -> page refused |> Query.has [ Selector.text "The console refused (HTTP 409): a run is live" ]
                        ]
                        ()
            , test "a console without the route says so" <|
                \_ ->
                    page (Backlog.notServed Backlog.empty)
                        |> Query.has [ Selector.text "This console does not offer the backlog yet" ]
            , test "an empty never-started list says every workflow has a run" <|
                \_ ->
                    page (withItems [ item "hlib-build-a" ])
                        |> Query.has [ Selector.text "Every workflow of this space has a run." ]
            ]
        ]


card : String -> Selector.Selector
card name =
    Selector.attribute (A.attribute "data-workflow" name)
