module Mnemo.FormatTest exposing (suite)

import Expect
import Mnemo.Format as Format
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Mnemo.Format.formatTokens"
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
