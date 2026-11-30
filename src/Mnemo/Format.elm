module Mnemo.Format exposing
    ( describeAge
    , duration
    , formatTokens
    , isoFromMillis
    , millisFromIso
    , relative
    , shortRunId
    )

{-| Compact totals and the times of the orchestrator view and of the run list:
the age of a heartbeat is shown as an age and never changes a state; the short
run id, the relative start and the duration keep a dense row readable.
-}


import Time


{-| The short run id: the last `|`-separated segment of a run key, so a dense
row reads `c4f3` instead of a full key. The full key stays as a tooltip and a
copy action, so the short id is only a label.
-}
shortRunId : String -> String
shortRunId key =
    String.split "|" key
        |> List.reverse
        |> List.head
        |> Maybe.withDefault key


{-| The start time relative to now: `12 min ago`, `just now`, `3 hours ago`.
The absolute UTC time is shown as a tooltip instead. A start time that is not a
decodable ISO-8601 UTC time is shown as given.
-}
relative : Time.Posix -> String -> String
relative now iso =
    case millisFromIso iso of
        Nothing ->
            iso

        Just startMillis ->
            let
                seconds =
                    (Time.posixToMillis now - startMillis) // 1000
            in
            if seconds < 5 then
                "just now"

            else if seconds < 60 then
                String.fromInt seconds ++ " s ago"

            else if seconds < 3600 then
                String.fromInt (seconds // 60) ++ " min ago"

            else if seconds < 86400 then
                String.fromInt (seconds // 3600) ++ " h ago"

            else
                String.fromInt (seconds // 86400) ++ " days ago"


{-| The duration from `started` to `ended`, or the time elapsed since `started`
for a run without `ended`. A start time that is not a decodable ISO-8601 UTC
time gives `—`, so a bad timestamp never crashes the row.
-}
duration : Time.Posix -> String -> Maybe String -> String
duration now started maybeEnded =
    let
        startMillis =
            millisFromIso started

        endMillis =
            case maybeEnded of
                Just ended ->
                    millisFromIso ended

                Nothing ->
                    Just (Time.posixToMillis now)
    in
    case ( startMillis, endMillis ) of
        ( Just start, Just end ) ->
            describeDuration (end // 1000 - start // 1000)

        _ ->
            "—"


{-| A number of seconds as compact words: `28 min 35 s`, `1 h`, `42 s`.
-}
describeDuration : Int -> String
describeDuration seconds =
    let
        absSeconds =
            abs seconds

        hours =
            absSeconds // 3600

        minutes =
            modBy 3600 absSeconds // 60

        secs =
            modBy 60 absSeconds
    in
    if hours > 0 then
        String.fromInt hours ++ " h"
            ++ (if minutes > 0 then
                    " " ++ String.fromInt minutes ++ " min"

                else
                    ""
               )

    else if minutes == 0 then
        String.fromInt secs ++ " s"

    else
        String.fromInt minutes ++ " min"
            ++ (if secs > 0 then
                    " " ++ String.fromInt secs ++ " s"

                else
                    ""
               )


formatTokens : Maybe Int -> String
formatTokens value =
    case value of
        Nothing ->
            "—"

        Just number ->
            if number < 1000 then
                String.fromInt number

            else if number < 1000000 then
                compact (toFloat number / 1000) "k"

            else
                compact (toFloat number / 1000000) "M"


compact : Float -> String -> String
compact value suffix =
    let
        tenths =
            round (value * 10)

        whole =
            tenths // 10

        fraction =
            modBy 10 tenths
    in
    if fraction == 0 then
        String.fromInt whole ++ suffix

    else
        String.fromInt whole ++ "." ++ String.fromInt fraction ++ suffix


{-| The milliseconds of an ISO-8601 UTC time as `mnemo orchestrate status
--json` writes it, `2026-11-26T22:25:08Z`. A time with another shape gives
`Nothing`, so the page shows it as given without an age.
-}
millisFromIso : String -> Maybe Int
millisFromIso iso =
    let
        part offset width =
            String.slice offset (offset + width) iso |> String.toInt

        separators =
            String.slice 4 5 iso
                == "-"
                && String.slice 7 8 iso
                == "-"
                && String.slice 10 11 iso
                == "T"
                && String.slice 13 14 iso
                == ":"
                && String.slice 16 17 iso
                == ":"
                && String.slice 19 20 iso
                == "Z"
    in
    if String.length iso < 20 || not separators then
        Nothing

    else
        case
            [ part 0 4
            , part 5 2
            , part 8 2
            , part 11 2
            , part 14 2
            , part 17 2
            ]
        of
            [ Just year, Just month, Just day, Just hour, Just minute, Just second ] ->
                Just
                    ((daysFromCivil year month day * 86400
                        + hour * 3600
                        + minute * 60
                        + second
                     )
                        * 1000
                    )

            _ ->
                Nothing


{-| The UTC time of a number of milliseconds since the epoch, in the shape the
console gives (`2026-11-26T22:25:08Z`).
-}
isoFromMillis : Int -> String
isoFromMillis millis =
    let
        totalSeconds =
            floorDiv millis 1000

        days =
            floorDiv totalSeconds 86400

        secondOfDay =
            totalSeconds - days * 86400

        ( year, month, day ) =
            civilFromDays days

        hour =
            secondOfDay // 3600

        minute =
            modBy 60 (secondOfDay // 60)

        second =
            modBy 60 secondOfDay

        pad width value =
            String.padLeft width '0' (String.fromInt value)
    in
    pad 4 year
        ++ "-"
        ++ pad 2 month
        ++ "-"
        ++ pad 2 day
        ++ "T"
        ++ pad 2 hour
        ++ ":"
        ++ pad 2 minute
        ++ ":"
        ++ pad 2 second
        ++ "Z"


{-| A duration in seconds as plain words: `10 minutes old`. The view shows it
beside the heartbeat and draws no conclusion from it.
-}
describeAge : Int -> String
describeAge seconds =
    let
        unit amount singular plural =
            String.fromInt amount ++ " " ++ (if amount == 1 then singular else plural) ++ " old"

        elapsed =
            abs seconds
    in
    if elapsed < 5 then
        "just now"

    else if elapsed < 60 then
        unit elapsed "second" "seconds"

    else if elapsed < 3600 then
        unit (elapsed // 60) "minute" "minutes"

    else if elapsed < 86400 then
        unit (elapsed // 3600) "hour" "hours"

    else
        unit (elapsed // 86400) "day" "days"


floorDiv : Int -> Int -> Int
floorDiv a b =
    let
        quotient =
            a // b

        remainder =
            modBy b a
    in
    if remainder /= 0 && (remainder < 0) /= (b < 0) then
        quotient - 1

    else
        quotient


{-| Days since 1970-01-01, from Howard Hinnant's `days_from_civil`.
-}
daysFromCivil : Int -> Int -> Int -> Int
daysFromCivil year month day =
    let
        adjustedYear =
            if month <= 2 then
                year - 1

            else
                year

        era =
            floorDiv adjustedYear 400

        yearOfEra =
            adjustedYear - era * 400

        dayOfYear =
            (153 * (if month > 2 then month - 3 else month + 9) + 2) // 5 + day - 1

        dayOfEra =
            yearOfEra * 365 + yearOfEra // 4 - yearOfEra // 100 + dayOfYear
    in
    era * 146097 + dayOfEra - 719468


{-| The inverse of `daysFromCivil`.
-}
civilFromDays : Int -> ( Int, Int, Int )
civilFromDays days =
    let
        shifted =
            days + 719468

        era =
            floorDiv shifted 146097

        dayOfEra =
            shifted - era * 146097

        yearOfEra =
            (dayOfEra - dayOfEra // 1460 + dayOfEra // 36524 - dayOfEra // 146096) // 365

        year =
            yearOfEra + era * 400

        dayOfYear =
            dayOfEra - (365 * yearOfEra + yearOfEra // 4 - yearOfEra // 100)

        monthPart =
            (5 * dayOfYear + 2) // 153

        day =
            dayOfYear - (153 * monthPart + 2) // 5 + 1

        month =
            if monthPart < 10 then
                monthPart + 3

            else
                monthPart - 9
    in
    ( if month <= 2 then
        year + 1

      else
        year
    , month
    , day
    )
