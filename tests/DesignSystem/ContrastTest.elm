module DesignSystem.ContrastTest exposing (suite)

{-| Every status colour used on a badge background SHALL read against the text
drawn on it at a WCAG ratio of at least 4.5:1, in both themes. The pairs come
straight from `Tokens`, so a token made low-contrast fails the test on purpose.
See <https://www.w3.org/TR/WCAG21/#dfn-contrast-ratio>.
-}

import Expect
import Studio.DesignSystem.Tokens as Tokens exposing (Tokens)
import Test exposing (Test, describe, test)



--| The text on each status badge, paired with the status colour it sits on.


statusPairs : Tokens -> List ( String, String, String )
statusPairs t =
    [ ( "passed", t.accentText, t.success )
    , ( "failed", t.accentText, t.danger )
    , ( "waiting", t.accentText, t.warning )
    , ( "running", t.accentText, t.accent )
    , ( "pending", t.textMuted, t.surfaceAlt )
    ]



--| The WCAG relative luminance of one hex colour.


luminance : String -> Float
luminance hex =
    let
        hex6 =
            if String.startsWith "#" hex then
                String.dropLeft 1 hex

            else
                hex

        digit c =
            case Char.toLower c of
                '0' ->
                    0

                '1' ->
                    1

                '2' ->
                    2

                '3' ->
                    3

                '4' ->
                    4

                '5' ->
                    5

                '6' ->
                    6

                '7' ->
                    7

                '8' ->
                    8

                '9' ->
                    9

                'a' ->
                    10

                'b' ->
                    11

                'c' ->
                    12

                'd' ->
                    13

                'e' ->
                    14

                'f' ->
                    15

                _ ->
                    0

        channel i =
            let
                list =
                    String.toList hex6
            in
            digit (Maybe.withDefault '0' (List.head (List.drop (i * 2) list)))
                * 16
                + digit (Maybe.withDefault '0' (List.head (List.drop (i * 2 + 1) list)))

        linear c =
            let
                s =
                    toFloat c / 255
            in
            if s <= 0.03928 then
                s / 12.92

            else
                ((s + 0.055) / 1.055)
                    ^ 2.4
    in
    0.2126
        * linear (channel 0)
        + 0.7152
        * linear (channel 1)
        + 0.0722
        * linear (channel 2)



--| The contrast ratio between two hex colours (1 = same, 21 = black on white).


contrastRatio : String -> String -> Float
contrastRatio fg bg =
    let
        hi =
            max (luminance fg) (luminance bg)

        lo =
            min (luminance fg) (luminance bg)
    in
    (hi + 0.05)
        / (lo + 0.05)



--| The threshold from the requirement: 4.5:1 for small status text.


minimumRatio : Float
minimumRatio =
    4.5



--| Check one pair in one theme, named so a failure names the colour and theme.


checkPair : Tokens.Theme -> String -> String -> String -> Test
checkPair theme label fg bg =
    test (themeName theme ++ " · " ++ label) <|
        \_ ->
            contrastRatio fg bg
                |> Expect.atLeast minimumRatio


themeName : Tokens.Theme -> String
themeName theme =
    case theme of
        Tokens.Light ->
            "light"

        Tokens.Dark ->
            "dark"


suite : Test
suite =
    describe "Studio.DesignSystem.Tokens contrast"
        (List.concatMap
            (\theme ->
                List.map
                    (\( label, fg, bg ) -> checkPair theme label fg bg)
                    (statusPairs (Tokens.tokens theme))
            )
            [ Tokens.Light, Tokens.Dark ]
        )
