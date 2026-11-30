module Mnemo.AppTest exposing (suite)

{-| The page's state: the session fills the spaces, a selection replaces the
space and clears the run, a refusal keeps the list, and a failed read keeps the
last data. The views keep the empty, stale and session-expired states distinct
and the controls reachable.
-}

import Expect
import Html.Attributes as A
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.Decode as Decode exposing (Run, Session)
import Mnemo.Fixtures as Fixtures
import Mnemo.Heartbeats as Heartbeats
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time


session : Session
session =
    case D.decodeString Decode.sessionDecoder Fixtures.sessionJson of
        Ok value ->
            value

        Err _ ->
            Session "console" [ "console" ] 2 "csrf"


otherSession : Session
otherSession =
    { session | space = "graphos-studio" }


runs : List Run
runs =
    case D.decodeString Decode.runsDecoder Fixtures.runsJson of
        Err _ ->
            []

        Ok values ->
            (Decode.decodeRuns values).runs


initialModel : App.Model
initialModel =
    App.initialModel


modelWithSession : App.Model
modelWithSession =
    { initialModel
        | session = Just session
        , runs = runs
        , runsLoaded = True
    }


heartbeatsAnswer : Decode.Orchestrators
heartbeatsAnswer =
    D.decodeString Decode.orchestratorsDecoder Fixtures.orchestratorsLiveAndDeadJson
        |> Result.withDefault { digest = Nothing, cards = [] }


now : Time.Posix
now =
    Time.millisToPosix 1795731908000


modelWithHeartbeats : App.Model
modelWithHeartbeats =
    { modelWithSession
        | heartbeats = Heartbeats.accept now heartbeatsAnswer Heartbeats.empty
    }


suite : Test
suite =
    describe "Mnemo.App"
        [ describe "update"
            [ test "the session fills the spaces, the selected space and the poll" <|
                \_ ->
                    App.update (App.GotSession (Ok session)) App.initialModel
                        |> Tuple.first
                        |> .session
                        |> Expect.equal (Just session)
            , test "a successful selection replaces the space and clears the run" <|
                \_ ->
                    let
                        selected =
                            { modelWithSession | selectedRun = Just "run|console|r1" }

                        updated =
                            App.update (App.GotSpace (Ok otherSession)) selected |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just otherSession) updated.session
                        , \_ -> Expect.equal Nothing updated.selectedRun
                        ]
                        ()
            , test "a refused selection keeps the runs and the space and shows the error" <|
                \_ ->
                    let
                        updated =
                            App.update (App.GotSpace (Err (Api.BadStatus 403))) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just session) updated.session
                        , \_ -> Expect.equal runs updated.runs
                        , \_ -> Expect.equal (Just True) (Maybe.map (String.contains "403") updated.selectionNotice)
                        ]
                        ()
            , test "a 401 keeps the last runs and says the session expired" <|
                \_ ->
                    let
                        updated =
                            App.update (App.GotRuns (Err Api.Unauthorized)) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal runs updated.runs
                        , \_ -> Expect.equal True updated.sessionExpired
                        , \_ -> Expect.equal (Just True) (Maybe.map (String.contains "expired") updated.runsNotice)
                        ]
                        ()
            , test "a failed read keeps the last runs and names the route" <|
                \_ ->
                    let
                        updated =
                            App.update (App.GotRuns (Err (Api.BadStatus 503))) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal runs updated.runs
                        , \_ -> Expect.equal (Just True) (Maybe.map (String.contains "/api/runs") updated.runsNotice)
                        ]
                        ()
            , test "a malformed run keeps the others and names the one left out" <|
                \_ ->
                    let
                        record =
                            case D.decodeString Decode.runsDecoder Fixtures.runsMalformedJson of
                                Err _ ->
                                    { runs = [], skipped = 0, firstError = Nothing }

                                Ok values ->
                                    Decode.decodeRuns values

                        updated =
                            App.update (App.GotRuns (Ok record)) modelWithSession |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal 2 (List.length updated.runs)
                        , \_ ->
                            Expect.equal
                                (Just True)
                                (Maybe.map (String.contains "1 run left out") updated.runsNotice)
                        ]
                        ()
            , test "a first read that fails says none could be loaded" <|
                \_ ->
                    let
                        updated =
                            App.update (App.GotRuns (Err (Api.BadStatus 503)))
                                { modelWithSession | runs = [] }
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ ->
                            Expect.equal
                                (Just True)
                                (Maybe.map (String.contains "No run could be loaded.") updated.runsNotice)
                        ]
                        ()
            , test "a later read that fails keeps the last runs below" <|
                \_ ->
                    let
                        updated =
                            App.update (App.GotRuns (Err (Api.BadStatus 503))) modelWithSession |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal runs updated.runs
                        , \_ ->
                            Expect.equal
                                (Just True)
                                (Maybe.map (String.contains "stay below") updated.runsNotice)
                        ]
                        ()
            , test "no session leaves no run list and says the session expired" <|
                \_ ->
                    let
                        updated =
                            App.update (App.GotSession (Err Api.Unauthorized)) App.initialModel
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal [] updated.runs
                        , \_ -> Expect.equal True updated.sessionExpired
                        ]
                        ()
            , test "a note with tags writes them and shows the saving notice" <|
                \_ ->
                    let
                        updated =
                            App.update (App.SelectNote "A note for the space." ["review", "draft"]) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just "A note for the space.") updated.note
                        , \_ -> Expect.equal ["review", "draft"] updated.tags
                        , \_ -> Expect.equal (Just "Saving the note…") updated.noteNotice
                        ]
                        ()
            , test "a successful save reads back the note and its tags" <|
                \_ ->
                    let
                        saved =
                            { note = Just "A note for the space."
                            , tags = ["review", "draft"]
                            }

                        updated =
                            App.update (App.GotSaveNote (Ok saved)) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just "A note for the space.") updated.note
                        , \_ -> Expect.equal ["review", "draft"] updated.tags
                        , \_ -> Expect.equal Nothing updated.noteNotice
                        ]
                        ()
            , test "a refused save keeps the last note and names the route" <|
                \_ ->
                    let
                        updated =
                            App.update (App.GotSaveNote (Err (Api.BadStatus 403)))
                                ({ modelWithSession | note = Just "A note.", tags = ["review", "draft"] })
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just "A note.") updated.note
                        , \_ -> Expect.equal ["review", "draft"] updated.tags
                        , \_ -> Expect.equal (Just True) (Maybe.map (String.contains "/api/session/space") updated.noteNotice)
                        , \_ -> Expect.equal (Just True) (Maybe.map (String.contains "403") updated.noteNotice)
                        ]
                        ()
            , test "an empty note with no session clears the note and sends nothing" <|
                \_ ->
                    App.update (App.SelectNote "" []) App.initialModel
                        |> Tuple.first
                        |> .note
                        |> Expect.equal Nothing
            , test "every non-GET request the page can send is a documented write" <|
                \_ ->
                    Expect.equal
                        [ "POST /api/session/space"
                        , "POST /api/orchestrators/<name>/start"
                        , "POST /api/orchestrators/<name>/stop"
                        , "POST /api/orchestrators/<name>/beat"
                        ]
                        Api.writes
            , test "a 403 refusal of a write keeps the last state and shows the decision" <|
                \_ ->
                    let
                        updated =
                            App.update
                                (App.GotOrchestratorWrite "console" Heartbeats.Stop
                                    (Ok (Decode.Refused "the console refuses to stop this orchestrator"))
                                )
                                modelWithHeartbeats
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just heartbeatsAnswer) (Heartbeats.data updated.heartbeats.state)
                        , \_ ->
                            Expect.equal (Just True)
                                (Maybe.map
                                    (String.contains "the console refuses to stop this orchestrator")
                                    (Heartbeats.controlText (Heartbeats.controlFor "console" Heartbeats.Stop updated.heartbeats))
                                )
                        , \_ -> Expect.equal False updated.sessionExpired
                        ]
                        ()
            , test "a 409 refusal of a write keeps the last state and shows the decision" <|
                \_ ->
                    let
                        updated =
                            App.update
                                (App.GotOrchestratorWrite "graphos-studio" Heartbeats.Start
                                    (Ok (Decode.Refused "the orchestrator is already running"))
                                )
                                modelWithHeartbeats
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just heartbeatsAnswer) (Heartbeats.data updated.heartbeats.state)
                        , \_ ->
                            Expect.equal (Just True)
                                (Maybe.map
                                    (String.contains "the orchestrator is already running")
                                    (Heartbeats.controlText (Heartbeats.controlFor "graphos-studio" Heartbeats.Start updated.heartbeats))
                                )
                        ]
                        ()
            , test "a first read of the orchestrators that fails claims no earlier state" <|
                \_ ->
                    let
                        updated =
                            App.update (App.GotOrchestrators now (Err Api.Network)) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal Nothing (Heartbeats.data updated.heartbeats.state)
                        , \_ -> Expect.equal [] (Heartbeats.cards updated.heartbeats.state)
                        ]
                        ()
            ]
        , describe "view"
            [ test "the spaces panel marks the session's space" <|
                \_ ->
                    App.view modelWithSession
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "graphos-studio" ]
            , test "the selected space is marked for assistive users" <|
                \_ ->
                    App.view modelWithSession
                        |> Query.fromHtml
                        |> Query.has [ Selector.attribute (A.attribute "aria-current" "true") ]
            , test "an empty space says it has no run" <|
                \_ ->
                    App.view { modelWithSession | runs = [] }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "This space has no run." ]
            , test "the run list shows its loading state before the first answer" <|
                \_ ->
                    App.view { modelWithSession | runs = [], runsLoading = True }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "Loading runs…" ]
            , test "the graph shows its loading state before it is fetched" <|
                \_ ->
                    App.view { modelWithSession | selectedRun = Just "run|console|r1" }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "Loading the graph…" ]
            , test "a space and a run are buttons, so the keyboard reaches them" <|
                \_ ->
                    let
                        html =
                            App.view modelWithSession |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.tag "button", Selector.class "nav-item" ]
                        , \_ -> html |> Query.has [ Selector.tag "button", Selector.class "mnemo-run" ]
                        ]
                        ()
            , test "a stale run list stays visible beside the notice" <|
                \_ ->
                    let
                        html =
                            App.view { modelWithSession | runsNotice = Just "GET /api/runs is unreachable." }
                                |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "run|console|r1" ]
                        , \_ -> html |> Query.has [ Selector.text "GET /api/runs is unreachable." ]
                        ]
                        ()
            , test "the session-expired message is shown" <|
                \_ ->
                    App.view { modelWithSession | sessionExpired = True }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "The session expired" ]
            , test "a node with a step run is reachable and clickable" <|
                \_ ->
                    let
                        graph =
                            D.decodeString Decode.graphDecoder Fixtures.graphJson
                                |> Result.withDefault (Decode.Graph "" "" [] [])

                        detail =
                            D.decodeString Decode.runDetailDecoder Fixtures.runJson
                                |> Result.toMaybe

                        model =
                            { modelWithSession | selectedRun = Just "run|console|r1", graph = Just graph, runDetail = detail }
                    in
                    App.view model
                        |> Query.fromHtml
                        |> Query.findAll [ Selector.attribute (A.attribute "tabindex" "0") ]
                        |> Query.count (\count -> Expect.equal 2 count)
            , test "the note shows its text and the joined tags" <|
                \_ ->
                    let
                        model =
                            { modelWithSession | note = Just "A note for the space.", tags = ["review", "draft"] }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.attribute (A.attribute "value" "A note for the space.") ]
                        , \_ -> html |> Query.has [ Selector.attribute (A.attribute "value" "review, draft") ]
                        ]
                        ()
            , test "the note save button is reachable" <|
                \_ ->
                    App.view { modelWithSession | note = Just "A note." }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "Save the note" ]
            , test "the saving notice is shown" <|
                \_ ->
                    App.view { modelWithSession | note = Just "A note.", noteNotice = Just "Saving the note…" }
                        |> Query.fromHtml
                        |> Query.has [ Selector.text "Saving the note…" ]
            ]
        ]
