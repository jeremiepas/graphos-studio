module Mnemo.Config exposing
    ( Context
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
    , Section
    , Shown(..)
    , Source(..)
    , applyBody
    , canApply
    , canPreview
    , currentText
    , defaultText
    , dirty
    , draftErrors
    , editCount
    , empty
    , isEnum
    , kindOf
    , leaf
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

The contract has no schema and no content hash, so the editor type of a leaf
comes from its value and default (and a short list of known enums), and a
concurrent edit of the file is caught by reading the configuration again just
before an apply and comparing it with the read the page started from.

-}

import Dict exposing (Dict)
import Json.Decode as D
import Json.Encode as E
import Mnemo.Api as Api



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


type alias Leaf =
    { path : String
    , shown : Shown
    , default : Maybe E.Value
    , source : Source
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
    D.keyValuePairs sectionBody
        |> D.map
            (\pairs ->
                List.map (\( name, leaves ) -> { name = name, leaves = leaves }) pairs
                    |> List.sortBy (\section -> sectionRank section.name)
            )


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
    D.map4 Leaf
        (D.field "path" D.string)
        (D.field "value" shownDecoder)
        (D.field "default" (D.nullable D.value))
        (D.field "source" sourceDecoder)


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
`editable` is false for a record whose name holds a dot: the console addresses
a leaf by a dotted path, so it cannot name such a record yet.
-}
type alias Record =
    { name : String
    , leaves : List ( String, Leaf )
    , editable : Bool
    }


{-| Group a section's leaves by record. A profile is a record whose `kind` key
exists, a delegate one whose `argv` exists, and a source or any other list
entry the numeric segment after the section name.
-}
records : Section -> List Record
records section =
    let
        prefix =
            section.name ++ "."

        keyed =
            List.map (\item -> ( stripPrefix prefix item.path, item )) section.leaves

        marker =
            case section.name of
                "profiles" ->
                    Just "kind"

                "delegates" ->
                    Just "argv"

                _ ->
                    Nothing

        names =
            case marker of
                Just word ->
                    keyed
                        |> List.filterMap
                            (\( key, _ ) ->
                                if String.endsWith ("." ++ word) key then
                                    Just (String.dropRight (String.length word + 1) key)

                                else
                                    Nothing
                            )
                        |> List.sortBy (\name -> negate (String.length name))

                Nothing ->
                    keyed
                        |> List.filterMap
                            (\( key, _ ) ->
                                case String.split "." key of
                                    first :: _ :: _ ->
                                        if String.all Char.isDigit first then
                                            Just first

                                        else
                                            Nothing

                                    _ ->
                                        Nothing
                            )
                        |> unique

        belongs key name =
            String.startsWith (name ++ ".") key

        recordOf key =
            names |> List.filter (belongs key) |> List.head |> Maybe.withDefault ""

        grouped =
            keyed
                |> List.foldl
                    (\( key, item ) acc ->
                        let
                            name =
                                recordOf key

                            rest =
                                if name == "" then
                                    key

                                else
                                    String.dropLeft (String.length name + 1) key
                        in
                        Dict.update name (\old -> Just (( rest, item ) :: Maybe.withDefault [] old)) acc
                    )
                    Dict.empty
    in
    Dict.toList grouped
        |> List.map
            (\( name, items ) ->
                { name = name
                , leaves = List.reverse items
                , editable = not (String.contains "." name)
                }
            )
        |> List.sortBy (\record -> ( boolRank (record.name == ""), record.name ))


boolRank : Bool -> Int
boolRank flag =
    if flag then
        1

    else
        0


stripPrefix : String -> String -> String
stripPrefix prefix text =
    if String.startsWith prefix text then
        String.dropLeft (String.length prefix) text

    else
        text


unique : List String -> List String
unique items =
    List.foldr
        (\item acc ->
            if List.member item acc then
                acc

            else
                item :: acc
        )
        []
        items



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

            else if item.path == "trace.mode" then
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
cannot be sent.
-}
type alias Draft =
    { text : String
    , parsed : Result String E.Value
    }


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
    | Rechecking Plan
    | Applying Plan
    | Applied Plan (Maybe String)
    | Conflict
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
messages, the changed paths and the restart scope (`none`, `console`,
`orchestrators`).
-}
type alias Plan =
    { yaml : String
    , diff : String
    , errors : List String
    , warnings : List String
    , changed : List String
    , restart : List String
    }


{-| What the person asked to do while the form is dirty, waiting for the answer
of the guard.
-}
type Pending
    = LeaveTo String
    | SwitchSpace String


type alias Model =
    { load : Load
    , sections : List Section
    , baseline : String
    , edits : Dict String Draft
    , search : String
    , phase : Phase
    , readOnly : Maybe String
    , leaving : Maybe Pending
    }


empty : Model
empty =
    { load = NotRead
    , sections = []
    , baseline = ""
    , edits = Dict.empty
    , search = ""
    , phase = Idle
    , readOnly = Nothing
    , leaving = Nothing
    }


editCount : Model -> Int
editCount model =
    Dict.size model.edits


dirty : Model -> Bool
dirty model =
    not (Dict.isEmpty model.edits)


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


proposal : Model -> List ( String, E.Value )
proposal model =
    Dict.toList model.edits
        |> List.filterMap
            (\( path, draft ) ->
                case draft.parsed of
                    Ok value ->
                        Just ( path, value )

                    Err _ ->
                        Nothing
            )


{-| The body of `POST /api/config/preview`: the edited leaves by dotted path.
-}
previewBody : Model -> E.Value
previewBody model =
    E.object [ ( "fields", E.object (proposal model) ) ]


{-| The body of `POST /api/config/apply`: the same leaves and who applies them.
-}
applyBody : String -> Model -> E.Value
applyBody by model =
    E.object
        [ ( "fields", E.object (proposal model) )
        , ( "by", E.string (String.trim by) )
        ]


{-| What the page sends next, for the page to turn into a request.
-}
type Effect
    = NoEffect
    | Fetch
    | Recheck
    | Send String E.Value


type alias Context =
    { csrf : Maybe String
    , by : String
    }


type Msg
    = Edit String String
    | ToggleSpace String Bool
    | Reset String
    | Search String
    | PressPreview
    | PressApply
    | Reload
    | KeepEditing
    | DiscardEdits
    | GotView (Result Api.Error E.Value)
    | GotPreview (Result Api.Error Api.ConfigAnswer)
    | GotRecheck (Result Api.Error E.Value)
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
                            Dict.insert path { text = raw, parsed = parse (kindOf item) raw } model.edits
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
            case leaf path model.sections of
                Just item ->
                    case defaultText item of
                        Just text ->
                            ( setDraft path text model, NoEffect )

                        Nothing ->
                            ( model, NoEffect )

                Nothing ->
                    ( model, NoEffect )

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
                        ( { model | phase = Rechecking plan }, Recheck )

                    else
                        ( model, NoEffect )

                _ ->
                    ( model, NoEffect )

        Reload ->
            ( { model | load = Loading, edits = Dict.empty, phase = Idle, leaving = Nothing }
            , Fetch
            )

        KeepEditing ->
            ( { model | leaving = Nothing }, NoEffect )

        DiscardEdits ->
            ( { model | edits = Dict.empty, phase = Idle, leaving = Nothing }, NoEffect )

        GotView (Ok value) ->
            case D.decodeValue viewDecoder value of
                Ok sections ->
                    ( { model
                        | load = Loaded
                        , sections = sections
                        , baseline = E.encode 0 value
                        , edits = Dict.empty
                        , phase = Idle
                      }
                    , NoEffect
                    )

                Err why ->
                    ( { model | load = LoadFailed ("the configuration did not decode: " ++ D.errorToString why) }, NoEffect )

        GotView (Err Api.NotFound) ->
            ( { model | load = NotServed }, NoEffect )

        GotView (Err err) ->
            ( { model | load = LoadFailed (describeError "/api/config" err) }, NoEffect )

        GotPreview result ->
            case model.phase of
                Previewing ->
                    ( receivePreview result model, NoEffect )

                _ ->
                    ( model, NoEffect )

        GotRecheck result ->
            case model.phase of
                Rechecking plan ->
                    case result of
                        Ok value ->
                            if E.encode 0 value == model.baseline then
                                ( { model | phase = Applying plan }
                                , Send "apply" (applyBody context.by model)
                                )

                            else
                                ( { model | phase = Conflict }, NoEffect )

                        Err Api.NotFound ->
                            ( { model | load = NotServed, phase = Idle }, NoEffect )

                        Err err ->
                            ( { model | phase = Failed (describeError "/api/config" err) }, NoEffect )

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
            case answer.status of
                200 ->
                    case D.decodeString planDecoder answer.body of
                        Ok plan ->
                            { model | phase = Previewed plan }

                        Err why ->
                            { model | phase = Failed ("the preview did not decode: " ++ D.errorToString why) }

                404 ->
                    { model | load = NotServed, phase = Idle }

                403 ->
                    { model | phase = Failed csrfMessage }

                _ ->
                    { model | phase = Refused (refusalOf answer) }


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

                404 ->
                    { model | load = NotServed, phase = Idle }

                403 ->
                    { model | phase = Failed csrfMessage }

                503 ->
                    let
                        refusal =
                            refusalOf answer
                    in
                    if String.startsWith "the configuration was written" refusal.message then
                        -- The file changed; only the audit record failed. Say so, never retry.
                        { model | phase = Applied plan (Just refusal.message) }

                    else
                        { model | phase = Idle, readOnly = Just refusal.message }

                _ ->
                    { model | phase = Refused (refusalOf answer) }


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
    D.map6 Plan
        (D.field "yaml" D.string)
        (D.field "diff" D.string)
        (D.field "errors" (D.list D.string))
        (D.oneOf [ D.field "warnings" (D.list D.string), D.succeed [] ])
        (D.field "changed" (D.list D.string))
        (D.field "restart" (D.list D.string))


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
