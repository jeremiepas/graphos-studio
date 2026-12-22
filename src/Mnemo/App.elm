module Mnemo.App exposing
    ( Model
    , init
    , initialModel
    , subscriptions
    , update
    , view
    )

{-| The Mnemo page: the console's spaces on the left, the workflows and their
runs with status and token use, and the read-only graph of the selected run.
The session holds the selected space; the only write is its selection.
-}

import Html exposing (Html, div, span, text)
import Html.Attributes as A
import Json.Decode as D
import Mnemo.ApprovalsView as ApprovalsView
import Mnemo.BacklogView as BacklogView
import Mnemo.ConfigView as ConfigView
import Mnemo.Decode as Decode
import Mnemo.Deliveries as Deliveries
import Mnemo.GraphView exposing (viewDetail)
import Mnemo.Heartbeats as Heartbeats
import Mnemo.Orchestrator as Orchestrator
import Mnemo.Parts exposing (viewNotice)
import Mnemo.RunList exposing (viewDeliveryDetail, viewRuns)
import Mnemo.SpaceChat as SpaceChat
import Mnemo.Spaces as Spaces
import Mnemo.State as State exposing (Msg(..), Notice)
import Studio.DesignSystem.Components as UI
import Studio.DesignSystem.Tokens as Tokens



-- STATE
--
-- The model, the messages and the update live in `Mnemo.State`, so the view
-- modules (`Mnemo.RunList`, `Mnemo.GraphView`) and this one can share them
-- without an import cycle. They are named here for the entry point and the tests.


type alias Model =
    State.Model


init : D.Value -> ( Model, Cmd Msg )
init =
    State.init


initialModel : Model
initialModel =
    State.initialModel


update : Msg -> Model -> ( Model, Cmd Msg )
update =
    State.update


subscriptions : Model -> Sub Msg
subscriptions =
    State.subscriptions



-- VIEW


view : Model -> Html Msg
view model =
    div [ A.class "mnemo-shell" ]
        [ Html.node "style" [] [ text (Tokens.stylesheet model.theme) ]
        , viewHeader model
        , div [ A.class "mnemo-main" ]
            (viewColumns model
                ++ [ if model.listView == "deliveries" then
                        viewDeliveryDetail model

                     else if model.listView == "config" then
                        ConfigView.view model

                     else if model.listView == "backlog" then
                        BacklogView.view model

                     else if model.listView == "approvals" then
                        ApprovalsView.view model

                     else
                        viewDetail model
                   ]
                ++ viewSpaceChat model
            )
        ]


{-| The chat drawer, on every page of the Mnemo view while it is open.
-}
viewSpaceChat : Model -> List (Html Msg)
viewSpaceChat model =
    if model.spaceChat.open then
        [ Html.map SpaceChatMsg
            (SpaceChat.view
                { space = Maybe.map .space model.session
                , signedIn = model.session /= Nothing && not model.sessionExpired
                }
                model.spaceChat
            )
        ]

    else
        []


{-| The spaces and runs columns, hidden while a run is selected (focus mode):
the graph, the proposal and the thread then take the page, and closing the run
brings the columns back.
-}
viewColumns : Model -> List (Html Msg)
viewColumns model =
    if focusMode model then
        []

    else
        [ viewSpaces model, viewRuns model ]


focusMode : Model -> Bool
focusMode model =
    model.selectedRun /= Nothing && model.listView == "runs"


viewHeader : Model -> Html Msg
viewHeader model =
    div [ A.class "mnemo-header" ]
        ([ span [ A.class "mnemo-title" ] [ text "Mnemo" ]
         , span [ A.class "muted" ]
            [ text
                (case model.session of
                    Just session ->
                        "space " ++ session.space

                    Nothing ->
                        "no session"
                )
            ]
         ]
            ++ (case model.session of
                    Just _ ->
                        [ span [ A.class "muted", A.id "orchestrator-state" ]
                            [ text (" · " ++ Orchestrator.stateText model.orchestrator) ]
                        ]

                    Nothing ->
                        []
               )
            ++ (case Maybe.andThen (\session -> Decode.apiVersionMismatch session.apiVersion) model.session of
                    Just line ->
                        [ span [ A.class "muted", A.id "api-version-mismatch" ]
                            [ text (" · " ++ line) ]
                        ]

                    Nothing ->
                        []
               )
            ++ (case Heartbeats.summary model.heartbeats.state of
                    Just line ->
                        [ span [ A.class "muted", A.id "heartbeats-summary" ]
                            [ text (" · " ++ line ++ " orchestrators") ]
                        ]

                    Nothing ->
                        []
               )
            ++ (case Deliveries.waitingCount model.deliveries of
                    Just count ->
                        [ span [ A.class "muted", A.id "deliveries-waiting" ]
                            [ text (" · " ++ String.fromInt count ++ " waiting for a person") ]
                        ]

                    Nothing ->
                        []
               )
            ++ (if model.sessionExpired then
                    [ viewNotice model sessionExpiredNotice ]

                else
                    []
               )
            ++ List.filterMap identity
                [ Maybe.map (viewNotice model) model.sessionNotice
                , Maybe.map (viewNotice model) model.selectionNotice
                ]
            ++ [ chatToggle model, themeToggle model ]
        )


{-| The header's Chat button: it opens or closes the chat drawer.
-}
chatToggle : Model -> Html Msg
chatToggle model =
    Html.map SpaceChatMsg
        (UI.btn
            { label =
                if model.spaceChat.open then
                    "Close chat"

                else
                    "Chat"
            , enabled = model.session /= Nothing
            , onPress = SpaceChat.Toggle
            }
        )


{-| The header's light/dark toggle: it applies at once and stores the choice
under `graphos-studio:theme`, the key the graph Studio reads.
-}
themeToggle : Model -> Html Msg
themeToggle model =
    case model.theme of
        Tokens.Dark ->
            UI.iconButton
                { icon = "☀"
                , label = "Switch to the light theme"
                , enabled = True
                , onPress = ToggleTheme
                }

        Tokens.Light ->
            UI.iconButton
                { icon = "☾"
                , label = "Switch to the dark theme"
                , enabled = True
                , onPress = ToggleTheme
                }


{-| The session is not a failed read: the console answered, but the one-time
session is gone. It still uses the banner so it can be dismissed and copied.
-}
sessionExpiredNotice : Notice
sessionExpiredNotice =
    { level = "error"
    , route = "/api/session"
    , title = "The session expired"
    , detail = "Reopen the one-time URL the console printed to start a new one."
    }


{-| The Spaces panel: the session's served spaces, each selectable, then every
other space the memory graph holds (`GET /api/spaces`), marked not served with
the console's hint and no control. A console that does not serve the list
leaves the panel as it was: the served spaces alone.
-}
viewSpaces : Model -> Html Msg
viewSpaces model =
    div [ A.class "mnemo-spaces" ]
        [ UI.panel "Spaces"
            [ case model.session of
                Nothing ->
                    UI.emptyState "No space: the page has no session."

                Just session ->
                    let
                        entries =
                            Spaces.entries session model.spaces

                        ( served, others ) =
                            List.partition .served entries
                    in
                    div [ A.class "mnemo-space-list" ]
                        (List.map viewServedSpace served
                            ++ (if List.isEmpty others then
                                    []

                                else
                                    div [ A.class "mnemo-group-title" ] [ text "Not served by this console" ]
                                        :: List.map viewOtherSpace others
                               )
                            ++ (case model.spaces of
                                    Spaces.Failed failed ->
                                        [ div [ A.class "mnemo-run-meta" ]
                                            [ text ("The list of every space is not available: " ++ failed.message) ]
                                        ]

                                    Spaces.Loaded list ->
                                        case list.error of
                                            Just reason ->
                                                [ div [ A.class "mnemo-run-meta" ]
                                                    [ text ("The counts are not available: " ++ reason) ]
                                                ]

                                            Nothing ->
                                                []

                                    _ ->
                                        []
                               )
                        )
            ]
        ]


viewServedSpace : Spaces.Entry -> Html Msg
viewServedSpace entry =
    div [ A.class "mnemo-space-entry" ]
        (UI.navItem
            { label = entry.space
            , selected = entry.selected
            , onPress = SelectSpace entry.space
            }
            :: (if entry.listed then
                    [ div [ A.class "mnemo-run-meta" ] [ text (Spaces.countsText entry.counts) ] ]

                else
                    []
               )
        )


{-| A space this console does not serve: listed, never selectable.
-}
viewOtherSpace : Spaces.Entry -> Html Msg
viewOtherSpace entry =
    div
        [ A.class "mnemo-space-entry mnemo-space-unserved"
        ]
        [ div [ A.class "mnemo-run-head" ]
            [ span [ A.class "mnemo-run-title" ] [ text entry.space ]
            , UI.badge "muted" "not served"
            ]
        , div [ A.class "mnemo-run-meta" ] [ text (Spaces.countsText entry.counts) ]
        , div [ A.class "mnemo-run-meta" ] [ text (Maybe.withDefault "" entry.hint) ]
        ]
