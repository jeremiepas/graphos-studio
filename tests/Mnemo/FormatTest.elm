module Mnemo.FormatTest exposing (suite)

import Expect
import Mnemo.Decode as Decode
import Mnemo.Format as Format
import Test exposing (Test, describe, test)
import Time


millis : String -> Int
millis iso =
    Maybe.withDefault 0 (Format.millisFromIso iso)


prStep : String -> String -> String -> Decode.StepRunDetail
prStep key status output =
    { key = key
    , status = status
    , attempt = 1
    , reason = Nothing
    , started = Nothing
    , ended = Nothing
    , cardTokens = 0
    , promptTokens = 0
    , output =
        Just
            ("{ \"number\": " ++ output ++ ", \"url\": \"https://github.com/x/y/pull/" ++ output ++ "\" }")
    , outputText = Nothing
    , page = Nothing
    , trace = Nothing
    , log = Nothing
    , traceId = Nothing
    , spanId = Nothing
    , grafanaUrl = Nothing
    , logPruned = False
    , evidenceChecks = []
    , changes = Nothing
    , grants = []
    }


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
        , describe "runName"
            [ test "an openspec-release run with its change reads like a release" <|
                \_ ->
                    Format.runName
                        "openspec-release"
                        "run|graphos-studio|openspec-release-20261126T140440-c4f3"
                        (Just [ ( "change", "mnemo-deliveries" ) ])
                        |> Expect.equal "openspec: mnemo-deliveries"
            , test "a dev run drops the dev- prefix of its workflow" <|
                \_ ->
                    Format.runName
                        "dev-console-orchestrators"
                        "run|console|dev-console-orchestrators-1"
                        Nothing
                        |> Expect.equal "console-orchestrators"
            , test "a run with no parameter keeps its workflow and short id" <|
                \_ ->
                    Format.runName
                        "mnemo-issues"
                        "run|console|bd66"
                        Nothing
                        |> Expect.equal "mnemo-issues · bd66"
            ]
        , describe "pullRequest"
            [ test "a settled draft-pr reads its number and url" <|
                \_ ->
                    Format.pullRequest [ prStep "run|console|r1/draft-pr/-/1" "passed" "18" ]
                        |> Expect.equal (Just ( 18, "https://github.com/x/y/pull/18" ))
            , test "a step run with no pull request output gives none" <|
                \_ ->
                    Format.pullRequest [ prStep "run|console|r1/code/-/1" "passed" "no object here" ]
                        |> Expect.equal Nothing
            , test "a running step run has not answered yet" <|
                \_ ->
                    Format.pullRequest [ prStep "run|console|r1/draft-pr/-/1" "running" "18" ]
                        |> Expect.equal Nothing
            , test "the latest settled step run wins" <|
                \_ ->
                    Format.pullRequest
                        [ prStep "run|console|r1/draft-pr/-/1" "passed" "18"
                        , prStep "run|console|r1/update-pr/-/2" "passed" "20"
                        ]
                        |> Expect.equal (Just ( 20, "https://github.com/x/y/pull/20" ))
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
