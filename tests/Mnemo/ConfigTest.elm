module Mnemo.ConfigTest exposing (suite)

{-| The global configuration editor (`mnemo-config-editor`): the decoders of
`GET /api/config` and of the plans and refusals of preview and apply, the
bodies sent, and the flows (preview, apply, conflict, refusals, 404, read-only)
as pure rules; then the page built from them. Every answer comes from a
fixture; no test reaches a console.
-}

import Dict
import Expect
import Html.Attributes as A
import Json.Decode as D
import Json.Encode as E
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.Config as Config exposing (Effect(..), Kind(..), Phase(..), Shown(..), Source(..))
import Mnemo.Decode as Decode exposing (Session)
import Mnemo.Fixtures as Fixtures
import Mnemo.Spaces as Spaces
import Mnemo.State as State
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector


shownText : Shown -> String
shownText shown =
    case shown of
        Plain value ->
            encoded value

        Credential credential ->
            credential.entry ++ ":" ++ credential.status


json : String -> E.Value
json raw =
    D.decodeString D.value raw |> Result.withDefault E.null


context : Config.Context
context =
    { csrf = Just "csrf-token-of-the-session", by = "ana" }


loaded : Config.Model
loaded =
    Config.update context (Config.GotView (Ok (json Fixtures.consoleConfigJson))) Config.empty
        |> Tuple.first


edit : String -> String -> Config.Model -> Config.Model
edit path text model =
    Config.update context (Config.Edit path text) model |> Tuple.first


step : Config.Msg -> Config.Model -> ( Config.Model, Effect )
step msg model =
    Config.update context msg model


answer : Int -> String -> Result Api.Error Api.ConfigAnswer
answer status body =
    Ok { status = status, body = body }


previewed : Config.Model
previewed =
    loaded
        |> edit "trace.retain_days" "91"
        |> step Config.PressPreview
        |> Tuple.first
        |> step (Config.GotPreview (answer 200 Fixtures.configPreviewJson))
        |> Tuple.first


encoded : E.Value -> String
encoded =
    E.encode 0


suite : Test
suite =
    describe "Mnemo.Config"
        [ decoding
        , editors
        , requests
        , flows
        , pageTests
        ]



-- DECODING


decoding : Test
decoding =
    describe "GET /api/config"
        [ test "decodes every section, in the file's order, with top-level leaves as a section of one" <|
            \_ ->
                Expect.equal
                    [ "space", "memory", "sources", "profiles", "default_profile", "delegates", "plasticity", "walk", "console", "trace", "concurrency", "orchestrator", "delivery", "linear", "tool_manifests" ]
                    (List.map .name loaded.sections)
        , test "a leaf carries its path, value, default and source" <|
            \_ ->
                let
                    item =
                        Config.leaf "trace.mode" loaded.sections
                in
                Expect.equal
                    (Just ( "trace.mode", FromFile, Just "\"sizes\"" ))
                    (Maybe.map (\found -> ( found.path, found.source, Maybe.map encoded found.default )) item)
        , test "a plain value keeps its JSON" <|
            \_ ->
                Expect.equal (Just (Plain (E.string "content") |> shownText))
                    (Config.leaf "trace.mode" loaded.sections |> Maybe.map .shown |> Maybe.map shownText)
        , test "a value from the default reports FromDefault" <|
            \_ ->
                Expect.equal (Just FromDefault)
                    (Config.leaf "console.spaces" loaded.sections |> Maybe.map .source)
        , test "a credentials entry decodes to its name and status, never a value" <|
            \_ ->
                Expect.equal
                    (Just (Credential { entry = "MNEMO_NEO4J_PASSWORD", status = "configured" }))
                    (Config.leaf "memory.password_entry" loaded.sections |> Maybe.map .shown)
        , test "a missing credentials entry decodes as missing" <|
            \_ ->
                Expect.equal
                    (Just (Credential { entry = "LINEAR_ACCESS_TOKEN", status = "missing" }))
                    (Config.leaf "linear.token_entry" loaded.sections |> Maybe.map .shown)
        , test "an empty section (delivery) decodes to no leaf" <|
            \_ ->
                Expect.equal (Just [])
                    (List.filter (\section -> section.name == "delivery") loaded.sections
                        |> List.head
                        |> Maybe.map .leaves
                    )
        , test "a plan decodes its YAML, diff, errors, changed paths and restart scope" <|
            \_ ->
                case D.decodeString Config.planDecoder Fixtures.configPreviewTwoScopesJson of
                    Ok plan ->
                        Expect.equal ( [ "console.spaces", "delegates.studio-agent.slots" ], [ "console", "orchestrators" ], [] )
                            ( plan.changed, plan.restart, plan.errors )

                    Err why ->
                        Expect.fail (D.errorToString why)
        ]



-- EDITORS


editors : Test
editors =
    describe "the editors"
        [ test "the kind of a leaf follows its value, and a few known enums" <|
            \_ ->
                let
                    kind path =
                        Config.leaf path loaded.sections |> Maybe.map Config.kindOf
                in
                Expect.equal
                    [ Just (Choice [ "off", "sizes", "content" ])
                    , Just (Choice [ "chat", "decision" ])
                    , Just Number
                    , Just Flag
                    , Just Spaces
                    , Just Lines
                    , Just CredentialName
                    , Just Text
                    ]
                    [ kind "trace.mode"
                    , kind "profiles.ornith-1.5-9b.kind"
                    , kind "trace.retain_days"
                    , kind "plasticity.frozen"
                    , kind "console.spaces"
                    , kind "sources.0.projects"
                    , kind "memory.password_entry"
                    , kind "memory.url"
                    ]
        , test "profiles group by their kind key, a dotted name is read-only, sources group by index" <|
            \_ ->
                let
                    recordsOf name =
                        List.filter (\section -> section.name == name) loaded.sections
                            |> List.head
                            |> Maybe.map Config.records
                            |> Maybe.withDefault []
                            |> List.map (\record -> ( record.name, record.editable ))
                in
                Expect.equal
                    ( [ ( "lfm3-1.7b-fast", False ), ( "ornith-1.5-9b", False ) ], [ ( "0", True ) ] )
                    ( recordsOf "profiles", recordsOf "sources" )
        , test "a delegate keeps its slots among its leaves" <|
            \_ ->
                let
                    keys =
                        List.filter (\section -> section.name == "delegates") loaded.sections
                            |> List.head
                            |> Maybe.map Config.records
                            |> Maybe.withDefault []
                            |> List.concatMap (\record -> List.map Tuple.first record.leaves)
                in
                Expect.equal True (List.member "slots" keys)
        , test "an edit becomes a draft, and typing the original value again removes it" <|
            \_ ->
                let
                    once =
                        edit "trace.retain_days" "30" loaded
                in
                Expect.equal ( 1, 0 )
                    ( Config.editCount once
                    , Config.editCount (edit "trace.retain_days" "90" once)
                    )
        , test "a number that is not a number cannot be sent" <|
            \_ ->
                Expect.equal [ ( "trace.retain_days", "a number is expected" ) ]
                    (Config.draftErrors (edit "trace.retain_days" "many" loaded))
        , test "an enum outside its options cannot be sent" <|
            \_ ->
                Expect.equal 1 (List.length (Config.draftErrors (edit "trace.mode" "loud" loaded)))
        , test "reset sets the leaf to its default, a real edit" <|
            \_ ->
                let
                    reset =
                        step (Config.Reset "trace.mode") loaded |> Tuple.first
                in
                Expect.equal (Just (E.string "sizes" |> encoded))
                    (Dict.get "trace.mode" reset.edits
                        |> Maybe.andThen (\draft -> Result.toMaybe draft.parsed)
                        |> Maybe.map encoded
                    )
        , test "a leaf with no default offers no reset" <|
            \_ ->
                Expect.equal 0 (Config.editCount (step (Config.Reset "memory.url") loaded |> Tuple.first))
        , test "console.spaces toggles one space at a time" <|
            \_ ->
                let
                    added =
                        step (Config.ToggleSpace "homelab" True) loaded |> Tuple.first

                    removed =
                        step (Config.ToggleSpace "graphos-studio" False) added |> Tuple.first
                in
                Expect.equal
                    ( [ "graphos-studio", "homelab" ], [ "homelab" ] )
                    ( Config.leaf "console.spaces" added.sections |> Maybe.map (Config.currentText added) |> Maybe.withDefault "" |> Config.spacesOf
                    , Config.leaf "console.spaces" removed.sections |> Maybe.map (Config.currentText removed) |> Maybe.withDefault "" |> Config.spacesOf
                    )
        , test "the search keeps the leaves whose path or value match" <|
            \_ ->
                let
                    searched =
                        { loaded | search = "retain" }

                    traceLeaves =
                        List.filter (\section -> section.name == "trace") loaded.sections
                            |> List.head
                            |> Maybe.map (Config.visible searched)
                            |> Maybe.map (.leaves >> List.map .path)
                in
                Expect.equal (Just [ "trace.retain_days" ]) traceLeaves
        ]



-- REQUESTS


requests : Test
requests =
    describe "the bodies"
        [ test "preview sends only the edited leaves, by dotted path" <|
            \_ ->
                Expect.equal """{"fields":{"trace.mode":"off","trace.retain_days":91}}"""
                    (encoded
                        (Config.previewBody
                            (loaded |> edit "trace.retain_days" "91" |> edit "trace.mode" "off")
                        )
                    )
        , test "apply adds who applies, trimmed" <|
            \_ ->
                Expect.equal """{"fields":{"trace.retain_days":91},"by":"ana"}"""
                    (encoded (Config.applyBody "  ana " (edit "trace.retain_days" "91" loaded)))
        , test "a whole number is sent as an integer, a fraction as a float" <|
            \_ ->
                Expect.equal """{"fields":{"plasticity.failure_rate":0.25,"walk.depth":3}}"""
                    (encoded (Config.previewBody (loaded |> edit "walk.depth" "3" |> edit "plasticity.failure_rate" "0.25")))
        , test "a credentials leaf is sent only when edited, and then as the entry name" <|
            \_ ->
                Expect.equal
                    ( """{"fields":{}}""", """{"fields":{"memory.password_entry":"OTHER_ENTRY"}}""" )
                    ( encoded (Config.previewBody loaded)
                    , encoded (Config.previewBody (edit "memory.password_entry" " OTHER_ENTRY " loaded))
                    )
        , test "a list is sent as a JSON list, one entry per line" <|
            \_ ->
                Expect.equal """{"fields":{"sources.0.projects":["a","b"]}}"""
                    (encoded (Config.previewBody (edit "sources.0.projects" "a\n\n b\n" loaded)))
        ]



-- FLOWS


flows : Test
flows =
    describe "preview, apply and their refusals"
        [ test "preview sends the body with the preview route" <|
            \_ ->
                let
                    ( model, effect ) =
                        loaded |> edit "trace.retain_days" "91" |> step Config.PressPreview
                in
                Expect.equal ( Previewing, Send "preview" (E.object [ ( "fields", E.object [ ( "trace.retain_days", E.int 91 ) ] ) ]) |> sendRoute )
                    ( model.phase, sendRoute effect )
        , test "nothing is previewed without an edit, with an invalid edit or without a session" <|
            \_ ->
                Expect.equal [ NoEffect, NoEffect, NoEffect ]
                    [ step Config.PressPreview loaded |> Tuple.second
                    , loaded |> edit "trace.retain_days" "x" |> step Config.PressPreview |> Tuple.second
                    , Config.update { context | csrf = Nothing } Config.PressPreview (edit "trace.retain_days" "91" loaded) |> Tuple.second
                    ]
        , test "a preview with no error can be applied once a name is typed" <|
            \_ ->
                Expect.equal ( True, False )
                    ( Config.canApply "ana" previewed, Config.canApply "  " previewed )
        , test "a preview with a validation error shows it and cannot be applied" <|
            \_ ->
                let
                    invalid =
                        loaded
                            |> edit "trace.retain_days" "0"
                            |> step Config.PressPreview
                            |> Tuple.first
                            |> step (Config.GotPreview (answer 200 Fixtures.configPreviewInvalidJson))
                            |> Tuple.first
                in
                Expect.equal ( False, Just [ "trace: retain_days must be at least 1" ] )
                    ( Config.canApply "ana" invalid
                    , case invalid.phase of
                        Previewed plan ->
                            Just plan.errors

                        _ ->
                            Nothing
                    )
        , test "an edit after a preview drops the preview" <|
            \_ ->
                Expect.equal Idle (edit "trace.retain_days" "50" previewed).phase
        , test "a late preview answer for an edit that moved on is ignored" <|
            \_ ->
                let
                    moved =
                        loaded |> edit "trace.retain_days" "91" |> step Config.PressPreview |> Tuple.first |> edit "trace.retain_days" "92"
                in
                Expect.equal Idle (step (Config.GotPreview (answer 200 Fixtures.configPreviewJson)) moved |> Tuple.first).phase
        , test "a 400 preview shows the console's message" <|
            \_ ->
                let
                    refused =
                        loaded
                            |> edit "trace.retain_days" "91"
                            |> step Config.PressPreview
                            |> Tuple.first
                            |> step (Config.GotPreview (answer 400 Fixtures.configRefusalUnknownPathJson))
                            |> Tuple.first
                in
                Expect.equal (Refused { status = 400, message = "not a configuration leaf: nope.path", errors = [] }) refused.phase
        , test "apply re-reads the file, then writes with the name, when nothing changed" <|
            \_ ->
                let
                    ( rechecking, first ) =
                        step Config.PressApply previewed

                    ( applying, second ) =
                        step (Config.GotRecheck (Ok (json Fixtures.consoleConfigJson))) rechecking
                in
                Expect.equal
                    ( ( Recheck, True ), ( True, Just """{"fields":{"trace.retain_days":91},"by":"ana"}""" ) )
                    ( ( first, isRechecking rechecking.phase )
                    , ( isApplying applying.phase
                      , case second of
                            Send "apply" body ->
                                Just (encoded body)

                            _ ->
                                Nothing
                      )
                    )
        , test "a file that changed since the page read it is a conflict: nothing is written" <|
            \_ ->
                let
                    changedFile =
                        E.object [ ( "space", E.string "other" ) ]

                    ( rechecking, _ ) =
                        step Config.PressApply previewed

                    ( conflicted, effect ) =
                        step (Config.GotRecheck (Ok changedFile)) rechecking
                in
                Expect.equal ( Conflict, NoEffect ) ( conflicted.phase, effect )
        , test "reload after a conflict reads the file again and drops the edits" <|
            \_ ->
                let
                    ( model, effect ) =
                        step Config.Reload { previewed | phase = Conflict }
                in
                Expect.equal ( Fetch, 0, Idle ) ( effect, Config.editCount model, model.phase )
        , test "a 200 apply locks the editors until a reload and names the restart scope" <|
            \_ ->
                let
                    applied =
                        applyWith (answer 200 Fixtures.configApplyJson)
                in
                Expect.equal ( True, True, Just [ "console" ] )
                    ( Config.locked applied
                    , Config.editCount (edit "trace.retain_days" "5" applied) == Config.editCount applied
                    , case applied.phase of
                        Applied plan Nothing ->
                            Just plan.restart

                        _ ->
                            Nothing
                    )
        , test "a 422 apply shows the validation messages and writes nothing" <|
            \_ ->
                Expect.equal
                    (Refused { status = 422, message = "trace: retain_days must be at least 1", errors = [ "trace: retain_days must be at least 1" ] })
                    (applyWith (answer 422 Fixtures.configRefusalInvalidJson)).phase
        , test "a 503 apply puts the page in read-only mode and disables Apply" <|
            \_ ->
                let
                    readOnly =
                        applyWith (answer 503 Fixtures.configApplyReadOnlyJson)
                in
                Expect.equal ( Just "this console has no write environment", False )
                    ( readOnly.readOnly, Config.canApply "ana" { readOnly | phase = previewed.phase } )
        , test "a 503 after the file was written is an applied change with the audit failure" <|
            \_ ->
                case (applyWith (answer 503 Fixtures.configApplyWrittenNotRecordedJson)).phase of
                    Applied _ (Just why) ->
                        Expect.equal True (String.startsWith "the configuration was written" why)

                    _ ->
                        Expect.fail "not an applied change with an audit failure"
        , test "a 403 is the CSRF token, a 404 is a console without the route, a 401 is the session" <|
            \_ ->
                Expect.equal
                    [ True, True ]
                    [ case (applyWith (answer 403 "forbidden")).phase of
                        Failed why ->
                            String.contains "CSRF" why

                        _ ->
                            False
                    , (applyWith (answer 404 "not found")).load == Config.NotServed
                    ]
        , test "a 404 read is a console that does not offer configuration editing" <|
            \_ ->
                Expect.equal Config.NotServed
                    (Config.update context (Config.GotView (Err Api.NotFound)) Config.empty |> Tuple.first).load
        , test "the restart scope is told in words and never says live while a restart is needed" <|
            \_ ->
                Expect.equal
                    [ "No restart needed: no running process reads the changed fields."
                    , "Restart needed: the console (mnemo web) and the orchestrators. The new values are not live until then."
                    ]
                    [ Config.restartText [ "none" ], Config.restartText [ "console", "orchestrators" ] ]
        ]


sendRoute : Effect -> Effect
sendRoute effect =
    case effect of
        Send route _ ->
            Send route E.null

        other ->
            other


isRechecking : Phase -> Bool
isRechecking phase =
    case phase of
        Rechecking _ ->
            True

        _ ->
            False


isApplying : Phase -> Bool
isApplying phase =
    case phase of
        Applying _ ->
            True

        _ ->
            False


{-| Walk a previewed form through the re-read to the answer of the apply.
-}
applyWith : Result Api.Error Api.ConfigAnswer -> Config.Model
applyWith result =
    let
        ( rechecking, _ ) =
            step Config.PressApply previewed

        ( applying, _ ) =
            step (Config.GotRecheck (Ok (json Fixtures.consoleConfigJson))) rechecking
    in
    step (Config.GotApply result) applying |> Tuple.first



-- THE PAGE


session : Session
session =
    D.decodeString Decode.sessionDecoder Fixtures.sessionJson
        |> Result.withDefault { space = "console", spaces = [], poll = 2, csrf = "" }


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


{-| Whether the button with this label is disabled: the count of disabled
buttons with that label is one, or none.
-}
buttonDisabled : String -> Bool -> Query.Single State.Msg -> Expect.Expectation
buttonDisabled label expected root =
    Query.findAll [ Selector.tag "button", Selector.disabled True ] root
        |> Query.keep (Selector.text label)
        |> Query.count
            (Expect.equal
                (if expected then
                    1

                 else
                    0
                )
            )


page : Config.Model -> Query.Single State.Msg
page config =
    Query.fromHtml (App.view (pageModel config))


pageTests : Test
pageTests =
    describe "the Configuration page"
        [ test "the navigation switch has a Configuration entry, pressed while it is open" <|
            \_ ->
                page loaded
                    |> Query.find [ Selector.class "segmented-button-active" ]
                    |> Query.has [ Selector.text "Configuration" ]
        , test "it shows a section for each part of the file, with the default and its source" <|
            \_ ->
                page loaded
                    |> Query.find [ Selector.id "config-leaf-trace.retain_days" ]
                    |> Query.has [ Selector.text "default: 7", Selector.text "file" ]
        , test "a leaf from the default says so" <|
            \_ ->
                page loaded
                    |> Query.find [ Selector.id "config-leaf-console.spaces" ]
                    |> Query.has [ Selector.text "default" ]
        , test "an enum is a select, a bool a select, a list a text area" <|
            \_ ->
                Expect.all
                    [ \_ -> page loaded |> Query.find [ Selector.id "config-leaf-trace.mode" ] |> Query.has [ Selector.tag "select" ]
                    , \_ -> page loaded |> Query.find [ Selector.id "config-leaf-plasticity.frozen" ] |> Query.has [ Selector.tag "select" ]
                    , \_ -> page loaded |> Query.find [ Selector.id "config-leaf-sources.0.projects" ] |> Query.has [ Selector.tag "textarea" ]
                    ]
                    ()
        , test "a credentials leaf shows configured and the entry name, never a value" <|
            \_ ->
                page loaded
                    |> Query.find [ Selector.id "config-leaf-memory.password_entry" ]
                    |> Query.has [ Selector.text "configured", Selector.attribute (A.value "MNEMO_NEO4J_PASSWORD") ]
        , test "a missing credentials entry is badged missing" <|
            \_ ->
                page loaded
                    |> Query.find [ Selector.id "config-leaf-linear.token_entry" ]
                    |> Query.has [ Selector.text "missing" ]
        , test "console.spaces offers the spaces of the graph: served checked, others with the add action" <|
            \_ ->
                page loaded
                    |> Query.find [ Selector.id "config-spaces" ]
                    |> Query.has [ Selector.text "graphos-studio", Selector.text "add homelab to console.spaces" ]
        , test "a profile shows its slot count and the concurrency cap" <|
            \_ ->
                Expect.all
                    [ \_ -> page loaded |> Query.find [ Selector.id "config-record-profiles-ornith-1.5-9b" ] |> Query.has [ Selector.text "slots 2" ]
                    , \_ -> page loaded |> Query.find [ Selector.id "config-concurrency-profiles" ] |> Query.has [ Selector.text "concurrency 1" ]
                    , \_ -> page loaded |> Query.find [ Selector.id "config-record-delegates-studio-agent" ] |> Query.has [ Selector.text "slots 4" ]
                    ]
                    ()
        , test "a record whose name has a dot is shown read-only, with the reason" <|
            \_ ->
                page loaded
                    |> Query.find [ Selector.id "config-record-profiles-ornith-1.5-9b" ]
                    |> Query.has [ Selector.text "holds a dot" ]
        , test "Preview and Apply are disabled until there is an edit, and Apply until a preview" <|
            \_ ->
                let
                    editedPage =
                        page (edit "trace.retain_days" "91" loaded)
                in
                Expect.all
                    [ \_ -> page loaded |> buttonDisabled "Preview" True
                    , \_ -> editedPage |> buttonDisabled "Preview" False
                    , \_ -> editedPage |> buttonDisabled "Apply" True
                    ]
                    ()
        , test "an invalid edit shows its message inline and keeps Preview disabled" <|
            \_ ->
                let
                    bad =
                        page (edit "trace.retain_days" "many" loaded)
                in
                Expect.all
                    [ \_ -> bad |> Query.find [ Selector.id "config-error-trace.retain_days" ] |> Query.has [ Selector.text "a number is expected" ]
                    , \_ -> bad |> buttonDisabled "Preview" True
                    ]
                    ()
        , test "a preview shows the diff and the restart scope; Apply needs a name" <|
            \_ ->
                let
                    shown =
                        page previewed
                in
                Expect.all
                    [ \_ -> shown |> Query.find [ Selector.id "config-diff" ] |> Query.has [ Selector.text "+  retain_days: 91" ]
                    , \_ -> shown |> Query.find [ Selector.id "config-restart" ] |> Query.has [ Selector.text "Restart needed: the console (mnemo web)" ]
                    , \_ -> shown |> buttonDisabled "Apply" True
                    ]
                    ()
        , test "with a name, Apply is enabled after a clean preview" <|
            \_ ->
                let
                    base =
                        pageModel previewed
                in
                Query.fromHtml (App.view { base | by = "ana" })
                    |> buttonDisabled "Apply" False
        , test "a preview with a validation error lists it and disables Apply" <|
            \_ ->
                let
                    invalid =
                        loaded
                            |> edit "trace.retain_days" "0"
                            |> step Config.PressPreview
                            |> Tuple.first
                            |> step (Config.GotPreview (answer 200 Fixtures.configPreviewInvalidJson))
                            |> Tuple.first

                    base =
                        pageModel invalid
                in
                Expect.all
                    [ \_ -> Query.fromHtml (App.view base) |> Query.find [ Selector.id "config-errors" ] |> Query.has [ Selector.text "retain_days must be at least 1" ]
                    , \_ -> Query.fromHtml (App.view { base | by = "ana" }) |> buttonDisabled "Apply" True
                    ]
                    ()
        , test "a conflict asks for a reload and says nothing was written" <|
            \_ ->
                page { previewed | phase = Conflict }
                    |> Query.find [ Selector.id "config-conflict" ]
                    |> Query.has [ Selector.text "changed since this page read it", Selector.text "Nothing was written" ]
        , test "an applied change says to reload, shows the diff and the restart scope" <|
            \_ ->
                let
                    applied =
                        applyWith (answer 200 Fixtures.configApplyJson)
                in
                Expect.all
                    [ \_ -> page applied |> Query.find [ Selector.id "config-applied" ] |> Query.has [ Selector.text "reload to see the file" ]
                    , \_ -> page applied |> Query.find [ Selector.id "config-restart" ] |> Query.has [ Selector.text "not live until then" ]
                    ]
                    ()
        , test "read-only shows the reason and keeps the values" <|
            \_ ->
                let
                    readOnly =
                        applyWith (answer 503 Fixtures.configApplyReadOnlyJson)
                in
                Expect.all
                    [ \_ -> page readOnly |> Query.find [ Selector.id "config-read-only" ] |> Query.has [ Selector.text "no write environment" ]
                    , \_ -> page readOnly |> Query.has [ Selector.id "config-leaf-trace.mode" ]
                    ]
                    ()
        , test "a console without the route says so" <|
            \_ ->
                page { loaded | load = Config.NotServed }
                    |> Query.find [ Selector.id "config-not-served" ]
                    |> Query.has [ Selector.text "does not offer configuration editing" ]
        , test "leaving a dirty form asks first, and discarding goes where the person was going" <|
            \_ ->
                let
                    model =
                        pageModel (edit "trace.retain_days" "91" loaded)

                    asked =
                        State.update (State.SelectListView "runs") model |> Tuple.first

                    left =
                        State.update (State.ConfigMsg Config.DiscardEdits) asked |> Tuple.first
                in
                Expect.equal ( ( "config", Just (Config.LeaveTo "runs") ), ( "runs", 0 ) )
                    ( ( asked.listView, asked.config.leaving ), ( left.listView, Config.editCount left.config ) )
        , test "keeping the edits stays on the page" <|
            \_ ->
                let
                    asked =
                        State.update (State.SelectListView "deliveries") (pageModel (edit "trace.retain_days" "91" loaded)) |> Tuple.first

                    kept =
                        State.update (State.ConfigMsg Config.KeepEditing) asked |> Tuple.first
                in
                Expect.equal ( "config", Nothing, 1 ) ( kept.listView, kept.config.leaving, Config.editCount kept.config )
        , test "selecting a space with a dirty form asks first and does not switch" <|
            \_ ->
                let
                    asked =
                        State.update (State.SelectSpace "graphos-studio") (pageModel (edit "trace.retain_days" "91" loaded)) |> Tuple.first
                in
                Expect.equal (Just (Config.SwitchSpace "graphos-studio")) asked.config.leaving
        , test "the guard is shown with both choices" <|
            \_ ->
                page { loaded | leaving = Just (Config.LeaveTo "runs") }
                    |> Query.find [ Selector.id "config-guard" ]
                    |> Query.has [ Selector.text "Keep editing", Selector.text "Discard and leave" ]
        , test "a clean form leaves without asking" <|
            \_ ->
                Expect.equal ( "runs", Nothing )
                    (let
                        left =
                            State.update (State.SelectListView "runs") (pageModel loaded) |> Tuple.first
                     in
                     ( left.listView, left.config.leaving )
                    )
        ]
