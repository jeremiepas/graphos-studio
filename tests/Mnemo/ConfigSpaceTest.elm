module Mnemo.ConfigSpaceTest exposing (suite)

{-| The configuration of one space (`mnemo-space-config`, graphos-studio #50, on
console API v4): the `config_file` header decoded from the files of poc-graphos
`console-space-config`, the scope the page remembers, the `space` that preview
and apply send, the read-only reasons and the page's scope switch. Every answer
comes from a fixture; no test reaches a console.
-}

import Expect
import Json.Decode as D
import Json.Encode as E
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.Config as Config exposing (Effect(..), Phase(..))
import Mnemo.Decode as Decode exposing (Session)
import Mnemo.Fixtures as Fixtures
import Mnemo.Spaces as Spaces
import Mnemo.State as State
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector


suite : Test
suite =
    describe "Mnemo.Config, per space"
        [ decoding
        , requests
        , page
        ]


context : Config.Context
context =
    { csrf = Just "csrf", by = "ana" }


json : String -> E.Value
json raw =
    D.decodeString D.value raw |> Result.withDefault E.null


step : Config.Msg -> Config.Model -> ( Config.Model, Effect )
step msg model =
    Config.update context msg model


answer : Int -> String -> Result Api.Error Api.ConfigAnswer
answer status body =
    Ok { status = status, body = body }


{-| The page after the person chose `space` and the console answered `raw`.
-}
scoped : String -> String -> Config.Model
scoped space raw =
    step (Config.SelectScope (Just space)) Config.empty
        |> Tuple.first
        |> step (Config.GotView (Ok (json raw)))
        |> Tuple.first


hlibs : Config.Model
hlibs =
    scoped "hlibs" Fixtures.configSpaceJson


homelab : Config.Model
homelab =
    scoped "homelab" Fixtures.configSpaceNoneJson


encoded : E.Value -> String
encoded =
    E.encode 0


decoding : Test
decoding =
    describe "GET /api/config?space=S"
        [ test "a space's file: path, own, modified, no reason, and the sections as the global view" <|
            \_ ->
                Expect.all
                    [ \m -> Expect.equal (Just { space = "hlibs", path = Just "/home/user/projects/hlibs.yaml", own = False, modified = Just "<modified>", reason = Nothing }) m.file
                    , \m -> Expect.equal Config.Loaded m.load
                    , \m -> Expect.equal Nothing m.readOnly
                    , \m -> Expect.equal (Just "bd9a78262e7c978c1c6cef90bc2707db") m.hash
                    , \m -> Expect.equal True (List.any (\section -> section.name == "trace") m.sections)
                    , \m -> Expect.equal False (List.any (\section -> section.name == "config_file") m.sections)
                    ]
                    hlibs
        , test "a space with no file of its own: 200, no leaf, read-only with the console's reason" <|
            \_ ->
                Expect.all
                    [ \m -> Expect.equal [] m.sections
                    , \m -> Expect.equal Nothing (Maybe.andThen .path m.file)
                    , \m -> Expect.equal (Just "this space has no configuration file of its own: add console.config_files.homelab to the configuration") m.readOnly
                    , \m -> Expect.equal Config.Loaded m.load
                    ]
                    homelab
        , test "the global read has no config_file and keeps no scope" <|
            \_ ->
                step (Config.GotView (Ok (json Fixtures.consoleConfigJson))) Config.empty
                    |> Tuple.first
                    |> (\m -> Expect.equal ( Nothing, Nothing, Nothing ) ( m.scope, m.file, m.readOnly ))
        , test "a read of another scope than the one asked for is ignored" <|
            \_ ->
                step (Config.GotView (Ok (json Fixtures.configSpaceJson))) Config.empty
                    |> Tuple.first
                    |> (\m -> Expect.equal ( Config.NotRead, Nothing ) ( m.load, m.file ))
        , test "a space the console does not serve (404) is a failure naming the space, not 'no editing'" <|
            \_ ->
                step (Config.SelectScope (Just "nowhere")) Config.empty
                    |> Tuple.first
                    |> step (Config.GotView (Err Api.NotFound))
                    |> Tuple.first
                    |> (\m ->
                            case m.load of
                                Config.LoadFailed why ->
                                    Expect.equal True (String.contains "nowhere" why)

                                other ->
                                    Expect.fail "expected a load failure"
                       )
        ]


requests : Test
requests =
    describe "the scope and the requests"
        [ test "choosing a space reads that space's file and drops the other view" <|
            \_ ->
                step (Config.SelectScope (Just "hlibs")) Config.empty
                    |> (\( m, effect ) -> Expect.equal ( ( Fetch, Just "hlibs" ), ( Config.Loading, [] ) ) ( ( effect, m.scope ), ( m.load, m.sections ) ))
        , test "choosing the scope already chosen sends nothing" <|
            \_ ->
                step (Config.SelectScope (Just "hlibs")) hlibs
                    |> Tuple.second
                    |> Expect.equal NoEffect
        , test "preview and apply send the space with the edit, and the global ones do not" <|
            \_ ->
                let
                    edited =
                        step (Config.Edit "trace.retain_days" "3") hlibs |> Tuple.first

                    global =
                        step (Config.GotView (Ok (json Fixtures.consoleConfigJson))) Config.empty
                            |> Tuple.first
                            |> step (Config.Edit "trace.retain_days" "91")
                            |> Tuple.first
                in
                Expect.equal
                    ( True, True, False )
                    ( String.contains "\"space\":\"hlibs\"" (encoded (Config.previewBody edited))
                    , String.contains "\"space\":\"hlibs\"" (encoded (Config.applyBody "ana" edited))
                    , String.contains "\"space\"" (encoded (Config.previewBody global))
                    )
        , test "reloading keeps the scope" <|
            \_ ->
                step Config.Reload hlibs
                    |> (\( m, effect ) -> Expect.equal ( Fetch, Just "hlibs" ) ( effect, m.scope ))
        , test "a dirty form asks before the scope changes, and discarding keeps the scope until the switch is confirmed" <|
            \_ ->
                let
                    edited =
                        step (Config.Edit "trace.retain_days" "3") hlibs |> Tuple.first

                    ( asked, effect ) =
                        step (Config.SelectScope Nothing) edited
                in
                Expect.equal ( ( NoEffect, Just (Config.ChangeScope Nothing) ), ( Just "hlibs", 1 ) ) ( ( effect, asked.leaving ), ( asked.scope, Config.editCount asked ) )
        , test "a preview of a space with no file is refused with the console's reason" <|
            \_ ->
                let
                    refused =
                        step Config.PressPreview (step (Config.Edit "trace.retain_days" "3") hlibs |> Tuple.first)
                            |> Tuple.first
                            |> step (Config.GotPreview (answer 422 Fixtures.configSpaceRefusedJson))
                            |> Tuple.first
                in
                case refused.phase of
                    Refused refusal ->
                        Expect.equal ( 422, "this space has no configuration file of its own: add console.config_files.homelab to the configuration" ) ( refusal.status, refusal.message )

                    _ ->
                        Expect.fail "expected a refusal"
        , test "the apply answer of a space decodes with the restart scope without console" <|
            \_ ->
                D.decodeString Config.planDecoder Fixtures.configSpaceApplyJson
                    |> Result.map (\plan -> ( plan.changed, plan.restart ))
                    |> Expect.equal (Ok ( [ "trace.retain_days" ], [ "none" ] ))
        , test "an apply of the space's file is recorded as applied" <|
            \_ ->
                let
                    previewed =
                        step (Config.Edit "trace.retain_days" "3") hlibs
                            |> Tuple.first
                            |> step Config.PressPreview
                            |> Tuple.first
                            |> step (Config.GotPreview (answer 200 Fixtures.configSpaceApplyJson))
                            |> Tuple.first
                in
                step Config.PressApply previewed
                    |> Tuple.first
                    |> step (Config.GotApply (answer 200 Fixtures.configSpaceApplyJson))
                    |> Tuple.first
                    |> (\m -> Expect.equal True (Config.locked m))
        ]


session : Session
session =
    D.decodeString Decode.sessionDecoder Fixtures.sessionJson
        |> Result.withDefault { space = "console", spaces = [], poll = 2, csrf = "", apiVersion = Nothing }


spaceList : Spaces.State
spaceList =
    D.decodeString Decode.spaceListDecoder Fixtures.spacesJson
        |> Result.map (\list -> Spaces.receive list Spaces.initial)
        |> Result.withDefault Spaces.initial


pageModel : Config.Model -> State.Model
pageModel config =
    let
        base =
            App.initialModel
    in
    { base | session = Just session, listView = "config", config = config, spaces = spaceList }


view : Config.Model -> Query.Single State.Msg
view config =
    Query.fromHtml (App.view (pageModel config))


page : Test
page =
    describe "the Configuration page's scope"
        [ test "the switch offers the console and each served space, never a space the console does not serve" <|
            \_ ->
                view hlibs
                    |> Query.find [ Selector.id "config-scope" ]
                    |> Expect.all
                        [ Query.has [ Selector.text "Console (global)", Selector.text "console", Selector.text "graphos-studio" ]
                        , Query.hasNot [ Selector.text "homelab" ]
                        ]
        , test "a space shows its file, path and modified time" <|
            \_ ->
                view hlibs
                    |> Query.find [ Selector.id "config-file" ]
                    |> Query.has [ Selector.text "File of hlibs: /home/user/projects/hlibs.yaml", Selector.text "Last modified <modified>" ]
        , test "a space with no file is read-only with the reason, shows no editor and no Apply" <|
            \_ ->
                let
                    root =
                        view homelab
                in
                Expect.all
                    [ \_ -> Query.has [ Selector.id "config-read-only", Selector.text "this space has no configuration file of its own" ] root
                    , \_ -> Query.has [ Selector.text "File of homelab: none" ] root
                    , \_ -> Query.hasNot [ Selector.id "config-actions" ] root
                    , \_ -> Query.hasNot [ Selector.id "config-leaf-trace.retain_days" ] root
                    ]
                    ()
        , test "the console's own file offers the global view" <|
            \_ ->
                scoped "console" (String.replace "\"own\":false" "\"own\":true" (String.replace "\"space\":\"hlibs\"}" "\"space\":\"console\"}" Fixtures.configSpaceJson))
                    |> view
                    |> Query.find [ Selector.id "config-file-own" ]
                    |> Query.has [ Selector.text "Open the global view" ]
        , test "a broken file is read-only with its reason and keeps the header" <|
            \_ ->
                scoped "hlibs" (String.replace "\"reason\":null" "\"reason\":\"the file's space: is eval, not hlibs\"" Fixtures.configSpaceJson)
                    |> view
                    |> Query.find [ Selector.id "config-read-only" ]
                    |> Query.has [ Selector.text "the file's space: is eval, not hlibs" ]
        , test "the global view has no file header and offers its editor" <|
            \_ ->
                let
                    global =
                        step (Config.GotView (Ok (json Fixtures.consoleConfigJson))) Config.empty |> Tuple.first
                in
                Expect.all
                    [ \_ -> Query.hasNot [ Selector.id "config-file" ] (view global)
                    , \_ -> Query.has [ Selector.id "config-scope" ] (view global)
                    ]
                    ()
        ]
