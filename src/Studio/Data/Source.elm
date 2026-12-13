module Studio.Data.Source exposing
    ( ConnMode(..)
    , ConnStatus
    , SourceKind(..)
    , sizeThresholdBytes
    , exceedsSizeLimit
    , resolveKind
    , resolveMode
    , slicesAvailable
    , slicesReason
    , connStatusLabel
    )

{-| One data-source interface (`studio-data-sources`). Three implementations
are resolved from capability detection at connect time:

  - `FileSource` — offline, no network. Aggregates are synthesized client-side
    from node community fields; the size guard refuses oversized files before
    reading. Used when no origin is connected.
  - `SlicesMode` — the server ships the slice API
    (`progressive-graph-interface`). A fresh load boots from
    `/api/slice/overview` (aggregates + totals + graph hash) and never requests
    the full `graph.json`; communities and neighborhoods are pulled as
    cursor-paged slices on drill-down (`Studio.Data.Payload`).
  - `LegacyMode` — the server has no slice API. The studio falls back to a
    single full `/graph.json` fetch; slice-dependent affordances are labeled
    with their unavailability reason.

The pure resolution, status labels and size guard live here (all
unit-testable); the slice wire format is `Studio.Data.Slice`. The HTTP effects that service them live in
`Studio.Api`; `Main.elm` routes through this interface by resolved mode.

-}

import Studio.Api as Api



-- CONNECTION STATUS


type ConnStatus
    = Live
    | Disconnected


connStatusLabel : ConnStatus -> String
connStatusLabel status =
    case status of
        Live ->
            "live"

        Disconnected ->
            "disconnected"



-- RESOLVED MODE / KIND


type ConnMode
    = SlicesMode
    | LegacyMode


type SourceKind
    = FileSource
    | SlicesSource
    | LegacySource


{-| Which implementation capability detection selects. Slices are only usable
when the server answers the overview/slice probe; otherwise fall back to the
legacy full-fetch path (never two code paths in every feature). -}
resolveMode : Api.Capabilities -> ConnMode
resolveMode caps =
    if caps.slices then
        SlicesMode

    else
        LegacyMode


{-| The source kind for a resolved mode (file when nothing is connected). -}
resolveKind : Api.Capabilities -> Maybe String -> SourceKind
resolveKind caps origin =
    case origin of
        Nothing ->
            FileSource

        Just "" ->
            FileSource

        _ ->
            if caps.slices then
                SlicesSource

            else
                LegacySource


{-| Slice-dependent affordances (overview-only boot, drill-down slices) are
available only in the slices implementation. -}
slicesAvailable : ConnMode -> Bool
slicesAvailable mode =
    case mode of
        SlicesMode ->
            True

        LegacyMode ->
            False


{-| Reason string shown on a slice-dependent badge/toast when unavailable
(spec: name the reason). -}
slicesReason : ConnMode -> String
slicesReason mode =
    case mode of
        SlicesMode ->
            "slices available"

        LegacyMode ->
            "server has no slice API — drill-down needs the full graph"



-- FILE-MODE SIZE GUARD


{-| File-mode size guard (`studio-data-sources`). Refuse files above this before
reading, so an oversized file keeps the tab responsive and recommends connected
mode. Measured on the reference machine (see `studio/README.md`); set from data,
not picked arbitrarily. -}
sizeThresholdBytes : Int
sizeThresholdBytes =
    100 * 1024 * 1024


{-| Refuse files above `limit` before reading, so an oversized file keeps the
tab responsive and recommends connected mode. Pure: shared by the file picker
and drag-drop in `Main.elm`. -}
exceedsSizeLimit : Int -> Int -> Bool
exceedsSizeLimit limit size =
    size > limit
