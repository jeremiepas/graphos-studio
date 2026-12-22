module Mnemo.TraceHealthView exposing (view)

{-| `mnemo-trace-links`: the Trace panel of the Configuration page. It shows
`GET /api/trace/health`: the trace settings the console runs with, whether each
sink and Grafana is configured, and the last push of each sink with its error.

The results belong to the console process that answers. A `null` result is
"no push seen by this console", said in words and never shown as healthy.

-}

import Html exposing (Html, div, span, text)
import Html.Attributes as A
import Mnemo.State exposing (Msg(..))
import Mnemo.TraceHealth as TraceHealth exposing (Health, Load(..), Sink)
import Studio.DesignSystem.Components as UI


view : Load -> Html Msg
view load =
    UI.panel "Trace health"
        (case load of
            NotRead ->
                [ div [ A.class "muted", A.id "trace-health-loading" ] [ text "Loading the trace health…" ] ]

            Loading ->
                [ div [ A.class "muted", A.id "trace-health-loading" ] [ text "Loading the trace health…" ] ]

            NotServed ->
                [ div [ A.class "muted", A.id "trace-health-not-served" ]
                    [ text "This console does not report trace health yet: it answered 404 to GET /api/trace/health." ]
                ]

            Failed why ->
                [ div [ A.class "mnemo-notice mnemo-notice-error", A.id "trace-health-failed" ]
                    [ span [] [ text why ]
                    , UI.btn { label = "Retry", enabled = True, onPress = ReloadTraceHealth }
                    ]
                ]

            Loaded health ->
                viewHealth health
        )


viewHealth : Health -> List (Html Msg)
viewHealth health =
    [ div [ A.class "mnemo-notice", A.id "trace-health-scope" ]
        [ span []
            [ text
                (if health.scope == "process" then
                    "These results are those of the console process that answered, kept in memory. A console that runs no step itself, or that has just started, has seen no push: \"no push seen by this console\" does not mean the sink is healthy."

                 else
                    "These results are those of the console that answered (" ++ health.scope ++ ")."
                )
            ]
        ]
    , row "trace.mode" [ span [ A.class "mnemo-config-value" ] [ text health.mode ] ]
    , row "trace.dir"
        [ span [ A.class "mnemo-config-value" ]
            [ text (Maybe.withDefault "default (the console's state directory)" health.dir) ]
        ]
    , row "trace.max_bytes_per_call" [ bytes health.maxBytesPerCall ]
    , row "trace.max_bytes_per_step" [ bytes health.maxBytesPerStep ]
    , row "trace.retain_days"
        [ span [ A.class "mnemo-config-value" ]
            [ text (health.retainDays |> Maybe.map (\days -> String.fromInt days ++ " days") |> Maybe.withDefault "not reported") ]
        ]
    , div [] (List.map viewSink health.sinks)
    , row "Grafana"
        [ if health.grafanaConfigured then
            UI.badge "success" "configured"

          else
            UI.badge "muted" "not configured"
        , span [ A.class "mnemo-config-meta" ]
            [ text
                (if health.grafanaConfigured then
                    "trace.grafana.url_template is set"

                 else
                    "no trace.grafana.url_template: a step run shows its trace id only"
                )
            ]
        ]
    , div [ A.class "mnemo-config-meta", A.id "trace-health-restart" ]
        [ text "trace.* is read when mnemo web starts: a value applied below shows here after the console restarts." ]
    , UI.btn { label = "Refresh", enabled = True, onPress = ReloadTraceHealth }
    ]


row : String -> List (Html Msg) -> Html Msg
row label content =
    div [ A.class "mnemo-config-leaf" ]
        [ div [] [ div [ A.class "mnemo-config-key" ] [ text label ] ]
        , div [] content
        ]


bytes : Maybe Int -> Html Msg
bytes value =
    span [ A.class "mnemo-config-value" ]
        [ text (value |> Maybe.map (\count -> String.fromInt count ++ " bytes") |> Maybe.withDefault "not reported") ]


viewSink : Sink -> Html Msg
viewSink sink =
    div [ A.class "mnemo-config-leaf", A.id ("trace-sink-" ++ sink.name) ]
        [ div [] [ div [ A.class "mnemo-config-key" ] [ text (TraceHealth.sinkLabel sink.name) ] ]
        , div []
            (if sink.configured then
                UI.badge "accent" "configured" :: pushLines sink

             else
                [ UI.badge "muted" "not configured" ]
            )
        ]


pushLines : Sink -> List (Html Msg)
pushLines sink =
    case ( sink.lastSuccess, sink.lastFailure ) of
        ( Nothing, Nothing ) ->
            [ div [ A.class "mnemo-config-meta" ] [ text "no push seen by this console" ] ]

        _ ->
            [ div [ A.class "mnemo-config-meta" ]
                [ case sink.lastSuccess of
                    Just at ->
                        text ("last success " ++ at)

                    Nothing ->
                        text "no successful push seen by this console"
                ]
            , case sink.lastFailure of
                Just failure ->
                    div [ A.class "mnemo-config-meta" ]
                        [ UI.badge "danger" "last failure"
                        , text
                            (failure.at
                                ++ (if String.isEmpty failure.error then
                                        ""

                                    else
                                        ": " ++ failure.error
                                   )
                            )
                        ]

                Nothing ->
                    text ""
            ]
