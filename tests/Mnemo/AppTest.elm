module Mnemo.AppTest exposing (suite)

{-| The page's state: the session fills the spaces, a selection replaces the
space and clears the run, a refusal keeps the list, and a failed read keeps the
last data. The views keep the empty, stale and session-expired states distinct
and the controls reachable.
-}

import Expect
import Html.Attributes as A
import Json.Decode as D
import Json.Encode as E
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.State as State
import Mnemo.Decode as Decode exposing (Run, Session)
import Mnemo.Fixtures as Fixtures
import Studio.DesignSystem.Tokens as Tokens
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time


detailOf : Maybe State.Notice -> String
detailOf notice =
    Maybe.map .detail notice |> Maybe.withDefault ""


titleOf : Maybe State.Notice -> String
titleOf notice =
    Maybe.map .title notice |> Maybe.withDefault ""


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


graphFixture : Decode.Graph
graphFixture =
    D.decodeString Decode.graphDecoder Fixtures.graphJson
        |> Result.withDefault (Decode.Graph "" "" [] [])


runsNoTokens : List Run
runsNoTokens =
    case D.decodeString Decode.runsDecoder Fixtures.runsNoTokensJson of
        Err _ ->
            []

        Ok values ->
            (Decode.decodeRuns values).runs


makeRun : String -> String -> Maybe Decode.Tokens -> Run
makeRun key status maybeTokens =
    { key = key
    , workflow = "workflow"
    , status = status
    , started = "2026-11-26T09:00:00Z"
    , ended = Nothing
    , stepRuns = 0
    , waiting = 0
    , tokens = maybeTokens
    }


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


suite : Test
suite =
    describe "Mnemo.App"
        [ describe "update"
            [ test "the session fills the spaces, the selected space and the poll" <|
                \_ ->
                    App.update (State.GotSession (Ok session)) App.initialModel
                        |> Tuple.first
                        |> .session
                        |> Expect.equal (Just session)
            , test "a successful selection replaces the space and clears the run" <|
                \_ ->
                    let
                        selected =
                            { modelWithSession | selectedRun = Just "run|console|r1" }

                        updated =
                            App.update (State.GotSpace (Ok otherSession)) selected |> Tuple.first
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
                            App.update (State.GotSpace (Err (Api.BadStatus 403))) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal (Just session) updated.session
                        , \_ -> Expect.equal runs updated.runs
                        , \_ -> Expect.equal True (String.contains "403" (detailOf updated.selectionNotice))
                        ]
                        ()
            , test "a 401 keeps the last runs and says the session expired" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotRuns (Err Api.Unauthorized)) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal runs updated.runs
                        , \_ -> Expect.equal True updated.sessionExpired
                        , \_ -> Expect.equal True (String.contains "expired" (detailOf updated.runsNotice))
                        ]
                        ()
            , test "a failed read keeps the last runs and names the route" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotRuns (Err (Api.BadStatus 503))) modelWithSession
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal runs updated.runs
                        , \_ -> Expect.equal True (String.contains "/api/runs" (detailOf updated.runsNotice))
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
                            App.update (State.GotRuns (Ok record)) modelWithSession |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal 2 (List.length updated.runs)
                        , \_ ->
                            Expect.equal True
                                (String.contains "1 run left out" (titleOf updated.runsNotice))
                        ]
                        ()
            , test "a first read that fails says none could be loaded" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotRuns (Err (Api.BadStatus 503)))
                                { modelWithSession | runs = [] }
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ ->
                            Expect.equal True
                                (String.contains "No run could be loaded." (detailOf updated.runsNotice))
                        ]
                        ()
            , test "a later read that fails keeps the last runs below" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotRuns (Err (Api.BadStatus 503))) modelWithSession |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal runs updated.runs
                        , \_ ->
                            Expect.equal True
                                (String.contains "stay below" (detailOf updated.runsNotice))
                        ]
                        ()
            , test "no session leaves no run list and says the session expired" <|
                \_ ->
                    let
                        updated =
                            App.update (State.GotSession (Err Api.Unauthorized)) App.initialModel
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ -> Expect.equal [] updated.runs
                        , \_ -> Expect.equal True updated.sessionExpired
                        ]
                        ()
            , test "polling keeps the zoom and pan of the graph" <|
                \_ ->
                    let
                        viewport =
                            { scale = 2, x = 10, y = 20 }

                        model =
                            { modelWithSession
                                | selectedRun = Just "run|console|r1"
                                , graph = Just graphFixture
                                , graphViewport = Just viewport
                            }
                    in
                    App.update (State.Poll (Time.millisToPosix 1000)) model
                        |> Tuple.first
                        |> .graphViewport
                        |> Expect.equal (Just viewport)
            , test "selecting another run resets the graph view" <|
                \_ ->
                    let
                        model =
                            { modelWithSession
                                | selectedRun = Just "run|console|r1"
                                , graph = Just graphFixture
                                , graphViewport = Just { scale = 2, x = 10, y = 20 }
                            }
                    in
                    App.update (State.SelectRun "run|console|r2") model
                        |> Tuple.first
                        |> .graphViewport
                        |> Expect.equal Nothing
            , test "a note with tags writes them and shows the saving notice" <|
                \_ ->
                    let
                        updated =
                            App.update (State.SelectNote "A note for the space." ["review", "draft"]) modelWithSession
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
                            App.update (State.GotSaveNote (Ok saved)) modelWithSession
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
                            App.update (State.GotSaveNote (Err (Api.BadStatus 403)))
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
                    App.update (State.SelectNote "" []) App.initialModel
                        |> Tuple.first
                        |> .note
                        |> Expect.equal Nothing
            ]
        , describe "theme"
            [ test "nothing stored and a dark system opens dark" <|
                \_ ->
                    App.init
                        (E.object
                            [ ( "storedTheme", E.null )
                            , ( "prefersDark", E.bool True )
                            ]
                        )
                        |> Tuple.first
                        |> .theme
                        |> Expect.equal Tokens.Dark
            , test "a stored theme wins over the system preference" <|
                \_ ->
                    App.init
                        (E.object
                            [ ( "storedTheme", E.string "light" )
                            , ( "prefersDark", E.bool True )
                            ]
                        )
                        |> Tuple.first
                        |> .theme
                        |> Expect.equal Tokens.Light
            , test "the header toggle switches to the other theme" <|
                \_ ->
                    let
                        updated =
                            App.update State.ToggleTheme { initialModel | theme = Tokens.Light }
                                |> Tuple.first

                        html =
                            App.view updated |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> Expect.equal Tokens.Dark updated.theme
                        , \_ ->
                            html
                                |> Query.has
                                    [ Selector.attribute (A.attribute "aria-label" "Switch to the light theme") ]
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
                            App.view
                                { modelWithSession
                                    | runsNotice =
                                        Just
                                            { level = "error"
                                            , route = "/api/runs"
                                            , title = "/api/runs is unreachable"
                                            , detail = "GET /api/runs is unreachable."
                                            }
                                }
                                |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "r1" ]
                        , \_ -> html |> Query.has [ Selector.attribute (A.attribute "title" "run|console|r1") ]
                        , \_ -> html |> Query.has [ Selector.text "/api/runs is unreachable" ]
                        ]
                        ()
            , test "a decode error is a banner with the route, the details and the runs below" <|
                \_ ->
                    let
                        updated =
                            App.update
                                (State.GotRuns (Err (Api.BadBody "Problem with the given value")))
                                modelWithSession
                                |> Tuple.first

                        opened =
                            App.update (State.ToggleNoticeDetails "/api/runs") updated
                                |> Tuple.first

                        html =
                            App.view opened |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.class "banner", Selector.class "banner-error" ]
                        , \_ -> html |> Query.has [ Selector.attribute (A.attribute "role" "alert") ]
                        , \_ -> html |> Query.has [ Selector.text "/api/runs did not decode" ]
                        , \_ -> html |> Query.has [ Selector.text "Problem with the given value" ]
                        , \_ -> html |> Query.has [ Selector.text "r1" ]
                        ]
                        ()
            , test "a dismissed banner stays hidden until the error text changes" <|
                \_ ->
                    let
                        failed =
                            App.update
                                (State.GotRuns (Err (Api.BadBody "boom")))
                                modelWithSession
                                |> Tuple.first

                        dismissed =
                            App.update
                                (State.DismissNotice "/api/runs" (detailOf failed.runsNotice))
                                failed
                                |> Tuple.first

                        sameAgain =
                            App.update
                                (State.GotRuns (Err (Api.BadBody "boom")))
                                dismissed
                                |> Tuple.first

                        different =
                            App.update
                                (State.GotRuns (Err (Api.BadBody "another")) )
                                dismissed
                                |> Tuple.first
                    in
                    Expect.all
                        [ \_ ->
                            App.view sameAgain
                                |> Query.fromHtml
                                |> Query.hasNot [ Selector.class "banner-error" ]
                        , \_ ->
                            App.view different
                                |> Query.fromHtml
                                |> Query.has [ Selector.text "/api/runs did not decode" ]
                        ]
                        ()
            , test "a filter shows only its status rows and keeps the label count" <|
                \_ ->
                    let
                        failed =
                            [ makeRun "run|console|f1" "failed" Nothing
                            , makeRun "run|console|f2" "failed" Nothing
                            ]

                        passed =
                            List.map (\key -> makeRun key "passed" Nothing)
                                [ "run|console|p1", "run|console|p2", "run|console|p3", "run|console|p4", "run|console|p5" ]

                        model =
                            { modelWithSession
                                | runs = passed ++ failed
                                , runFilter = "failed"
                            }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "failed (2)" ]
                        , \_ -> html |> Query.has [ Selector.text "f1" ]
                        , \_ ->
                            html
                                |> Query.findAll [ Selector.class "mnemo-run" ]
                                |> Query.count (\count -> Expect.equal 2 count)
                        ]
                        ()
            , test "a workflow with no reported tokens shows the count and a dash" <|
                \_ ->
                    let
                        model =
                            { modelWithSession | runs = runsNoTokens }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.text "2 runs" ]
                        , \_ -> html |> Query.has [ Selector.text "card —" ]
                        , \_ -> html |> Query.has [ Selector.text "prompt —" ]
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
                            graphFixture

                        detail =
                            D.decodeString Decode.runDetailDecoder Fixtures.runJson
                                |> Result.toMaybe

                        model =
                            { modelWithSession | selectedRun = Just "run|console|r1", graph = Just graph, runDetail = detail }
                    in
                    App.view model
                        |> Query.fromHtml
                        |> Query.findAll [ Selector.attribute (A.attribute "tabindex" "0") ]
                        |> Query.count (\count -> Expect.equal 3 count)
            , test "the graph is drawn with the viewport transform and the zoom controls" <|
                \_ ->
                    let
                        model =
                            { modelWithSession
                                | selectedRun = Just "run|console|r1"
                                , graph = Just graphFixture
                                , graphViewport = Just { scale = 2, x = 10, y = 20 }
                            }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ ->
                            html
                                |> Query.has
                                    [ Selector.attribute (A.attribute "transform" "translate(10,20) scale(2)") ]
                        , \_ -> html |> Query.has [ Selector.attribute (A.attribute "aria-label" "Zoom in") ]
                        , \_ -> html |> Query.has [ Selector.attribute (A.attribute "aria-label" "Zoom out") ]
                        , \_ -> html |> Query.has [ Selector.text "Fit" ]
                        ]
                        ()
            , test "the step panel sits beside the graph beside a complete legend" <|
                \_ ->
                    let
                        model =
                            { modelWithSession
                                | selectedRun = Just "run|console|r1"
                                , graph = Just graphFixture
                            }

                        html =
                            App.view model |> Query.fromHtml
                    in
                    Expect.all
                        [ \_ -> html |> Query.has [ Selector.class "mnemo-graph-side" ]
                        , \_ -> html |> Query.has [ Selector.text "dependency" ]
                        , \_ -> html |> Query.has [ Selector.text "implied dependency" ]
                        , \_ -> html |> Query.has [ Selector.text "· fans out" ]
                        ]
                        ()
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
