module Mnemo.FormatTest exposing (suite)

import Expect
import Mnemo.Format as Format
import Test exposing (Test, describe, test)
import Time


millis : String -> Int
millis iso =
    Maybe.withDefault 0 (Format.millisFromIso iso)


suite : Test
suite =
    describe "Mnemo.Format"
        [ describe "formatTokens"
            [ test "shows a missing total as a dash" <|
                \_ -> Format.formatTokens Nothing |> Expect.equal "—"
            , test "shows a small total exactly" <|
                \_ -> Format.formatTokens (Just 999) |> Expect.equal "999"
            , test "shows thousands compactly" <|
                \_ -> Format.formatTokens (Just 1200) |> Expect.equal "1.2k"
            , test "drops a zero fraction" <|
                \_ -> Format.formatTokens (Just 1000) |> Expect.equal "1k"
            , test "shows millions" <|
                \_ -> Format.formatTokens (Just 1200000) |> Expect.equal "1.2M"
            , test "a run with no recorded token shows zero" <|
                \_ -> Format.formatTokens (Just 0) |> Expect.equal "0"
            ]
        , describe "shortRunId"
            [ test "a finished run keeps its last key segment" <|
                \_ ->
                    Format.shortRunId "run|graphos-studio|openspec-release-20261126T140440-c4f3"
                        |> Expect.equal "openspec-release-20261126T140440-c4f3"
            , test "a console run keeps its short segment" <|
                \_ ->
                    Format.shortRunId "run|console|r1"
                        |> Expect.equal "r1"
            ]
        , describe "duration"
            [ test "a finished run shows its elapsed time" <|
                \_ ->
                    Format.duration
                        (Time.millisToPosix (millis "2026-11-26T15:00:00Z"))
                        "2026-11-26T14:04:40Z"
                        (Just "2026-11-26T14:33:15Z")
                        |> Expect.equal "28 min 35 s"
            , test "a running run counts from the start to now" <|
                \_ ->
                    Format.duration
                        (Time.millisToPosix (millis "2026-11-26T14:10:00Z"))
                        "2026-11-26T14:00:00Z"
                        Nothing
                        |> Expect.equal "10 min"
            ]
        , describe "relative"
            [ test "twelve minutes ago reads as an age" <|
                \_ ->
                    Format.relative
                        (Time.millisToPosix (millis "2026-11-26T14:20:00Z"))
                        "2026-11-26T14:08:00Z"
                        |> Expect.equal "12 min ago"
            ]
        ]
