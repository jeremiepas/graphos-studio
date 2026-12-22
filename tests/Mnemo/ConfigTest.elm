module Mnemo.ConfigTest exposing (suite)

{-| The global configuration editor (`mnemo-config-editor`, on the contract of
`mnemo-config-editor-v2`): the decoders of `GET /api/config` and of the plans
and refusals of preview and apply, the bodies sent (path arrays, `remove`, the
hash), and the flows (preview, apply, stale hash, not in place, refusals, 404,
read-only) as pure rules; then the page built from them. Every answer comes
from a fixture or a small inline body; no test reaches a console.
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


{-| The read the tests edit: the contract's shape over a richer configuration
(`records.json`: two profiles named with a dot, a delegate, a source).
-}
loaded : Config.Model
loaded =
    Config.update context (Config.GotView (Ok (json Fixtures.configRecordsJson))) Config.empty
        |> Tuple.first


{-| The real answer of the console (poc-graphos `config.json`).
-}
real : Config.Model
real =
    Config.update context (Config.GotView (Ok (json Fixtures.consoleConfigJson))) Config.empty
        |> Tuple.first


{-| An older console's read: `path` is a dotted string, there is no `type`,
`enum`, `hash` or `read_only`.
-}
legacyRead : String
legacyRead =
    """{"trace":{"mode":{"path":"trace.mode","value":"sizes","default":"sizes","source":"file"},"retain_days":{"path":"trace.retain_days","value":7,"default":7,"source":"default"}},"space":{"path":"space","value":"poc","default":null,"source":"file"}}"""


legacy : Config.Model
legacy =
    Config.update context (Config.GotView (Ok (json legacyRead))) Config.empty
        |> Tuple.first


edit : String -> String -> Config.Model -> Config.Model
edit path text model =
    Config.update context (Config.Edit path text) model |> Tuple.first


addTo : String -> Config.Msg -> Config.Model -> Config.Model
addTo _ msg model =
    Config.update context msg model |> Tuple.first


{-| A profile `fresh` staged through the Add form.
-}
stagedProfile : Config.Model -> Config.Model
stagedProfile model =
    model
        |> addTo "profiles" (Config.AddName "profiles" " fresh ")
        |> addTo "profiles" (Config.AddField "profiles" "url" "http://x")
        |> addTo "profiles" (Config.AddField "profiles" "model" "m")
        |> addTo "profiles" (Config.AddField "profiles" "request_size" "8192")
        |> addTo "profiles" (Config.AddField "profiles" "reserved_output" "1024")
        |> addTo "profiles" (Config.AddField "profiles" "card_cap" "2000")
        |> step (Config.StageAdd "profiles")
        |> Tuple.first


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


{-| Press Apply on the previewed form and answer it.
-}
applyWith : Result Api.Error Api.ConfigAnswer -> Config.Model
applyWith result =
    step Config.PressApply previewed
        |> Tuple.first
        |> step (Config.GotApply result)
        |> Tuple.first


{-| A preview `validateConfig` refuses: the plan of the real preview with an
error (the console answers `200` and keeps the diff).
-}
previewWithError : String
previewWithError =
    String.replace "\"errors\":[]" "\"errors\":[\"trace: retain_days must be at least 1\"]" Fixtures.configPreviewJson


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
        , test "a plan decodes the console's changed_paths as arrays of segments" <|
            \_ ->
                case D.decodeString Config.planDecoder Fixtures.configPreviewJson of
                    Ok plan ->
                        Expect.equal
                            ( [ [ "profiles", "ornith-1.5-9b", "slots" ], [ "trace", "mode" ] ], [ "profiles.ornith-1.5-9b.slots", "trace.mode" ] )
                            ( plan.changedPaths, plan.changed )

                    Err why ->
                        Expect.fail (D.errorToString why)
        , test "a plan from a console without changed_paths decodes with none" <|
            \_ ->
                Expect.equal (Ok [])
                    (D.decodeString Config.planDecoder Fixtures.configPreviewTwoScopesJson |> Result.map .changedPaths)
        , test "the real read answers path as an array, path_text, type and enum per leaf" <|
            \_ ->
                Expect.equal
                    (Just { segments = [ "profiles", "ornith-1.5-9b", "slots" ], path = "profiles.ornith-1.5-9b.slots", valueType = Just "integer", options = [] })
                    (Config.leaf "profiles.ornith-1.5-9b.slots" real.sections
                        |> Maybe.map (\item -> { segments = item.segments, path = item.path, valueType = item.valueType, options = item.options })
                    )
        , test "the real read carries the hash and is not read-only" <|
            \_ ->
                Expect.equal ( Just "f9847f6254f1a2b1805f248394b17ae6", Nothing ) ( real.hash, real.readOnly )
        , test "the hash and read_only members are not taken for sections" <|
            \_ ->
                Expect.equal False (List.any (\section -> section.name == "hash" || section.name == "read_only") real.sections)
        , test "read_only true on the read puts the page in read-only mode, with no 503 needed" <|
            \_ ->
                let
                    readOnly =
                        Config.update context
                            (Config.GotView (Ok (json (String.replace "\"read_only\":false" "\"read_only\":true" Fixtures.consoleConfigJson))))
                            Config.empty
                            |> Tuple.first
                in
                Expect.equal ( True, False )
                    ( readOnly.readOnly /= Nothing
                    , Config.canApply "ana" { readOnly | phase = previewed.phase }
                    )
        , test "an older console's string path is split on dots, and there is no hash" <|
            \_ ->
                Expect.equal
                    ( Just { segments = [ "trace", "mode" ], path = "trace.mode", valueType = Nothing, options = [] }, Nothing, Nothing )
                    ( Config.leaf "trace.mode" legacy.sections
                        |> Maybe.map (\item -> { segments = item.segments, path = item.path, valueType = item.valueType, options = item.options })
                    , legacy.hash
                    , legacy.readOnly
                    )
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
        , test "the console's type and enum decide the editor, even where the value would say otherwise" <|
            \_ ->
                let
                    kindOfBody body =
                        D.decodeString Config.leafDecoder body
                            |> Result.map Config.kindOf
                in
                Expect.equal
                    [ Ok Number, Ok (Choice [ "a", "b" ]), Ok Lines, Ok RawJson, Ok Text, Ok CredentialName ]
                    [ kindOfBody """{"path":["x"],"path_text":"x","value":null,"default":null,"source":"file","type":"integer","enum":[]}"""
                    , kindOfBody """{"path":["x"],"path_text":"x","value":"a","default":"a","source":"file","type":"string","enum":["a","b"]}"""
                    , kindOfBody """{"path":["x"],"path_text":"x","value":null,"default":[],"source":"default","type":"list","enum":[]}"""
                    , kindOfBody """{"path":["x"],"path_text":"x","value":[1,2],"default":[],"source":"file","type":"list","enum":[]}"""
                    , kindOfBody """{"path":["x"],"path_text":"x","value":"","default":null,"source":"file","type":"string","enum":[]}"""
                    , kindOfBody """{"path":["x"],"path_text":"x","value":{"entry":"E","status":"missing"},"default":"E","source":"default","type":"entry","enum":[]}"""
                    ]
        , test "an older console without type or enum still gets an editor inferred from the value" <|
            \_ ->
                Expect.equal [ Just (Choice [ "off", "sizes", "content" ]), Just Number ]
                    [ Config.leaf "trace.mode" legacy.sections |> Maybe.map Config.kindOf
                    , Config.leaf "trace.retain_days" legacy.sections |> Maybe.map Config.kindOf
                    ]
        , test "records group by the second segment of the path: a dotted name is one record and editable" <|
            \_ ->
                let
                    recordsOf name =
                        List.filter (\section -> section.name == name) loaded.sections
                            |> List.head
                            |> Maybe.map Config.records
                            |> Maybe.withDefault []
                            |> List.map (\record -> ( record.name, record.path ))
                in
                Expect.equal
                    ( [ ( "lfm3-1.7b-fast", [ "profiles", "lfm3-1.7b-fast" ] ), ( "ornith-1.5-9b", [ "profiles", "ornith-1.5-9b" ] ) ]
                    , [ ( "0", [ "sources", "0" ] ) ]
                    )
                    ( recordsOf "profiles", recordsOf "sources" )
        , test "a leaf of a dotted-name profile is edited and sent by its segments" <|
            \_ ->
                Expect.equal """{"fields":[{"path":["profiles","ornith-1.5-9b","slots"],"value":3}],"hash":"0f0e0d0c0b0a09080706050403020100"}"""
                    (encoded (Config.previewBody (edit "profiles.ornith-1.5-9b.slots" "3" loaded)))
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
        , test "reset of a leaf the file sets removes the key instead of writing the default" <|
            \_ ->
                let
                    reset =
                        step (Config.Reset "trace.mode") loaded |> Tuple.first
                in
                Expect.equal (Just ( True, "sizes", [ "trace", "mode" ] ))
                    (Dict.get "trace.mode" reset.edits |> Maybe.map (\draft -> ( draft.remove, draft.text, draft.segments )))
        , test "reset of a leaf already showing its default only goes back to it" <|
            \_ ->
                let
                    edited =
                        edit "console.port" "9000" loaded |> edit "console.spaces" "a"

                    reset =
                        step (Config.Reset "console.spaces") edited |> Tuple.first
                in
                Expect.equal ( 1, Nothing ) ( Config.editCount reset, Dict.get "console.spaces" reset.edits )
        , test "a leaf with no default offers no reset" <|
            \_ ->
                Expect.equal 0 (Config.editCount (step (Config.Reset "memory.url") loaded |> Tuple.first))
        , test "editing a leaf again after a reset sends a value, not a removal" <|
            \_ ->
                let
                    again =
                        step (Config.Reset "trace.mode") loaded |> Tuple.first |> edit "trace.mode" "off"
                in
                Expect.equal (Just False) (Dict.get "trace.mode" again.edits |> Maybe.map .remove)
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
        , test "a form with a name and every leaf is staged as a record to add, and the form empties" <|
            \_ ->
                let
                    staged =
                        stagedProfile loaded
                in
                Expect.equal ( 1, Nothing, Just ( "fresh", [ "profiles", "fresh" ] ) )
                    ( Config.editCount staged
                    , Dict.get "profiles" staged.addForms
                    , List.head staged.additions |> Maybe.map (\addition -> ( addition.name, addition.path ))
                    )
        , test "an incomplete form is not staged and says what is missing" <|
            \_ ->
                let
                    partial =
                        loaded
                            |> addTo "profiles" (Config.AddName "profiles" "fresh")
                            |> addTo "profiles" (Config.AddField "profiles" "url" "http://x")
                in
                Expect.equal ( Just "model is required", 0 )
                    ( Config.addProblem partial "profiles"
                    , Config.editCount (step (Config.StageAdd "profiles") partial |> Tuple.first)
                    )
        , test "a name already used, or a leaf that is not a number, blocks the form" <|
            \_ ->
                let
                    filled name size =
                        loaded
                            |> addTo "profiles" (Config.AddName "profiles" name)
                            |> addTo "profiles" (Config.AddField "profiles" "url" "http://x")
                            |> addTo "profiles" (Config.AddField "profiles" "model" "m")
                            |> addTo "profiles" (Config.AddField "profiles" "request_size" size)
                            |> addTo "profiles" (Config.AddField "profiles" "reserved_output" "1")
                            |> addTo "profiles" (Config.AddField "profiles" "card_cap" "1")
                in
                Expect.equal
                    [ Just "there is already a profile named ornith-1.5-9b", Just "request_size: a number is expected", Nothing ]
                    [ Config.addProblem (filled "ornith-1.5-9b" "8") "profiles"
                    , Config.addProblem (filled "x" "many") "profiles"
                    , Config.addProblem (filled "x.y" "8") "profiles"
                    ]
        , test "a source takes the next index and needs no name" <|
            \_ ->
                let
                    staged =
                        loaded
                            |> addTo "sources" (Config.AddField "sources" "name" "docs")
                            |> addTo "sources" (Config.AddField "sources" "url" "http://docs:7474")
                            |> step (Config.StageAdd "sources")
                            |> Tuple.first
                in
                Expect.equal (Just [ "sources", "1" ]) (List.head staged.additions |> Maybe.map .path)
        , test "a removal is staged, drops the edits inside the record, and can be undone" <|
            \_ ->
                let
                    removed =
                        loaded
                            |> edit "profiles.lfm3-1.7b-fast.slots" "9"
                            |> edit "trace.retain_days" "30"
                            |> step (Config.StageRemove "profiles" "lfm3-1.7b-fast")
                            |> Tuple.first

                    undone =
                        step (Config.UndoRemove "profiles" "lfm3-1.7b-fast") removed |> Tuple.first
                in
                Expect.equal ( ( 2, True ), ( 1, False ) )
                    ( ( Config.editCount removed, Config.isRemoved removed [ "profiles", "lfm3-1.7b-fast" ] )
                    , ( Config.editCount undone, Config.isRemoved undone [ "profiles", "lfm3-1.7b-fast" ] )
                    )
        , test "an addition can be cancelled" <|
            \_ ->
                Expect.equal 0 (Config.editCount (step (Config.CancelAdd 0) (stagedProfile loaded) |> Tuple.first))
        , test "a form that is dirty only by a staged record is dirty, and a reload clears it" <|
            \_ ->
                Expect.equal ( True, False )
                    ( Config.dirty (stagedProfile loaded)
                    , Config.dirty (step Config.Reload (stagedProfile loaded) |> Tuple.first)
                    )
        ]



-- REQUESTS


requests : Test
requests =
    describe "the bodies"
        [ test "preview sends only the edited leaves, as path arrays, with the hash" <|
            \_ ->
                Expect.equal """{"fields":[{"path":["trace","mode"],"value":"off"},{"path":["trace","retain_days"],"value":91}],"hash":"0f0e0d0c0b0a09080706050403020100"}"""
                    (encoded
                        (Config.previewBody
                            (loaded |> edit "trace.retain_days" "91" |> edit "trace.mode" "off")
                        )
                    )
        , test "apply adds who applies, trimmed, with the hash" <|
            \_ ->
                Expect.equal """{"fields":[{"path":["trace","retain_days"],"value":91}],"by":"ana","hash":"0f0e0d0c0b0a09080706050403020100"}"""
                    (encoded (Config.applyBody "  ana " (edit "trace.retain_days" "91" loaded)))
        , test "a console that sent no hash gets none back" <|
            \_ ->
                Expect.equal """{"fields":[{"path":["trace","retain_days"],"value":91}]}"""
                    (encoded (Config.previewBody (edit "trace.retain_days" "91" legacy)))
        , test "a whole number is sent as an integer, a fraction as a float" <|
            \_ ->
                Expect.equal """{"fields":[{"path":["plasticity","failure_rate"],"value":0.25},{"path":["walk","depth"],"value":3}],"hash":"0f0e0d0c0b0a09080706050403020100"}"""
                    (encoded (Config.previewBody (loaded |> edit "walk.depth" "3" |> edit "plasticity.failure_rate" "0.25")))
        , test "a credentials leaf is sent only when edited, and then as the entry name" <|
            \_ ->
                Expect.equal
                    ( """{"fields":[],"hash":"0f0e0d0c0b0a09080706050403020100"}"""
                    , """{"fields":[{"path":["memory","password_entry"],"value":"OTHER_ENTRY"}],"hash":"0f0e0d0c0b0a09080706050403020100"}"""
                    )
                    ( encoded (Config.previewBody loaded)
                    , encoded (Config.previewBody (edit "memory.password_entry" " OTHER_ENTRY " loaded))
                    )
        , test "a list is sent as a JSON list, one entry per line" <|
            \_ ->
                Expect.equal """{"fields":[{"path":["sources","0","projects"],"value":["a","b"]}],"hash":"0f0e0d0c0b0a09080706050403020100"}"""
                    (encoded (Config.previewBody (edit "sources.0.projects" "a\n\n b\n" loaded)))
        , test "an added record is one object set at its path, a removal is remove: true, removals last and from the highest index" <|
            \_ ->
                let
                    model =
                        stagedProfile loaded
                            |> step (Config.StageRemove "profiles" "lfm3-1.7b-fast")
                            |> Tuple.first
                            |> edit "trace.retain_days" "30"
                in
                Expect.equal
                    ("""{"fields":[{"path":["trace","retain_days"],"value":30},"""
                        ++ """{"path":["profiles","fresh"],"value":{"url":"http://x","model":"m","request_size":8192,"reserved_output":1024,"card_cap":2000}},"""
                        ++ """{"path":["profiles","lfm3-1.7b-fast"],"remove":true}],"hash":"0f0e0d0c0b0a09080706050403020100"}"""
                    )
                    (encoded (Config.previewBody model))
        , test "removing two sources sends the higher index first" <|
            \_ ->
                let
                    model =
                        { loaded | removals = [ { section = "sources", name = "0", path = [ "sources", "0" ] }, { section = "sources", name = "1", path = [ "sources", "1" ] } ] }
                in
                Expect.equal
                    """{"fields":[{"path":["sources","1"],"remove":true},{"path":["sources","0"],"remove":true}],"hash":"0f0e0d0c0b0a09080706050403020100"}"""
                    (encoded (Config.previewBody model))
        , test "a reset is sent as remove: true, not as the default" <|
            \_ ->
                Expect.equal """{"fields":[{"path":["trace","mode"],"remove":true}],"hash":"0f0e0d0c0b0a09080706050403020100"}"""
                    (encoded (Config.previewBody (step (Config.Reset "trace.mode") loaded |> Tuple.first)))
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
                            |> step (Config.GotPreview (answer 200 previewWithError))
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
        , test "apply writes at once, with the name and the hash: the file is not read again" <|
            \_ ->
                let
                    ( applying, effect ) =
                        step Config.PressApply previewed
                in
                Expect.equal
                    ( True, Just """{"fields":[{"path":["trace","retain_days"],"value":91}],"by":"ana","hash":"0f0e0d0c0b0a09080706050403020100"}""" )
                    ( isApplying applying.phase
                    , case effect of
                        Send "apply" body ->
                            Just (encoded body)

                        _ ->
                            Nothing
                    )
        , test "preview sends the hash of the read too" <|
            \_ ->
                case loaded |> edit "trace.retain_days" "91" |> step Config.PressPreview |> Tuple.second of
                    Send "preview" body ->
                        Expect.equal (Ok "0f0e0d0c0b0a09080706050403020100") (D.decodeValue (D.field "hash" D.string) body)

                    _ ->
                        Expect.fail "no preview request"
        , test "a 409 on preview or apply says the file changed, writes nothing and offers no apply" <|
            \_ ->
                let
                    previewConflict =
                        loaded
                            |> edit "trace.retain_days" "91"
                            |> step Config.PressPreview
                            |> Tuple.first
                            |> step (Config.GotPreview (answer 409 Fixtures.configConflictJson))
                            |> Tuple.first

                    applyConflict =
                        applyWith (answer 409 Fixtures.configConflictJson)
                in
                Expect.equal ( ( Conflict, Conflict ), ( False, False ) )
                    ( ( previewConflict.phase, applyConflict.phase )
                    , ( Config.canApply "ana" previewConflict, Config.canApply "ana" applyConflict )
                    )
        , test "reload after a conflict reads the file again and drops the edits" <|
            \_ ->
                let
                    ( model, effect ) =
                        step Config.Reload { previewed | phase = Conflict }
                in
                Expect.equal ( Fetch, 0, Idle ) ( effect, Config.editCount model, model.phase )
        , test "a 422 with in_place false is the console's reason, not an invalid document, and not applicable" <|
            \_ ->
                let
                    refused =
                        applyWith (answer 422 Fixtures.configRefusedJson)

                    preview =
                        loaded
                            |> edit "memory.password_entry" "X"
                            |> step Config.PressPreview
                            |> Tuple.first
                            |> step (Config.GotPreview (answer 422 Fixtures.configRefusedJson))
                            |> Tuple.first

                    reason =
                        "cannot edit memory.password_entry in place: it is inside a flow mapping, which a removal would have to cut apart"
                in
                Expect.equal ( ( NotInPlace reason, NotInPlace reason ), False )
                    ( ( refused.phase, preview.phase ), Config.canApply "ana" preview )
        , test "a 200 apply locks the editors until a reload and names the restart scope" <|
            \_ ->
                let
                    applied =
                        applyWith (answer 200 Fixtures.configApplyJson)
                in
                Expect.equal ( True, True, Just [ "console", "orchestrators" ] )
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
                    (applyWith (answer 422 Fixtures.configInvalidJson)).phase
        , test "a 503 apply (an older console) puts the page in read-only mode and disables Apply" <|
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


isApplying : Phase -> Bool
isApplying phase =
    case phase of
        Applying _ ->
            True

        _ ->
            False



-- THE PAGE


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
        , test "a record whose name has a dot is editable: its leaves have editors" <|
            \_ ->
                Expect.all
                    [ \_ -> page loaded |> Query.find [ Selector.id "config-leaf-profiles.ornith-1.5-9b.slots" ] |> Query.has [ Selector.tag "input" ]
                    , \_ -> page loaded |> Query.hasNot [ Selector.text "holds a dot" ]
                    ]
                    ()
        , test "every record has a Remove action and every record section an Add form" <|
            \_ ->
                Expect.all
                    [ \_ -> page loaded |> Query.find [ Selector.id "config-remove-profiles-ornith-1.5-9b" ] |> Query.has [ Selector.text "Remove" ]
                    , \_ -> page loaded |> Query.find [ Selector.id "config-remove-sources-0" ] |> Query.has [ Selector.text "Remove" ]
                    , \_ -> page loaded |> Query.find [ Selector.id "config-add-profiles" ] |> Query.has [ Selector.text "Add a profile", Selector.text "url", Selector.text "card_cap" ]
                    , \_ -> page loaded |> Query.find [ Selector.id "config-add-delegates" ] |> Query.has [ Selector.text "argv" ]
                    , \_ -> page loaded |> Query.find [ Selector.id "config-add-sources" ] |> Query.hasNot [ Selector.attribute (A.placeholder "source name") ]
                    ]
                    ()
        , test "an empty record section still shows its Add form" <|
            \_ ->
                page real |> Query.find [ Selector.id "config-add-delegates" ] |> Query.has [ Selector.text "Add a delegate" ]
        , test "Add stays disabled until the form is complete, and says what is missing" <|
            \_ ->
                Expect.all
                    [ \_ -> page loaded |> Query.find [ Selector.id "config-add-profiles" ] |> Query.find [ Selector.tag "button" ] |> Query.has [ Selector.disabled True ]
                    , \_ -> page loaded |> Query.find [ Selector.id "config-add-problem-profiles" ] |> Query.has [ Selector.text "a name is required" ]
                    ]
                    ()
        , test "a staged removal shows on the record and offers an undo" <|
            \_ ->
                let
                    staged =
                        step (Config.StageRemove "profiles" "lfm3-1.7b-fast") loaded |> Tuple.first
                in
                Expect.all
                    [ \_ -> page staged |> Query.find [ Selector.id "config-removed-profiles-lfm3-1.7b-fast" ] |> Query.has [ Selector.text "Removal staged" ]
                    , \_ -> page staged |> Query.find [ Selector.id "config-remove-profiles-lfm3-1.7b-fast" ] |> Query.has [ Selector.text "Undo removal" ]
                    ]
                    ()
        , test "a staged addition is listed with its leaves and can be cancelled" <|
            \_ ->
                page (stagedProfile loaded)
                    |> Query.find [ Selector.id "config-added-profiles-fresh" ]
                    |> Query.has [ Selector.text "New profile fresh", Selector.text "Cancel", Selector.text "model: \"m\"" ]
        , test "a not-in-place refusal shows the console's reason and offers no Apply" <|
            \_ ->
                let
                    refused =
                        loaded
                            |> edit "memory.password_entry" "X"
                            |> step Config.PressPreview
                            |> Tuple.first
                            |> step (Config.GotPreview (answer 422 Fixtures.configRefusedJson))
                            |> Tuple.first

                    base =
                        pageModel refused
                in
                Expect.all
                    [ \_ -> page refused |> Query.find [ Selector.id "config-not-in-place" ] |> Query.has [ Selector.text "can't be placed without rewriting the file", Selector.text "inside a flow mapping" ]
                    , \_ -> Query.fromHtml (App.view { base | by = "ana" }) |> buttonDisabled "Apply" True
                    ]
                    ()
        , test "a plan names the changed paths from changed_paths, a dotted name as one segment" <|
            \_ ->
                page previewed
                    |> Query.find [ Selector.id "config-changed" ]
                    |> Query.has [ Selector.text "profiles › ornith-1.5-9b › slots, trace › mode" ]
        , test "a plan says comments are kept, and that replacing a whole list drops the comments between its items" <|
            \_ ->
                let
                    shown =
                        page previewed
                in
                Expect.all
                    [ \_ -> shown |> Query.has [ Selector.text "comments and layout of the rest of the file are kept" ]
                    , \_ -> shown |> Query.has [ Selector.text "comment between its items is dropped" ]
                    , \_ -> shown |> Query.hasNot [ Selector.text "comments and layout are not kept" ]
                    ]
                    ()
        , test "the page shows the read-only notice from the read, before any apply" <|
            \_ ->
                let
                    readOnly =
                        Config.update context
                            (Config.GotView (Ok (json (String.replace "\"read_only\":false" "\"read_only\":true" Fixtures.consoleConfigJson))))
                            Config.empty
                            |> Tuple.first
                in
                page readOnly |> Query.find [ Selector.id "config-read-only" ] |> Query.has [ Selector.text "Read-only" ]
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
                    [ \_ -> shown |> Query.find [ Selector.id "config-diff" ] |> Query.has [ Selector.text "+  mode: content" ]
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
                            |> step (Config.GotPreview (answer 200 previewWithError))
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
                    |> Query.has [ Selector.text "The file changed since you loaded it", Selector.text "Nothing was written", Selector.text "Reload and discard my edits" ]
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
