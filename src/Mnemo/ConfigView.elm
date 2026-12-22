module Mnemo.ConfigView exposing (view)

{-| The Configuration page (`mnemo-config-editor`): the console's global
configuration as sections of leaves, each with its editor, its default and where
the value comes from, then Preview and Apply. Everything it shows is what the
console answered; it never says a change is live while a restart is needed.
-}

import Html exposing (Html, div, li, pre, span, text, ul)
import Html.Attributes as A
import Mnemo.Config as Config exposing (Kind(..), Leaf, Load(..), Phase(..), Plan, Record, Section, Shown(..), Source(..))
import Mnemo.Spaces as Spaces
import Mnemo.State exposing (Model, Msg(..))
import Studio.DesignSystem.Components as UI


view : Model -> Html Msg
view model =
    div [ A.class "mnemo-detail", A.id "config-page" ]
        [ case model.session of
            Nothing ->
                UI.emptyState "No session."

            Just _ ->
                viewLoaded model
        ]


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

        sections =
            List.map (Config.visible config) config.sections
                |> List.filter (\section -> not (List.isEmpty section.leaves))
    in
    div [ A.class "mnemo-config" ]
        ([ viewBar model
         , viewReadOnly config
         , viewGuard config
         ]
            ++ (if List.isEmpty sections then
                    [ UI.emptyState "No setting matches the search." ]

                else
                    List.map (viewSection model) sections
               )
            ++ [ viewActions model, viewPhase model ]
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
                [ span [] [ text ("Read-only: the console cannot write its configuration (" ++ reason ++ "). Values are shown; Apply is disabled.") ] ]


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
        [ UI.panel section.name
            (sectionHint model section
                ++ List.map (viewRecord model section) (Config.records section)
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
        rows =
            List.map (\( key, item ) -> viewLeaf model record.editable key item) record.leaves
    in
    if record.name == "" then
        div [] rows

    else
        div [ A.class "mnemo-config-record", A.id ("config-record-" ++ section.name ++ "-" ++ record.name) ]
            (div [ A.class "mnemo-run-head" ]
                [ span [ A.class "mnemo-run-title" ] [ text record.name ]
                , slotsBadge model record
                ]
                :: (if record.editable then
                        []

                    else
                        [ div [ A.class "mnemo-run-meta" ]
                            [ text "The name holds a dot, which the console cannot address yet: shown read-only." ]
                        ]
                   )
                ++ rows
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

        Rechecking _ ->
            div [ A.class "mnemo-run-meta", A.id "config-applying" ] [ text "Checking the file has not changed…" ]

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
                [ span [] [ text "The configuration file changed since this page read it. Nothing was written: reload to see the current values, then redo your edits." ]
                , UI.btnDanger { label = "Reload and discard my edits", enabled = True, onPress = ConfigMsg Config.Reload }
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
                [ text ("Changed: " ++ String.join ", " plan.changed) ]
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
                        [ text "The console rewrites the file from its parsed form: comments and layout are not kept, and a timestamped backup is written first." ]
                   , pre [ A.class "mnemo-config-diff", A.id "config-diff" ] [ text plan.diff ]
                   ]
                ++ (if String.isEmpty (String.trim model.by) && List.isEmpty plan.errors && title == "Preview" then
                        [ div [ A.class "mnemo-run-meta" ] [ text "Type your name to apply." ] ]

                    else
                        []
                   )
            )
        ]
