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
import Mnemo.Deliveries as Deliveries
import Mnemo.GraphView exposing (viewDetail)
import Mnemo.Heartbeats as Heartbeats
import Mnemo.Orchestrator as Orchestrator
import Mnemo.Parts exposing (viewNotice)
import Mnemo.RunList exposing (viewDeliveryDetail, viewRuns)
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
            [ viewSpaces model
            , viewRuns model
            , if model.listView == "deliveries" then
                viewDeliveryDetail model

              else
                viewDetail model
            ]
        ]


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
            ++ [ themeToggle model ]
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


viewSpaces : Model -> Html Msg
viewSpaces model =
    div [ A.class "mnemo-spaces" ]
        [ UI.panel "Spaces"
            [ case model.session of
                Nothing ->
                    UI.emptyState "No space: the page has no session."

                Just session ->
                    div [ A.class "mnemo-space-list" ]
                        (List.map
                            (\name ->
                                UI.navItem
                                    { label = name
                                    , selected = name == session.space
                                    , onPress = SelectSpace name
                                    }
                            )
                            session.spaces
                        )
            ]
        ]
