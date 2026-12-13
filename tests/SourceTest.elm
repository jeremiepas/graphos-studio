module SourceTest exposing (suite)

{-| `Studio.Data.Source`: capability→implementation resolution and the
file-mode size guard. The slice wire format is tested in `SliceTest`.
-}

import Expect
import Studio.Api as Api
import Studio.Data.Source as Source
import Test exposing (Test, describe, test)


caps : Bool -> Api.Capabilities
caps slices =
    { query = True, slices = slices }


suite : Test
suite =
    describe "Studio.Data.Source"
        [ describe "capability → implementation resolution"
            [ test "slices capability selects SlicesMode" <|
                \_ -> Source.resolveMode (caps True) |> Expect.equal Source.SlicesMode
            , test "no slices capability falls back to LegacyMode" <|
                \_ -> Source.resolveMode (caps False) |> Expect.equal Source.LegacyMode
            , test "slices affordances available only in SlicesMode" <|
                \_ ->
                    ( Source.slicesAvailable Source.SlicesMode, Source.slicesAvailable Source.LegacyMode )
                        |> Expect.equal ( True, False )
            , test "unavailability reason names the missing slice API" <|
                \_ ->
                    Expect.equal True (String.contains "no slice API" (Source.slicesReason Source.LegacyMode))
            ]
        , describe "source kind by origin + caps"
            [ test "nothing connected is file mode" <|
                \_ ->
                    Source.resolveKind (caps True) Nothing |> Expect.equal Source.FileSource
            , test "origin + slices selects slices source" <|
                \_ ->
                    Source.resolveKind (caps True) (Just "http://localhost:8080")
                        |> Expect.equal Source.SlicesSource
            , test "origin + no slices selects legacy source" <|
                \_ ->
                    Source.resolveKind (caps False) (Just "http://localhost:8080")
                        |> Expect.equal Source.LegacySource
            ]
        , describe "file-mode size guard"
            [ test "refuses above the documented threshold" <|
                \_ ->
                    Source.exceedsSizeLimit Source.sizeThresholdBytes (Source.sizeThresholdBytes + 1)
                        |> Expect.equal True
            , test "accepts at the threshold" <|
                \_ ->
                    Source.exceedsSizeLimit Source.sizeThresholdBytes Source.sizeThresholdBytes
                        |> Expect.equal False
            , test "accepts well below the threshold" <|
                \_ ->
                    Source.exceedsSizeLimit Source.sizeThresholdBytes (40 * 1024 * 1024)
                        |> Expect.equal False
            ]
        ]
