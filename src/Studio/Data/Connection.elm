module Studio.Data.Connection exposing
    ( OverviewFetch(..)
    , acceptsOverview
    , failedOrigin
    )

{-| Which overview answer the Studio waits for. Connecting, and reloading the
aggregates after a graph replacement, fetch `/api/slice/overview`; anything
the user does meanwhile (disconnect, drop a file, connect elsewhere) moves the
state on, so a late answer cannot switch the Studio back to remote mode.
-}


type OverviewFetch
    = Idle
    | Fetching String
    | FetchFailed String


{-| An overview answer from `origin` is taken only while it is awaited. -}
acceptsOverview : OverviewFetch -> String -> Bool
acceptsOverview fetch origin =
    fetch == Fetching origin


{-| The origin whose overview fetch failed (offered for a retry). -}
failedOrigin : OverviewFetch -> Maybe String
failedOrigin fetch =
    case fetch of
        FetchFailed origin ->
            Just origin

        _ ->
            Nothing
