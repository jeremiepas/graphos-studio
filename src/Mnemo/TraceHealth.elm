module Mnemo.TraceHealth exposing
    ( Failure
    , Health
    , Load(..)
    , Sink
    , decoder
    , sinkLabel
    )

{-| `mnemo-trace-links`: `GET /api/trace/health`, the trace settings of the
console and the last push of each sink as the answering process saw it.

A `null` `last_success` and `last_failure` mean "no push seen by this console"
(`scope: "process"`): the console keeps the results in memory, and a `mnemo web`
that runs no step, or one just started, has seen none. The page says that, and
never reads it as healthy.

-}

import Json.Decode as D exposing (Decoder)


type alias Health =
    { mode : String
    , dir : Maybe String
    , maxBytesPerCall : Maybe Int
    , maxBytesPerStep : Maybe Int
    , retainDays : Maybe Int
    , scope : String
    , sinks : List Sink
    , grafanaConfigured : Bool
    }


type alias Sink =
    { name : String
    , configured : Bool
    , lastSuccess : Maybe String
    , lastFailure : Maybe Failure
    }


type alias Failure =
    { at : String
    , error : String
    }


{-| What the page knows of the route: not asked, asked, read, not served by an
older console (`404`), or failed.
-}
type Load
    = NotRead
    | Loading
    | Loaded Health
    | NotServed
    | Failed String


decoder : Decoder Health
decoder =
    D.map8 Health
        (D.field "mode" D.string)
        (optional "dir" D.string)
        (optional "max_bytes_per_call" D.int)
        (optional "max_bytes_per_step" D.int)
        (optional "retain_days" D.int)
        (D.oneOf [ D.field "scope" D.string, D.succeed "process" ])
        (D.oneOf [ D.field "sinks" sinksDecoder, D.succeed [] ])
        (D.oneOf [ D.at [ "grafana", "configured" ] D.bool, D.succeed False ])


optional : String -> Decoder a -> Decoder (Maybe a)
optional name inner =
    D.oneOf [ D.field name (D.nullable inner), D.succeed Nothing ]


{-| Every sink the console names, `lens` then `collector` first, so a sink a
later console adds still shows.
-}
sinksDecoder : Decoder (List Sink)
sinksDecoder =
    D.keyValuePairs sinkBody
        |> D.map
            (\pairs ->
                List.sortBy (\( name, _ ) -> sinkRank name) pairs
                    |> List.map (\( name, body ) -> body name)
            )


sinkRank : String -> ( Int, String )
sinkRank name =
    case name of
        "lens" ->
            ( 0, name )

        "collector" ->
            ( 1, name )

        _ ->
            ( 2, name )


sinkBody : Decoder (String -> Sink)
sinkBody =
    D.map3 (\configured success failure name -> Sink name configured success failure)
        (D.oneOf [ D.field "configured" D.bool, D.succeed False ])
        (optional "last_success" D.string)
        (optional "last_failure"
            (D.map2 Failure
                (D.field "at" D.string)
                (D.oneOf [ D.field "error" D.string, D.succeed "" ])
            )
        )


sinkLabel : String -> String
sinkLabel name =
    case name of
        "lens" ->
            "Lens (OTLP traces)"

        "collector" ->
            "Collector"

        other ->
            other
