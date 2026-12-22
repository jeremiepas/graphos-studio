module Mnemo.ConfigView exposing (view)

{-| The Configuration page (`mnemo-config-editor`): the console's global
configuration as sections of leaves, each with its editor, its default and where
the value comes from, then Preview and Apply. Everything it shows is what the
console answered; it never says a change is live while a restart is needed.
-}

import Dict
import Html exposing (Html, div, li, pre, span, text, ul)
import Html.Attributes as A
import Json.Encode as E
import Mnemo.Config as Config exposing (Kind(..), Leaf, Load(..), Phase(..), Plan, Record, Section, Shown(..), Source(..))
import Mnemo.Decode as Decode
import Mnemo.Spaces as Spaces
import Mnemo.State exposing (Model, Msg(..))
import Mnemo.TraceHealthView as TraceHealthView
import Studio.DesignSystem.Components as UI


view : Model -> Html Msg
view model =
    div [ A.class "mnemo-detail", A.id "config-page" ]
        [ case model.session of
            Nothing ->
                UI.emptyState "No session."

            Just session ->
                div []
                    [ viewScope model session
                    , viewLoaded model
                    ]
        ]


{-| The scope switch (`mnemo-space-config`): the console's global file, or the
file of one served space. The choice is kept in memory for the session.
-}
viewScope : Model -> Decode.Session -> Html Msg
viewScope model session =
    let
        served =
            Spaces.entries session model.spaces
                |> List.filter .served
                |> List.map .space

        options =
            ( "", "Console (global)" ) :: List.map (\name -> ( name, name )) served
    in
    div [ A.class "mnemo-config-scope", A.id "config-scope" ]
        [ span [ A.class "muted" ] [ text "Edit the configuration of" ]
        , UI.selectInput
            { value = Maybe.withDefault "" model.config.scope
            , options = options
            , onSelect =
                \value ->
                    ConfigMsg
                        (Config.SelectScope
                            (if String.isEmpty value then
                                Nothing

                             else
                                Just value
                            )
                        )
            }
        , viewFile model.config
        ]


{-| The file the selected space's configuration comes from: its path, whether
it is the console's own file, its last modified time and, when it cannot be
edited, why.
-}
viewFile : Config.Model -> Html Msg
viewFile config =
    case config.file of
        Nothing ->
            text ""

        Just file ->
            div [ A.class "mnemo-config-file", A.id "config-file" ]
                (List.filterMap identity
                    [ Just
                        (div [ A.id "config-file-path" ]
                            [ text
                                ("File of "
                                    ++ file.space
                                    ++ ": "
                                    ++ Maybe.withDefault "none" file.path
                                )
                            ]
                        )
                    , Maybe.map (\modified -> div [ A.class "muted", A.id "config-file-modified" ] [ text ("Last modified " ++ modified) ]) file.modified
                    , if file.own then
                        Just
                            (div [ A.class "mnemo-notice", A.id "config-file-own" ]
                                [ span [] [ text "This is the console's own file: its machine-wide sections are edited in the global view." ]
                                , UI.btn { label = "Open the global view", enabled = True, onPress = ConfigMsg (Config.SelectScope Nothing) }
                                ]
                            )

                      else
                        Nothing
                    ]
                )


viewLoaded : Model -> Html Msg
viewLoaded model =
    let
        config =
            model.config
    in
    case config.load of
        NotRead ->
            UI.emptyState "Loading the configuration…"

        Loading ->
            if List.isEmpty config.sections then
                UI.emptyState "Loading the configuration…"

            else
                viewEditor model

        NotServed ->
            div [ A.id "config-not-served" ]
                [ UI.emptyState "This console does not offer configuration editing: it answered 404 to GET /api/config." ]

        LoadFailed why ->
            div [ A.class "mnemo-config" ]
                [ div [ A.class "mnemo-notice mnemo-notice-error", A.id "config-load-failed" ]
                    [ span [] [ text why ]
                    , UI.btn { label = "Retry", enabled = True, onPress = ConfigMsg Config.Reload }
                    ]
                , if List.isEmpty config.sections then
                    text ""

                  else
                    viewEditor model
                ]

        Loaded ->
            viewEditor model


viewEditor : Model -> Html Msg
viewEditor model =
    let
        config =
            model.config

        searching =
            not (String.isEmpty (String.trim config.search))

        -- A section of records stays when it is empty: its Add form is how the
        -- first record is made.
        noFile =
            List.isEmpty config.sections && config.file /= Nothing

        sections =
            List.map (Config.visible config) config.sections
                |> List.filter (\section -> not (List.isEmpty section.leaves) || (Config.isRecordSection section.name && not searching))
    in
    div [ A.class "mnemo-config" ]
        ([ viewBar model
         , viewReadOnly config
         , viewGuard config
         ]
            ++ (if noFile then
                    []

                else if List.isEmpty sections then
                    [ UI.emptyState "No setting matches the search." ]

                else
                    List.map (viewSection model) sections
               )
            ++ (if noFile then
                    []

                else
                    [ viewActions model, viewPhase model ]
               )
        )


viewBar : Model -> Html Msg
viewBar model =
    div [ A.class "mnemo-config-bar" ]
        [ div [ A.class "mnemo-group-title" ] [ text "Configuration" ]
        , UI.textInput
            { value = model.config.search
            , placeholder = "Search a setting"
            , onInput = \value -> ConfigMsg (Config.Search value)
            }
        , UI.btn { label = "Reload from the file", enabled = True, onPress = ConfigMsg Config.Reload }
        , span [ A.class "muted", A.id "config-dirty" ]
            [ text
                (if Config.dirty model.config then
                    String.fromInt (Config.editCount model.config) ++ " unsaved change(s)"

                 else
                    "No unsaved change"
                )
            ]
        ]


viewReadOnly : Config.Model -> Html Msg
viewReadOnly config =
    case config.readOnly of
        Nothing ->
            text ""

        Just reason ->
            div [ A.class "mnemo-notice", A.id "config-read-only" ]
                [ span []
                    [ text
                        (if config.file == Nothing then
                            "Read-only: the console cannot write its configuration (" ++ reason ++ "). Values are shown; Apply is disabled."

                         else
                            "Read-only: " ++ reason ++ ". Values are shown; Apply is disabled."
                        )
                    ]
                ]


{-| The unsaved-change guard: leaving the view or selecting a space with a dirty
form asks first.
-}
viewGuard : Config.Model -> Html Msg
viewGuard config =
    case config.leaving of
        Nothing ->
            text ""

        Just _ ->
            div [ A.class "mnemo-notice", A.id "config-guard" ]
                [ span [] [ text "You have unsaved configuration changes. Leave and discard them?" ]
                , UI.btn { label = "Keep editing", enabled = True, onPress = ConfigMsg Config.KeepEditing }
                , UI.btnDanger { label = "Discard and leave", enabled = True, onPress = ConfigMsg Config.DiscardEdits }
                ]



-- SECTIONS


viewSection : Model -> Section -> Html Msg
viewSection model section =
    div [ A.class "mnemo-config-section", A.id ("config-section-" ++ section.name) ]
        [ if section.name == "trace" then
            div [ A.class "mnemo-config-section", A.id "trace-health" ] [ TraceHealthView.view model.traceHealth ]

          else
            text ""
        , UI.panel section.name
            (sectionHint model section
                ++ List.map (viewRecord model section) (Config.records section)
                ++ viewStaged model section
                ++ (if Config.isRecordSection section.name then
                        [ viewAddForm model section ]

                    else
                        []
                   )
            )
        ]


{-| Profiles and delegates run under the global `concurrency` cap, so the cap
is shown above them: the slots of a record are only part of the three-way
limit.
-}
sectionHint : Model -> Section -> List (Html Msg)
sectionHint model section =
    if section.name == "profiles" || section.name == "delegates" then
        case Config.leaf "concurrency" model.config.sections of
            Just cap ->
                [ div [ A.class "mnemo-run-meta", A.id ("config-concurrency-" ++ section.name) ]
                    [ text
                        ("Runs at once: concurrency "
                            ++ Config.currentText model.config cap
                            ++ ". The slots of a "
                            ++ String.dropRight 1 section.name
                            ++ " cap its own attempts under that."
                        )
                    ]
                ]

            Nothing ->
                []

    else
        []


viewRecord : Model -> Section -> Record -> Html Msg
viewRecord model section record =
    let
        removed =
            Config.isRemoved model.config record.path

        rows =
            List.map (\( key, item ) -> viewLeaf model (not removed) key item) record.leaves
    in
    if record.name == "" then
        div [] rows

    else
        div
            [ A.class
                ("mnemo-config-record"
                    ++ (if removed then
                            " mnemo-config-removed"

                        else
                            ""
                       )
                )
            , A.id ("config-record-" ++ section.name ++ "-" ++ record.name)
            ]
            (div [ A.class "mnemo-run-head" ]
                [ span [ A.class "mnemo-run-title" ] [ text (recordTitle section record) ]
                , slotsBadge model record
                , viewRemove model section record removed
                ]
                :: (if removed then
                        [ div [ A.class "mnemo-run-meta", A.id ("config-removed-" ++ section.name ++ "-" ++ record.name) ]
                            [ text "Removal staged: this record is deleted from the file when the change is applied." ]
                        ]

                    else
                        []
                   )
                ++ rows
            )


recordTitle : Section -> Record -> String
recordTitle section record =
    if section.name == "sources" then
        "source " ++ record.name

    else
        record.name


viewRemove : Model -> Section -> Record -> Bool -> Html Msg
viewRemove model section record removed =
    div [ A.id ("config-remove-" ++ section.name ++ "-" ++ record.name) ]
        [ if removed then
            UI.btn
                { label = "Undo removal"
                , enabled = not (Config.locked model.config)
                , onPress = ConfigMsg (Config.UndoRemove section.name record.name)
                }

          else
            UI.btnDanger
                { label = "Remove"
                , enabled = not (Config.locked model.config)
                , onPress = ConfigMsg (Config.StageRemove section.name record.name)
                }
        ]


{-| The records staged for this section: those to add, each with its leaves
and a way to take it back.
-}
viewStaged : Model -> Section -> List (Html Msg)
viewStaged model section =
    model.config.additions
        |> List.indexedMap Tuple.pair
        |> List.filter (\( _, addition ) -> addition.section == section.name)
        |> List.map
            (\( index, addition ) ->
                div [ A.class "mnemo-config-record mnemo-config-added", A.id ("config-added-" ++ section.name ++ "-" ++ addition.name) ]
                    [ div [ A.class "mnemo-run-head" ]
                        [ span [ A.class "mnemo-run-title" ] [ text ("New " ++ String.dropRight 1 section.name ++ " " ++ addition.name) ]
                        , UI.btn
                            { label = "Cancel"
                            , enabled = not (Config.locked model.config)
                            , onPress = ConfigMsg (Config.CancelAdd index)
                            }
                        ]
                    , div [ A.class "mnemo-run-meta" ]
                        [ text (String.join ", " (List.map (\( key, value ) -> key ++ ": " ++ E.encode 0 value) addition.values)) ]
                    ]
            )


{-| The "Add" form of a record section: the record's name (a source has none: it
takes the next index) and the leaves the console asks for. Staging it adds the
record to the next preview; nothing is written before Apply.
-}
viewAddForm : Model -> Section -> Html Msg
viewAddForm model section =
    let
        config =
            model.config

        form =
            Dict.get section.name config.addForms |> Maybe.withDefault { name = "", values = Dict.empty }

        problem =
            Config.addProblem config section.name

        locked =
            Config.locked config

        noun =
            String.dropRight 1 section.name
    in
    div [ A.class "mnemo-config-add", A.id ("config-add-" ++ section.name) ]
        (div [ A.class "mnemo-run-title" ] [ text ("Add a " ++ noun) ]
            :: (if section.name == "sources" then
                    []

                else
                    [ UI.textInput
                        { value = form.name
                        , placeholder = noun ++ " name"
                        , onInput = \value -> ConfigMsg (Config.AddName section.name value)
                        }
                    ]
               )
            ++ List.map
                (\( leafName, kind ) ->
                    let
                        current =
                            Dict.get leafName form.values |> Maybe.withDefault ""

                        send value =
                            ConfigMsg (Config.AddField section.name leafName value)
                    in
                    div [ A.class "mnemo-config-leaf", A.id ("config-add-" ++ section.name ++ "-" ++ leafName) ]
                        [ div [ A.class "mnemo-config-key" ] [ text leafName ]
                        , case kind of
                            Lines ->
                                UI.textArea { value = current, placeholder = "one per line", rows = 2, onInput = send }

                            _ ->
                                UI.textInput { value = current, placeholder = leafName, onInput = send }
                        ]
                )
                (Config.addFields section.name)
            ++ [ div [ A.class "mnemo-config-meta" ]
                    [ UI.btn
                        { label = "Add " ++ noun
                        , enabled = problem == Nothing && not locked
                        , onPress = ConfigMsg (Config.StageAdd section.name)
                        }
                    , span [ A.class "muted", A.id ("config-add-problem-" ++ section.name) ]
                        [ text (Maybe.withDefault "" problem) ]
                    ]
               ]
        )


slotsBadge : Model -> Record -> Html Msg
slotsBadge model record =
    case List.filter (\( key, _ ) -> key == "slots") record.leaves of
        ( _, item ) :: _ ->
            UI.badge "accent" ("slots " ++ Config.currentText model.config item)

        [] ->
            text ""



-- LEAVES


viewLeaf : Model -> Bool -> String -> Leaf -> Html Msg
viewLeaf model recordEditable key item =
    let
        config =
            model.config

        kind =
            Config.kindOf item

        changed =
            Config.currentText config item /= Config.originalText item

        editable =
            recordEditable && not (Config.locked config)

        error =
            List.filter (\( path, _ ) -> path == item.path) (Config.draftErrors config)
                |> List.head
                |> Maybe.map Tuple.second

        current =
            Config.currentText config item
    in
    div
        [ A.class
            ("mnemo-config-leaf"
                ++ (if changed then
                        " mnemo-config-changed"

                    else
                        ""
                   )
            )
        , A.id ("config-leaf-" ++ item.path)
        ]
        [ div []
            [ div [ A.class "mnemo-config-key" ] [ text (leafLabel key item) ]
            , div [ A.class "mnemo-config-meta" ] (sourceBadges item)
            ]
        , div []
            (editor model editable kind item current
                :: div [ A.class "mnemo-config-meta" ] (defaultLine config editable item current)
                :: (case error of
                        Just why ->
                            [ div [ A.class "mnemo-config-error", A.id ("config-error-" ++ item.path) ] [ text why ] ]

                        Nothing ->
                            []
                   )
            )
        ]


leafLabel : String -> Leaf -> String
leafLabel key item =
    if key == "" then
        item.path

    else
        key


sourceBadges : Leaf -> List (Html Msg)
sourceBadges item =
    (case item.source of
        FromFile ->
            UI.badge "accent" "file"

        FromDefault ->
            UI.badge "muted" "default"
    )
        :: (case item.shown of
                Credential credential ->
                    [ UI.badge
                        (if credential.status == "configured" then
                            "success"

                         else
                            "danger"
                        )
                        credential.status
                    ]

                Plain _ ->
                    []
           )


defaultLine : Config.Model -> Bool -> Leaf -> String -> List (Html Msg)
defaultLine _ editable item current =
    case Config.defaultText item of
        Just fallback ->
            span [] [ text ("default: " ++ displayDefault fallback) ]
                :: (if editable && current /= fallback then
                        [ UI.btn { label = "Reset to default", enabled = True, onPress = ConfigMsg (Config.Reset item.path) } ]

                    else
                        []
                   )

        Nothing ->
            [ span [] [ text "no default" ] ]


displayDefault : String -> String
displayDefault value =
    if String.isEmpty value then
        "(empty)"

    else
        String.replace "\n" ", " value


editor : Model -> Bool -> Kind -> Leaf -> String -> Html Msg
editor model editable kind item current =
    let
        send value =
            ConfigMsg (Config.Edit item.path value)
    in
    if not editable then
        span [ A.class "mnemo-config-value" ] [ text (readOnlyText current) ]

    else
        case kind of
            Text ->
                UI.textInput { value = current, placeholder = placeholder item, onInput = send }

            Number ->
                UI.textInput { value = current, placeholder = placeholder item, onInput = send }

            CredentialName ->
                UI.textInput { value = current, placeholder = "credentials entry name", onInput = send }

            Flag ->
                UI.selectInput
                    { value = current
                    , options = [ ( "true", "true" ), ( "false", "false" ) ]
                    , onSelect = send
                    }

            Choice options ->
                UI.selectInput
                    { value = current
                    , options = List.map (\option -> ( option, option )) options
                    , onSelect = send
                    }

            Lines ->
                UI.textArea
                    { value = current
                    , placeholder = "one per line"
                    , rows = Basics.max 2 (List.length (String.lines current) + 1)
                    , onInput = send
                    }

            RawJson ->
                UI.textArea
                    { value = current
                    , placeholder = "JSON"
                    , rows = Basics.max 2 (List.length (String.lines current) + 1)
                    , onInput = send
                    }

            Spaces ->
                spacesEditor model item current


readOnlyText : String -> String
readOnlyText current =
    if String.isEmpty current then
        "(empty)"

    else
        current


placeholder : Leaf -> String
placeholder item =
    Config.defaultText item |> Maybe.withDefault ""


{-| `console.spaces` is chosen from the spaces the memory graph holds
(`GET /api/spaces`): a served space is checked, any other is offered with the
"add to console.spaces" action. A space the file names but the graph does not
hold stays listed so it can be unchecked.
-}
spacesEditor : Model -> Leaf -> String -> Html Msg
spacesEditor model item current =
    let
        held =
            Config.spacesOf current

        original =
            Config.spacesOf (Config.originalText item)

        known =
            case model.session of
                Just session ->
                    Spaces.entries session model.spaces |> List.map .space

                Nothing ->
                    []

        names =
            List.foldl
                (\name acc ->
                    if List.member name acc then
                        acc

                    else
                        acc ++ [ name ]
                )
                []
                (original ++ known ++ held)
    in
    div [ A.id "config-spaces" ]
        (List.map
            (\name ->
                let
                    checked =
                        List.member name held

                    label =
                        if checked || List.member name original then
                            name

                        else
                            "add " ++ name ++ " to console.spaces"
                in
                UI.checkbox
                    { label = label
                    , checked = checked
                    , onToggle = \on -> ConfigMsg (Config.ToggleSpace name on)
                    }
            )
            names
        )



-- PREVIEW AND APPLY


viewActions : Model -> Html Msg
viewActions model =
    let
        config =
            model.config
    in
    div [ A.class "mnemo-config-actions", A.id "config-actions" ]
        [ UI.textInput
            { value = model.by
            , placeholder = "your name"
            , onInput = SetHeartbeatsBy
            }
        , UI.btn
            { label = "Preview"
            , enabled = Config.canPreview config
            , onPress = ConfigMsg Config.PressPreview
            }
        , UI.btnPrimary
            { label = "Apply"
            , enabled = Config.canApply model.by config
            , onPress = ConfigMsg Config.PressApply
            }
        , UI.btn
            { label = "Discard edits"
            , enabled = Config.dirty config && not (Config.locked config)
            , onPress = ConfigMsg Config.DiscardEdits
            }
        ]


viewPhase : Model -> Html Msg
viewPhase model =
    let
        config =
            model.config
    in
    case config.phase of
        Idle ->
            case Config.draftErrors config of
                [] ->
                    text ""

                problems ->
                    div [ A.class "mnemo-notice mnemo-notice-error", A.id "config-draft-errors" ]
                        [ span [] [ text (String.fromInt (List.length problems) ++ " field(s) cannot be sent yet; fix them to preview.") ] ]

        Previewing ->
            div [ A.class "mnemo-run-meta", A.id "config-previewing" ] [ text "Asking the console to preview…" ]

        Previewed plan ->
            viewPlan model "Preview" plan

        Applying _ ->
            div [ A.class "mnemo-run-meta", A.id "config-applying" ] [ text "Applying…" ]

        Applied plan audit ->
            div [ A.id "config-applied" ]
                ((div [ A.class "mnemo-notice" ]
                    [ span [] [ text "Applied. The page still shows the values it read; reload to see the file as it is now." ]
                    , UI.btn { label = "Reload from the file", enabled = True, onPress = ConfigMsg Config.Reload }
                    ]
                    :: (case audit of
                            Just why ->
                                [ div [ A.class "mnemo-notice mnemo-notice-error", A.id "config-audit-warning" ] [ text why ] ]

                            Nothing ->
                                []
                       )
                 )
                    ++ [ viewPlan model "Applied" plan ]
                )

        Conflict ->
            div [ A.class "mnemo-notice mnemo-notice-error", A.id "config-conflict" ]
                [ span [] [ text "The file changed since you loaded it. Nothing was written: reload to see the current values, then redo your edits." ]
                , UI.btnDanger { label = "Reload and discard my edits", enabled = True, onPress = ConfigMsg Config.Reload }
                ]

        NotInPlace why ->
            div [ A.class "mnemo-notice mnemo-notice-error", A.id "config-not-in-place" ]
                [ div []
                    [ span [] [ text "This edit can't be placed without rewriting the file, so the console did not write anything and Apply is not offered. Edit the file by hand for this change." ]
                    , div [ A.class "mnemo-run-meta" ] [ text why ]
                    ]
                ]

        Refused refusal ->
            div [ A.class "mnemo-notice mnemo-notice-error", A.id "config-refused" ]
                [ div []
                    [ span [] [ text (String.fromInt refusal.status ++ ": " ++ refusal.message) ]
                    , if List.isEmpty refusal.errors then
                        text ""

                      else
                        ul [] (List.map (\problem -> li [] [ text problem ]) refusal.errors)
                    ]
                ]

        Failed why ->
            div [ A.class "mnemo-notice mnemo-notice-error", A.id "config-failed" ] [ span [] [ text why ] ]


viewPlan : Model -> String -> Plan -> Html Msg
viewPlan model title plan =
    div [ A.id "config-plan" ]
        [ UI.panel title
            ([ div [ A.class "mnemo-run-meta", A.id "config-changed" ]
                [ text ("Changed: " ++ String.join ", " (Config.changedTexts plan)) ]
             , div [ A.class "mnemo-orchestrator-reason", A.id "config-restart" ]
                [ text (Config.restartText plan.restart) ]
             ]
                ++ (if List.isEmpty plan.errors then
                        []

                    else
                        [ div [ A.class "mnemo-notice mnemo-notice-error", A.id "config-errors" ]
                            [ ul [] (List.map (\problem -> li [] [ text problem ]) plan.errors) ]
                        , div [ A.class "mnemo-run-meta" ] [ text "An invalid change cannot be applied: Apply is disabled." ]
                        ]
                   )
                ++ List.map (\warning -> div [ A.class "mnemo-notice" ] [ text warning ]) plan.warnings
                ++ [ div [ A.class "mnemo-run-meta" ]
                        [ text "Only the changed lines are edited: the comments and layout of the rest of the file are kept, and a timestamped backup is written first. Replacing a whole list (argv, projects, spaces) rewrites its lines, so a comment between its items is dropped." ]
                   , pre [ A.class "mnemo-config-diff", A.id "config-diff" ] [ text plan.diff ]
                   ]
                ++ (if String.isEmpty (String.trim model.by) && List.isEmpty plan.errors && title == "Preview" then
                        [ div [ A.class "mnemo-run-meta" ] [ text "Type your name to apply." ] ]

                    else
                        []
                   )
            )
        ]
