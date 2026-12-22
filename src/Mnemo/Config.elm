module Mnemo.Config exposing
    ( AddForm
    , Addition
    , Context
    , Draft
    , Effect(..)
    , Kind(..)
    , Leaf
    , Load(..)
    , Model
    , Msg(..)
    , Pending(..)
    , Phase(..)
    , Plan
    , Record
    , Refusal
    , Removal
    , Section
    , Shown(..)
    , Source(..)
    , SpaceFile
    , addFields
    , addProblem
    , applyBody
    , canApply
    , canPreview
    , changedTexts
    , currentText
    , defaultText
    , describeError
    , dirty
    , draftErrors
    , editCount
    , empty
    , isEnum
    , isRecordSection
    , isRemoved
    , kindOf
    , leaf
    , leafDecoder
    , locked
    , originalText
    , planDecoder
    , previewBody
    , records
    , restartText
    , spacesOf
    , update
    , viewDecoder
    , visible
    )

{-| The global configuration editor of `mnemo-config-editor` (graphos-studio #49),
as pure rules: the console's `GET /api/config` decoded into sections of leaves
(path, value, default, source), the edits a person makes as drafts, the
preview and apply bodies, and what each answer of the console means. Nothing
here sends a request: `update` returns an `Effect` and the page sends it.

The console, not this module, validates and writes. An edit is only ever a
proposal sent to `POST /api/config/preview` and `/apply`; the page shows the
console's diff, errors and restart scope, and never claims a change is live.

The contract (`config-edit-in-place`, poc-graphos #122) addresses a leaf by an
array of segments, so a record named `ornith-1.5-9b` is editable. The read
carries the content `hash` of the file, which preview and apply send back: a
`409` means the file changed since the page read it, and the page does not
read the file again before an apply. Each leaf carries its `type` and `enum`,
and the top level `read_only`; a console that sends none of them (an older
console) still reads: a string `path` is split on dots, the editor kind is
inferred from the value, and read-only is learned from a `503`.

-}

import Dict exposing (Dict)
import Json.Decode as D
import Json.Encode as E
import Mnemo.Api as Api
import Mnemo.TraceLink as TraceLink



-- THE CONSOLE'S VIEW


type Source
    = FromFile
    | FromDefault


{-| A leaf's value as the console shows it: a plain JSON value, or, for a leaf
that names a credentials entry, the entry's name and whether it is `configured`
or `missing`. A credentials value never appears.
-}
type Shown
    = Plain E.Value
    | Credential { entry : String, status : String }


{-| `path` is the dotted text (`path_text`), used to name a leaf in the page;
`segments` is the exact address the console takes, so a name that holds a dot
stays one segment. `valueType` and `options` are the console's `type` and
`enum` (`Nothing` and `[]` from an older console).
-}
type alias Leaf =
    { path : String
    , segments : List String
    , shown : Shown
    , default : Maybe E.Value
    , source : Source
    , valueType : Maybe String
    , options : List String
    }


type alias Section =
    { name : String
    , leaves : List Leaf
    }


sectionOrder : List String
sectionOrder =
    [ "space"
    , "memory"
    , "sources"
    , "profiles"
    , "default_profile"
    , "delegates"
    , "plasticity"
    , "walk"
    , "console"
    , "trace"
    , "concurrency"
    , "orchestrator"
    , "delivery"
    , "linear"
    , "tool_manifests"
    ]


{-| `GET /api/config`: one member per section. A section is an object of leaves
keyed by the rest of their path, or, for a key that has no children
(`concurrency`, `space`), the leaf itself.
-}
viewDecoder : D.Decoder (List Section)
viewDecoder =
    D.keyValuePairs D.value
        |> D.andThen
            (\pairs ->
                pairs
                    |> List.filter (\( name, _ ) -> name /= "hash" && name /= "read_only" && name /= "config_file")
                    |> List.foldr
                        (\( name, value ) acc ->
                            D.map2 (\leaves rest -> { name = name, leaves = leaves } :: rest)
                                (D.decodeValue sectionBody value |> resultDecoder)
                                acc
                        )
                        (D.succeed [])
                    |> D.map (List.sortBy (\section -> sectionRank section.name))
            )


resultDecoder : Result D.Error a -> D.Decoder a
resultDecoder result =
    case result of
        Ok value ->
            D.succeed value

        Err why ->
            D.fail (D.errorToString why)


{-| The top level of `GET /api/config` besides the sections: the content hash
of the file and the read-only flag. Both are absent from an older console.
-}
type alias Meta =
    { hash : Maybe String
    , readOnly : Bool
    , file : Maybe SpaceFile
    }


metaDecoder : D.Decoder Meta
metaDecoder =
    D.map3 Meta
        (D.maybe (D.field "hash" D.string))
        (D.oneOf [ D.field "read_only" D.bool, D.succeed False ])
        (D.maybe (D.field "config_file" fileDecoder))


{-| The file a space's configuration comes from (`GET /api/config?space=S`,
`console-space-config`, console API v4): the space it belongs to, its `path`
(`Nothing` when the space has no file of its own), whether it `own`s the
console's loaded file, its last `modified` time and, when the console cannot
edit it, the `reason`. A file the console cannot read or that belongs to
another space still answers with a reason, never with another file's values.
-}
type alias SpaceFile =
    { space : String
    , path : Maybe String
    , own : Bool
    , modified : Maybe String
    , reason : Maybe String
    }


fileDecoder : D.Decoder SpaceFile
fileDecoder =
    D.map5 SpaceFile
        (D.field "space" D.string)
        (D.oneOf [ D.field "path" (D.nullable D.string), D.succeed Nothing ])
        (D.oneOf [ D.field "own" D.bool, D.succeed False ])
        (D.oneOf [ D.field "modified" (D.nullable D.string), D.succeed Nothing ])
        (D.oneOf [ D.field "reason" (D.nullable D.string), D.succeed Nothing ])


sectionRank : String -> ( Int, String )
sectionRank name =
    case List.filter (\( _, known ) -> known == name) (List.indexedMap Tuple.pair sectionOrder) of
        ( index, _ ) :: _ ->
            ( index, name )

        [] ->
            ( List.length sectionOrder, name )


sectionBody : D.Decoder (List Leaf)
sectionBody =
    D.oneOf
        [ leafDecoder |> D.map List.singleton
        , D.keyValuePairs leafDecoder |> D.map (List.map Tuple.second)
        ]


leafDecoder : D.Decoder Leaf
leafDecoder =
    D.map5
        (\( segments, text ) shown default source ( valueType, options ) ->
            { path = text
            , segments = segments
            , shown = shown
            , default = default
            , source = source
            , valueType = valueType
            , options = options
            }
        )
        pathDecoder
        (D.field "value" shownDecoder)
        (D.field "default" (D.nullable D.value))
        (D.field "source" sourceDecoder)
        (D.map2 Tuple.pair
            (D.maybe (D.field "type" D.string))
            (D.oneOf [ D.field "enum" (D.list D.string), D.succeed [] ])
        )


{-| The segments and the dotted text of a leaf: `path` is an array and
`path_text` its text; an older console sends `path` as the dotted string, which
is split on dots (a name that holds a dot cannot be told apart there).
-}
pathDecoder : D.Decoder ( List String, String )
pathDecoder =
    D.oneOf
        [ D.field "path" (D.list D.string)
            |> D.andThen
                (\segments ->
                    D.oneOf [ D.field "path_text" D.string, D.succeed (String.join "." segments) ]
                        |> D.map (Tuple.pair segments)
                )
        , D.field "path" D.string
            |> D.map (\text -> ( String.split "." text, text ))
        ]


shownDecoder : D.Decoder Shown
shownDecoder =
    D.oneOf
        [ D.map2 (\entry status -> Credential { entry = entry, status = status })
            (D.field "entry" D.string)
            (D.field "status" D.string)
        , D.map Plain D.value
        ]


sourceDecoder : D.Decoder Source
sourceDecoder =
    D.string
        |> D.andThen
            (\name ->
                case name of
                    "file" ->
                        D.succeed FromFile

                    "default" ->
                        D.succeed FromDefault

                    other ->
                        D.fail ("unknown source " ++ other)
            )


leaf : String -> List Section -> Maybe Leaf
leaf path sections =
    sections
        |> List.concatMap .leaves
        |> List.filter (\candidate -> candidate.path == path)
        |> List.head



-- RECORDS (profiles, delegates, sources)


{-| A group of leaves the file keeps together: a profile, a delegate, a source,
or the leaves of a section that has no repeated record (`name` is empty).
`path` is the record's address (`["profiles", "ornith-1.5-9b"]`), which a
removal sends; it is empty for a section without records.
-}
type alias Record =
    { name : String
    , path : List String
    , leaves : List ( String, Leaf )
    }


{-| The sections whose entries are records a person can add and remove.
-}
isRecordSection : String -> Bool
isRecordSection name =
    List.member name [ "profiles", "delegates", "sources" ]


{-| Group a section's leaves by record: the second segment of a leaf's path is
the record's name (a profile or a delegate) or its index (a source), whatever
characters it holds.
-}
records : Section -> List Record
records section =
    if isRecordSection section.name then
        section.leaves
            |> List.foldl
                (\item acc ->
                    case item.segments of
                        _ :: name :: rest ->
                            Dict.update name
                                (\old -> Just (( String.join "." rest, item ) :: Maybe.withDefault [] old))
                                acc

                        _ ->
                            acc
                )
                Dict.empty
            |> Dict.toList
            |> List.sortBy (\( name, _ ) -> ( Maybe.withDefault 0 (String.toInt name), name ))
            |> List.map
                (\( name, items ) ->
                    { name = name
                    , path = [ section.name, name ]
                    , leaves = List.reverse items
                    }
                )

    else
        let
            prefix =
                section.name ++ "."
        in
        [ { name = ""
          , path = []
          , leaves = List.map (\item -> ( stripPrefix prefix item.path, item )) section.leaves
          }
        ]


stripPrefix : String -> String -> String
stripPrefix prefix text =
    if String.startsWith prefix text then
        String.dropLeft (String.length prefix) text

    else
        text



-- ADDING AND REMOVING A RECORD


{-| A record the person asked to add: its address and the leaves of the form,
sent as one object set at that address.
-}
type alias Addition =
    { section : String
    , name : String
    , path : List String
    , values : List ( String, E.Value )
    }


{-| A record the person asked to remove.
-}
type alias Removal =
    { section : String
    , name : String
    , path : List String
    }


{-| The "Add" form of a record section: the record's name and the text of each
leaf the form asks for.
-}
type alias AddForm =
    { name : String
    , values : Dict String String
    }


{-| The leaves an "Add" form asks for, in order, with the editor of each. The
console's leaf table does not say which leaves a record needs, so these are the
ones its validation refused to go without when this form was written; the
preview still tells what is missing.
-}
addFields : String -> List ( String, Kind )
addFields section =
    case section of
        "profiles" ->
            [ ( "url", Text )
            , ( "model", Text )
            , ( "request_size", Number )
            , ( "reserved_output", Number )
            , ( "card_cap", Number )
            ]

        "delegates" ->
            [ ( "argv", Lines ) ]

        "sources" ->
            [ ( "name", Text ), ( "url", Text ) ]

        _ ->
            []


isRemoved : Model -> List String -> Bool
isRemoved model path =
    List.any (\removal -> removal.path == path) model.removals


{-| The record name a staged addition or an existing record would take: the
text typed, or for a source (a list item) the next index.
-}
nextName : Model -> String -> String
nextName model section =
    let
        existing =
            List.filter (\candidate -> candidate.name == section) model.sections
                |> List.head
                |> Maybe.map (records >> List.map .name)
                |> Maybe.withDefault []

        staged =
            List.filter (\addition -> addition.section == section) model.additions
                |> List.map .name

        highest =
            (existing ++ staged)
                |> List.filterMap String.toInt
                |> List.maximum
    in
    String.fromInt (Maybe.withDefault -1 highest + 1)


{-| Why the form of a section cannot be staged yet, or `Nothing` when it can.
-}
addProblem : Model -> String -> Maybe String
addProblem model section =
    let
        form =
            Dict.get section model.addForms |> Maybe.withDefault { name = "", values = Dict.empty }

        name =
            String.trim form.name

        taken =
            List.filter (\candidate -> candidate.name == section) model.sections
                |> List.head
                |> Maybe.map (records >> List.map .name)
                |> Maybe.withDefault []
                |> (\held -> held ++ List.map .name (List.filter (\addition -> addition.section == section) model.additions))

        fieldProblem ( leafName, kind ) =
            let
                raw =
                    Dict.get leafName form.values |> Maybe.withDefault ""
            in
            if String.isEmpty (String.trim raw) then
                Just (leafName ++ " is required")

            else
                case parse kind raw of
                    Err why ->
                        Just (leafName ++ ": " ++ why)

                    Ok _ ->
                        Nothing
    in
    if section /= "sources" && String.isEmpty name then
        Just "a name is required"

    else if section /= "sources" && List.member name taken then
        Just ("there is already a " ++ String.dropRight 1 section ++ " named " ++ name)

    else
        addFields section
            |> List.filterMap fieldProblem
            |> List.head



-- EDITORS


{-| The editor a leaf gets. The console sends no schema, so the kind is read
from the value, the default and a short table of known enums.
-}
type Kind
    = Text
    | Number
    | Flag
    | Choice (List String)
    | Lines
    | RawJson
    | CredentialName
    | Spaces


isEnum : Kind -> Bool
isEnum kind =
    case kind of
        Choice _ ->
            True

        _ ->
            False


kindOf : Leaf -> Kind
kindOf item =
    case item.shown of
        Credential _ ->
            CredentialName

        Plain value ->
            if item.path == "console.spaces" then
                Spaces

            else if not (List.isEmpty item.options) then
                Choice item.options

            else
                case item.valueType of
                    Just name ->
                        kindOfType name value item.default

                    Nothing ->
                        inferredKind item value


{-| The editor of a leaf the console typed: `string`, `integer` and `number`,
`boolean`, `list` (a list of strings is one entry per line, any other list is
JSON) and `entry` (a credentials entry name). A type this page does not know is
inferred from the value, as for an older console.
-}
kindOfType : String -> E.Value -> Maybe E.Value -> Kind
kindOfType name value default =
    case name of
        "string" ->
            Text

        "integer" ->
            Number

        "number" ->
            Number

        "boolean" ->
            Flag

        "entry" ->
            CredentialName

        "list" ->
            case nullTo default value of
                Nothing ->
                    Lines

                Just held ->
                    if isNull held || ok (D.decodeValue (D.list D.string) held) then
                        Lines

                    else
                        RawJson

        _ ->
            kindOfValue (isNull value) (Maybe.withDefault value default)


nullTo : Maybe E.Value -> E.Value -> Maybe E.Value
nullTo default value =
    if isNull value then
        default

    else
        Just value


{-| An older console sends no `type` and no `enum`: the kind is read from the
value, the default and a short table of the enums it knew then.
-}
inferredKind : Leaf -> E.Value -> Kind
inferredKind item value =
    if item.path == "trace.mode" then
        Choice [ "off", "sizes", "content" ]

    else if String.startsWith "profiles." item.path && String.endsWith ".kind" item.path then
        Choice [ "chat", "decision" ]

    else
        kindOfValue (isNull value) (Maybe.withDefault value item.default)


kindOfValue : Bool -> E.Value -> Kind
kindOfValue valueIsNull value =
    if ok (D.decodeValue D.bool value) then
        Flag

    else if ok (D.decodeValue D.float value) then
        Number

    else if ok (D.decodeValue D.string value) then
        Text

    else if ok (D.decodeValue (D.list D.string) value) then
        Lines

    else if valueIsNull && isNull value then
        Text

    else
        RawJson


ok : Result e a -> Bool
ok result =
    case result of
        Ok _ ->
            True

        Err _ ->
            False


isNull : E.Value -> Bool
isNull value =
    D.decodeValue (D.null ()) value == Ok ()


{-| A value as the text an editor holds.
-}
valueText : Kind -> E.Value -> String
valueText kind value =
    case kind of
        Lines ->
            linesText value

        Spaces ->
            linesText value

        _ ->
            if isNull value then
                ""

            else
                case D.decodeValue D.string value of
                    Ok text ->
                        text

                    Err _ ->
                        E.encode 0 value


linesText : E.Value -> String
linesText value =
    case D.decodeValue (D.list D.string) value of
        Ok items ->
            String.join "\n" items

        Err _ ->
            E.encode 0 value


originalText : Leaf -> String
originalText item =
    case item.shown of
        Credential credential ->
            credential.entry

        Plain value ->
            valueText (kindOf item) value


defaultText : Leaf -> Maybe String
defaultText item =
    item.default
        |> Maybe.map (valueText (kindOf item))


{-| A draft: what the person typed, and what it means once parsed, or why it
cannot be sent. `segments` is the leaf's address; `remove` is a reset to the
default, sent as a removal of the key (`text` then shows the default).
-}
type alias Draft =
    { text : String
    , parsed : Result String E.Value
    , segments : List String
    , remove : Bool
    }


{-| The parse of a draft, with the rule the page can check before the console
does: `trace.grafana.url_template` is an absolute http(s) URL naming
`{trace_id}` (`Mnemo.TraceLink.validateTemplate`). The console still decides.
-}
parseLeaf : Leaf -> String -> Result String E.Value
parseLeaf item raw =
    if item.path == "trace.grafana.url_template" then
        TraceLink.validateTemplate raw
            |> Result.map E.string

    else
        parse (kindOf item) raw


parse : Kind -> String -> Result String E.Value
parse kind raw =
    case kind of
        Text ->
            Ok (E.string raw)

        Number ->
            let
                trimmed =
                    String.trim raw
            in
            case String.toInt trimmed of
                Just whole ->
                    Ok (E.int whole)

                Nothing ->
                    case String.toFloat trimmed of
                        Just fraction ->
                            Ok (E.float fraction)

                        Nothing ->
                            Err "a number is expected"

        Flag ->
            case String.trim raw of
                "true" ->
                    Ok (E.bool True)

                "false" ->
                    Ok (E.bool False)

                _ ->
                    Err "true or false is expected"

        Choice options ->
            if List.member raw options then
                Ok (E.string raw)

            else
                Err ("one of " ++ String.join ", " options ++ " is expected")

        Lines ->
            Ok (linesValue raw)

        Spaces ->
            Ok (linesValue raw)

        RawJson ->
            D.decodeString D.value raw
                |> Result.mapError (\_ -> "valid JSON is expected")

        CredentialName ->
            let
                name =
                    String.trim raw
            in
            if String.isEmpty name || String.any (\c -> c == ' ' || c == '=') name then
                Err "an entry name without spaces or = is expected"

            else
                Ok (E.string name)


linesValue : String -> E.Value
linesValue raw =
    String.lines raw
        |> List.map String.trim
        |> List.filter (not << String.isEmpty)
        |> E.list E.string


{-| The served spaces a `console.spaces` draft holds.
-}
spacesOf : String -> List String
spacesOf raw =
    String.lines raw |> List.map String.trim |> List.filter (not << String.isEmpty)



-- THE PAGE'S STATE


type Load
    = NotRead
    | Loading
    | Loaded
    | NotServed
    | LoadFailed String


{-| Where an edit is. Preview and apply each carry the plan the console
answered, so a refusal after the write (the audit) can still say what was
written.
-}
type Phase
    = Idle
    | Previewing
    | Previewed Plan
    | Applying Plan
    | Applied Plan (Maybe String)
    | Conflict
    | NotInPlace String
    | Refused Refusal
    | Failed String


{-| What the console answered to a preview or an apply that proposed
something it does not accept.
-}
type alias Refusal =
    { status : Int
    , message : String
    , errors : List String
    }


{-| The console's plan of a change: the YAML, the diff, the validation
messages, the changed paths (as dotted texts, and as arrays of segments when the
console sends `changed_paths`) and the restart scope (`none`, `console`,
`orchestrators`).
-}
type alias Plan =
    { yaml : String
    , diff : String
    , errors : List String
    , warnings : List String
    , changed : List String
    , changedPaths : List (List String)
    , restart : List String
    }


{-| What the person asked to do while the form is dirty, waiting for the answer
of the guard.
-}
type Pending
    = LeaveTo String
    | SwitchSpace String
    | ChangeScope (Maybe String)


type alias Model =
    { load : Load
    , sections : List Section
    , hash : Maybe String
    , edits : Dict String Draft
    , additions : List Addition
    , removals : List Removal
    , addForms : Dict String AddForm
    , search : String
    , phase : Phase
    , readOnly : Maybe String
    , leaving : Maybe Pending
    , scope : Maybe String
    , file : Maybe SpaceFile
    }


empty : Model
empty =
    { load = NotRead
    , sections = []
    , hash = Nothing
    , edits = Dict.empty
    , additions = []
    , removals = []
    , addForms = Dict.empty
    , search = ""
    , phase = Idle
    , readOnly = Nothing
    , leaving = Nothing
    , scope = Nothing
    , file = Nothing
    }


editCount : Model -> Int
editCount model =
    Dict.size model.edits + List.length model.additions + List.length model.removals


dirty : Model -> Bool
dirty model =
    editCount model > 0


{-| The editors are frozen once a change is applied: the page shows the old
values until it reads the file again.
-}
locked : Model -> Bool
locked model =
    case model.phase of
        Applied _ _ ->
            True

        _ ->
            False


currentText : Model -> Leaf -> String
currentText model item =
    case Dict.get item.path model.edits of
        Just draft ->
            draft.text

        Nothing ->
            originalText item


{-| The leaves whose path or section matches the search, case-insensitively.
-}
visible : Model -> Section -> Section
visible model section =
    let
        needle =
            String.toLower (String.trim model.search)
    in
    if String.isEmpty needle then
        section

    else
        { section
            | leaves =
                List.filter
                    (\item ->
                        String.contains needle (String.toLower item.path)
                            || String.contains needle (String.toLower (originalText item))
                    )
                    section.leaves
        }


{-| Each edit that cannot be sent, with the reason.
-}
draftErrors : Model -> List ( String, String )
draftErrors model =
    Dict.toList model.edits
        |> List.filterMap
            (\( path, draft ) ->
                case draft.parsed of
                    Err why ->
                        Just ( path, why )

                    Ok _ ->
                        Nothing
            )


canPreview : Model -> Bool
canPreview model =
    dirty model
        && List.isEmpty (draftErrors model)
        && not (locked model)
        && model.load
        == Loaded


{-| Apply needs a plan with no validation error, a name, a write that was not
refused as read-only, and nothing edited since the preview.
-}
canApply : String -> Model -> Bool
canApply by model =
    case model.phase of
        Previewed plan ->
            List.isEmpty plan.errors
                && not (String.isEmpty (String.trim by))
                && model.readOnly
                == Nothing

        _ ->
            False



-- REQUESTS


{-| The `fields` of a preview or an apply: the edited leaves (a value, or a
removal for a reset to the default), then the added records, then the removed
ones. A removal of a list item is sent after the others and from the highest
index down, so one removal never moves the item another one names.
-}
proposal : Model -> E.Value
proposal model =
    E.list identity
        (List.filterMap editEntry (Dict.values model.edits)
            ++ List.map additionEntry model.additions
            ++ List.map removalEntry (List.sortBy removalRank model.removals)
        )


editEntry : Draft -> Maybe E.Value
editEntry draft =
    if draft.remove then
        Just (E.object [ ( "path", E.list E.string draft.segments ), ( "remove", E.bool True ) ])

    else
        case draft.parsed of
            Ok value ->
                Just (E.object [ ( "path", E.list E.string draft.segments ), ( "value", value ) ])

            Err _ ->
                Nothing


additionEntry : Addition -> E.Value
additionEntry addition =
    E.object [ ( "path", E.list E.string addition.path ), ( "value", E.object addition.values ) ]


removalEntry : Removal -> E.Value
removalEntry removal =
    E.object [ ( "path", E.list E.string removal.path ), ( "remove", E.bool True ) ]


removalRank : Removal -> ( String, Int, String )
removalRank removal =
    ( removal.section
    , negate (Maybe.withDefault 0 (String.toInt removal.name))
    , removal.name
    )


withHash : Model -> List ( String, E.Value ) -> E.Value
withHash model members =
    let
        scoped =
            case model.scope of
                Just space ->
                    members ++ [ ( "space", E.string space ) ]

                Nothing ->
                    members
    in
    E.object
        (case model.hash of
            Just hash ->
                scoped ++ [ ( "hash", E.string hash ) ]

            Nothing ->
                scoped
        )


{-| The body of `POST /api/config/preview`: the edits as path arrays and the
`hash` of the read, so the console refuses a file that changed since.
-}
previewBody : Model -> E.Value
previewBody model =
    withHash model [ ( "fields", proposal model ) ]


{-| The body of `POST /api/config/apply`: the same edits, the hash and who
applies them.
-}
applyBody : String -> Model -> E.Value
applyBody by model =
    withHash model
        [ ( "fields", proposal model )
        , ( "by", E.string (String.trim by) )
        ]


{-| What the page sends next, for the page to turn into a request.
-}
type Effect
    = NoEffect
    | Fetch
    | Send String E.Value


type alias Context =
    { csrf : Maybe String
    , by : String
    }


type Msg
    = Edit String String
    | ToggleSpace String Bool
    | Reset String
    | AddName String String
    | AddField String String String
    | StageAdd String
    | CancelAdd Int
    | StageRemove String String
    | UndoRemove String String
    | Search String
    | PressPreview
    | PressApply
    | Reload
    | SelectScope (Maybe String)
    | KeepEditing
    | DiscardEdits
    | GotView (Result Api.Error E.Value)
    | GotPreview (Result Api.Error Api.ConfigAnswer)
    | GotApply (Result Api.Error Api.ConfigAnswer)


{-| Every change of the form drops the preview: it described other edits.
-}
setDraft : String -> String -> Model -> Model
setDraft path raw model =
    case leaf path model.sections of
        Nothing ->
            model

        Just item ->
            if locked model then
                model

            else
                let
                    edits =
                        if raw == originalText item then
                            Dict.remove path model.edits

                        else
                            Dict.insert path { text = raw, parsed = parseLeaf item raw, segments = item.segments, remove = False } model.edits
                in
                { model | edits = edits, phase = Idle }


update : Context -> Msg -> Model -> ( Model, Effect )
update context msg model =
    case msg of
        Edit path raw ->
            ( setDraft path raw model, NoEffect )

        ToggleSpace space on ->
            case leaf "console.spaces" model.sections of
                Nothing ->
                    ( model, NoEffect )

                Just item ->
                    let
                        held =
                            spacesOf (currentText model item)

                        next =
                            if on then
                                if List.member space held then
                                    held

                                else
                                    held ++ [ space ]

                            else
                                List.filter (\name -> name /= space) held
                    in
                    ( setDraft "console.spaces" (String.join "\n" next) model, NoEffect )

        Reset path ->
            ( reset path model, NoEffect )

        AddName section name ->
            ( updateForm section (\form -> { form | name = name }) model, NoEffect )

        AddField section name raw ->
            ( updateForm section (\form -> { form | values = Dict.insert name raw form.values }) model, NoEffect )

        StageAdd section ->
            ( stageAdd section model, NoEffect )

        CancelAdd index ->
            ( { model | additions = List.indexedMap Tuple.pair model.additions |> List.filter (\( at, _ ) -> at /= index) |> List.map Tuple.second, phase = Idle }
            , NoEffect
            )

        StageRemove section name ->
            ( stageRemove section name model, NoEffect )

        UndoRemove section name ->
            ( { model
                | removals = List.filter (\removal -> not (removal.section == section && removal.name == name)) model.removals
                , phase = Idle
              }
            , NoEffect
            )

        Search text ->
            ( { model | search = text }, NoEffect )

        PressPreview ->
            if canPreview model then
                case context.csrf of
                    Just _ ->
                        ( { model | phase = Previewing }, Send "preview" (previewBody model) )

                    Nothing ->
                        ( { model | phase = Failed "There is no session: reopen the console's URL." }, NoEffect )

            else
                ( model, NoEffect )

        PressApply ->
            case model.phase of
                Previewed plan ->
                    if canApply context.by model && context.csrf /= Nothing then
                        ( { model | phase = Applying plan }, Send "apply" (applyBody context.by model) )

                    else
                        ( model, NoEffect )

                _ ->
                    ( model, NoEffect )

        Reload ->
            ( { model | load = Loading, edits = Dict.empty, additions = [], removals = [], addForms = Dict.empty, phase = Idle, leaving = Nothing }
            , Fetch
            )

        SelectScope scope ->
            if scope == model.scope then
                ( model, NoEffect )

            else if dirty model then
                ( { model | leaving = Just (ChangeScope scope) }, NoEffect )

            else
                ( { model
                    | scope = scope
                    , load = Loading
                    , sections = []
                    , hash = Nothing
                    , file = Nothing
                    , readOnly = Nothing
                    , edits = Dict.empty
                    , additions = []
                    , removals = []
                    , addForms = Dict.empty
                    , phase = Idle
                    , leaving = Nothing
                  }
                , Fetch
                )

        KeepEditing ->
            ( { model | leaving = Nothing }, NoEffect )

        DiscardEdits ->
            ( { model | edits = Dict.empty, additions = [], removals = [], addForms = Dict.empty, phase = Idle, leaving = Nothing }, NoEffect )

        GotView (Ok value) ->
            case ( D.decodeValue viewDecoder value, D.decodeValue metaDecoder value ) of
                ( Ok sections, Ok meta ) ->
                    if not (answersScope model.scope meta.file) then
                        -- The read of a scope the page has left since: not this page's.
                        ( model, NoEffect )

                    else
                        ( { model
                            | load = Loaded
                            , sections = sections
                            , hash = meta.hash
                            , file = meta.file
                            , readOnly = readOnlyOf meta
                            , edits = Dict.empty
                            , additions = []
                            , removals = []
                            , addForms = Dict.empty
                            , phase = Idle
                          }
                        , NoEffect
                        )

                ( Err why, _ ) ->
                    ( { model | load = LoadFailed ("the configuration did not decode: " ++ D.errorToString why) }, NoEffect )

                ( _, Err why ) ->
                    ( { model | load = LoadFailed ("the configuration did not decode: " ++ D.errorToString why) }, NoEffect )

        GotView (Err Api.NotFound) ->
            case model.scope of
                Just space ->
                    ( { model | load = LoadFailed ("this console does not serve the space " ++ space ++ " (GET /api/config?space=" ++ space ++ " answered 404)") }, NoEffect )

                Nothing ->
                    ( { model | load = NotServed }, NoEffect )

        GotView (Err err) ->
            ( { model | load = LoadFailed (describeError "/api/config" err) }, NoEffect )

        GotPreview result ->
            case model.phase of
                Previewing ->
                    ( receivePreview result model, NoEffect )

                _ ->
                    ( model, NoEffect )

        GotApply result ->
            case model.phase of
                Applying plan ->
                    ( receiveApply plan result model, NoEffect )

                _ ->
                    ( model, NoEffect )


receivePreview : Result Api.Error Api.ConfigAnswer -> Model -> Model
receivePreview result model =
    case result of
        Err err ->
            { model | phase = Failed (describeError "/api/config/preview" err) }

        Ok answer ->
            if answer.status == 200 then
                case D.decodeString planDecoder answer.body of
                    Ok plan ->
                        { model | phase = Previewed plan }

                    Err why ->
                        { model | phase = Failed ("the preview did not decode: " ++ D.errorToString why) }

            else
                refuse answer model


receiveApply : Plan -> Result Api.Error Api.ConfigAnswer -> Model -> Model
receiveApply plan result model =
    case result of
        Err err ->
            { model | phase = Failed (describeError "/api/config/apply" err) }

        Ok answer ->
            case answer.status of
                200 ->
                    case D.decodeString planDecoder answer.body of
                        Ok applied ->
                            { model | phase = Applied applied Nothing }

                        Err _ ->
                            { model | phase = Applied plan Nothing }

                503 ->
                    let
                        refusal =
                            refusalOf answer
                    in
                    if String.startsWith "the configuration was written" refusal.message then
                        -- The file changed; only the audit record failed. Say so, never retry.
                        { model | phase = Applied plan (Just refusal.message) }

                    else
                        -- An older console learns "read only" here; a current one says it in the read.
                        { model | phase = Idle, readOnly = Just refusal.message }

                _ ->
                    refuse answer model


{-| What a status other than a good answer means, for a preview and an apply
alike: `404` no route, `403` the CSRF token, `409` the file changed since the
read (the stale `hash`), `422` with `in_place` false an edit the console cannot
place without rewriting the file, and any other status the console's message.
-}
refuse : Api.ConfigAnswer -> Model -> Model
refuse answer model =
    case answer.status of
        404 ->
            { model | load = NotServed, phase = Idle }

        403 ->
            { model | phase = Failed csrfMessage }

        409 ->
            { model | phase = Conflict }

        _ ->
            let
                refusal =
                    refusalOf answer
            in
            if answer.status == 422 && D.decodeString (D.field "in_place" D.bool) answer.body == Ok False then
                { model | phase = NotInPlace refusal.message }

            else
                { model | phase = Refused refusal }


{-| A read answers the scope the page asked for: the console's own file for the
global scope (no `config_file`), the named space's file for a space.
-}
answersScope : Maybe String -> Maybe SpaceFile -> Bool
answersScope scope file =
    case ( scope, file ) of
        ( Nothing, Nothing ) ->
            True

        ( Just space, Just known ) ->
            known.space == space

        _ ->
            False


{-| Why the page cannot write: the file's own reason when the console gave one,
else the general one when it says `read_only`.
-}
readOnlyOf : Meta -> Maybe String
readOnlyOf meta =
    case meta.file |> Maybe.andThen .reason of
        Just reason ->
            Just reason

        Nothing ->
            if meta.readOnly then
                Just readOnlyReason

            else
                Nothing


readOnlyReason : String
readOnlyReason =
    "the console has no write environment, or the file is missing, a symbolic link or not writable"


{-| A reset to the default: the key is removed from the file (the console
then reports the default again), for a leaf the file sets and that has a
default; a leaf that already shows its default only goes back to it.
-}
reset : String -> Model -> Model
reset path model =
    case leaf path model.sections of
        Nothing ->
            model

        Just item ->
            case ( item.default, defaultText item ) of
                ( Just fallback, Just text ) ->
                    if locked model then
                        model

                    else if item.source == FromFile && not (isNull fallback) then
                        { model
                            | edits = Dict.insert path { text = text, parsed = Ok fallback, segments = item.segments, remove = True } model.edits
                            , phase = Idle
                        }

                    else
                        setDraft path text model

                _ ->
                    model


updateForm : String -> (AddForm -> AddForm) -> Model -> Model
updateForm section change model =
    if locked model then
        model

    else
        { model
            | addForms =
                Dict.update section
                    (\old -> Just (change (Maybe.withDefault { name = "", values = Dict.empty } old)))
                    model.addForms
        }


{-| Stage the form of a section as a record to add, once it holds a name and
every leaf it asks for. The record is sent at preview, like any other edit.
-}
stageAdd : String -> Model -> Model
stageAdd section model =
    case ( addProblem model section, locked model ) of
        ( Nothing, False ) ->
            let
                form =
                    Dict.get section model.addForms |> Maybe.withDefault { name = "", values = Dict.empty }

                name =
                    if section == "sources" then
                        nextName model section

                    else
                        String.trim form.name

                values =
                    addFields section
                        |> List.filterMap
                            (\( leafName, kind ) ->
                                Dict.get leafName form.values
                                    |> Maybe.andThen (\raw -> parse kind raw |> Result.toMaybe)
                                    |> Maybe.map (Tuple.pair leafName)
                            )
            in
            { model
                | additions = model.additions ++ [ { section = section, name = name, path = [ section, name ], values = values } ]
                , addForms = Dict.remove section model.addForms
                , phase = Idle
            }

        _ ->
            model


{-| Stage the removal of a record. The edits of its leaves are dropped: they
would write into a record that is going away.
-}
stageRemove : String -> String -> Model -> Model
stageRemove section name model =
    if locked model || isRemoved model [ section, name ] then
        model

    else
        { model
            | removals = model.removals ++ [ { section = section, name = name, path = [ section, name ] } ]
            , edits =
                Dict.filter
                    (\_ draft ->
                        case draft.segments of
                            first :: second :: _ ->
                                not (first == section && second == name)

                            _ ->
                                True
                    )
                    model.edits
            , phase = Idle
        }


csrfMessage : String
csrfMessage =
    "The console refused the session's CSRF token: reopen the console's URL to start a new session."


describeError : String -> Api.Error -> String
describeError route err =
    case err of
        Api.Unauthorized ->
            "401 from " ++ route ++ ": the session expired."

        Api.NotFound ->
            "404 from " ++ route ++ ": the console does not serve it."

        Api.BadStatus code ->
            String.fromInt code ++ " from " ++ route

        Api.BadBody why ->
            "the answer of " ++ route ++ " did not decode: " ++ why

        Api.Network ->
            "the request to " ++ route ++ " did not reach the console."


refusalOf : Api.ConfigAnswer -> Refusal
refusalOf answer =
    let
        decoder =
            D.map2 (\message errors -> ( message, errors ))
                (D.field "error" D.string)
                (D.oneOf [ D.field "errors" (D.list D.string), D.succeed [] ])
    in
    case D.decodeString decoder answer.body of
        Ok ( message, errors ) ->
            { status = answer.status, message = message, errors = errors }

        Err _ ->
            { status = answer.status, message = String.trim answer.body, errors = [] }


planDecoder : D.Decoder Plan
planDecoder =
    D.map2 (\build paths -> build paths)
        (D.map6
            (\yaml diff errors warnings changed restart paths -> { yaml = yaml, diff = diff, errors = errors, warnings = warnings, changed = changed, changedPaths = paths, restart = restart })
            (D.field "yaml" D.string)
            (D.field "diff" D.string)
            (D.field "errors" (D.list D.string))
            (D.oneOf [ D.field "warnings" (D.list D.string), D.succeed [] ])
            (D.field "changed" (D.list D.string))
            (D.field "restart" (D.list D.string))
        )
        (D.oneOf [ D.field "changed_paths" (D.list (D.list D.string)), D.succeed [] ])


{-| The changed paths of a plan as the page shows them: the segments of each
`changed_paths` entry joined with a middle dot between segments, so a name that
holds a dot reads as one name; the dotted `changed` texts from a console that
sends no array.
-}
changedTexts : Plan -> List String
changedTexts plan =
    if List.isEmpty plan.changedPaths then
        plan.changed

    else
        List.map (String.join " › ") plan.changedPaths


{-| The restart scope in words. The page never says a change is live when a
process has to be restarted, and `none` says only that no running process
reads the changed fields.
-}
restartText : List String -> String
restartText scopes =
    case scopes of
        [] ->
            "The console named no restart scope."

        [ "none" ] ->
            "No restart needed: no running process reads the changed fields."

        _ ->
            "Restart needed: "
                ++ String.join " and "
                    (List.map
                        (\scope ->
                            case scope of
                                "console" ->
                                    "the console (mnemo web)"

                                "orchestrators" ->
                                    "the orchestrators"

                                other ->
                                    other
                        )
                        scopes
                    )
                ++ ". The new values are not live until then."
