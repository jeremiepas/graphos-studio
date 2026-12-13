module PersistTest exposing (suite)

{-| `Studio.Persist`: the identity-keyed persistence-key factory and corpus
A/B isolation logic (`studio-data-sources` graph identity). Logic-level only —
no browser required.
-}

import Dict exposing (Dict)
import Expect
import Json.Decode as D
import Json.Encode as E
import Studio.Groups as Groups
import Studio.Persist as Persist
import Test exposing (Test, describe, test)


corpusA : String
corpusA =
    "fp-corpus-a"


corpusB : String
corpusB =
    "fp-corpus-b"


{-| A stored bag holding both corpora's per-graph state under their own keys,
plus an unrelated artifact (theme). Decoded from a JSON object the same way the
port layer restores persisted values on init.
-}
both : Dict String D.Value
both =
    let
        json =
            """
{
  "graphos-studio:groups:fp-corpus-a": "a-groups",
  "graphos-studio:editlog:fp-corpus-a": "a-edit",
  "graphos-studio:tuning:fp-corpus-a": "a-tuning",
  "graphos-studio:groups:fp-corpus-b": "b-groups",
  "graphos-studio:editlog:fp-corpus-b": "b-edit",
  "graphos-studio:tuning:fp-corpus-b": "b-tuning",
  "graphos-studio:theme": "dark"
}
"""
    in
    D.decodeString (D.dict D.value) json |> Result.withDefault Dict.empty


suite : Test
suite =
    describe "Studio.Persist"
        [ describe "identity-key factory"
            [ test "same identity → same groups key" <|
                \_ -> Persist.groupsKey corpusA |> Expect.equal (Persist.groupsKey corpusA)
            , test "different identity → different keys (no cross-read)" <|
                \_ ->
                    Expect.equal False (Persist.groupsKey corpusA == Persist.groupsKey corpusB)
            , test "keys carry the artifact name and identity" <|
                \_ ->
                    Persist.groupsKey corpusA
                        |> Expect.equal ("graphos-studio:groups:" ++ corpusA)
            ]
        , describe "filterFor A/B isolation"
            [ test "reading corpus B returns only B's per-graph keys" <|
                \_ ->
                    Dict.keys (Persist.filterFor corpusB both)
                        |> List.sort
                        |> Expect.equal
                            [ Persist.editlogKey corpusB
                            , Persist.groupsKey corpusB
                            , Persist.tuningKey corpusB
                            ]
            , test "corpus A's bytes stay stored under its own key (not deleted)" <|
                \_ ->
                    Dict.member (Persist.groupsKey corpusA) both
                        |> Expect.equal True
            , test "unrelated keys (theme) are never read as per-graph state" <|
                \_ ->
                    Dict.member "graphos-studio:theme" (Persist.filterFor corpusB both)
                        |> Expect.equal False
            ]
        , describe "migration across graph versions (#34)"
            [ test "known identity: nothing to migrate" <|
                \_ ->
                    bag [ group "h1", lineage "origin:o" "h0" True ]
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal Persist.NoMigration
            , test "previous version left by the Studio's own edit: carried" <|
                \_ ->
                    bag [ group "h0", lineage "origin:o" "h0" True ]
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal (Persist.Carry "h0")
            , test "previous version changed elsewhere: offered" <|
                \_ ->
                    bag [ group "h0", lineage "origin:o" "h0" False ]
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal (Persist.Offer [ "h0" ])
            , test "only tuning stored for the previous version still counts" <|
                \_ ->
                    bag [ tuning "h0", lineage "origin:o" "h0" True ]
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal (Persist.Carry "h0")
            , test "a previous version with only an edit log is not carried" <|
                \_ ->
                    bag [ editlog "h0", lineage "origin:o" "h0" True ]
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal Persist.NoMigration
            , test "declined earlier: the record already names the identity" <|
                \_ ->
                    bag [ group "h0", lineage "origin:o" "h1" False ]
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal Persist.NoMigration
            , test "an emptied panel is state: no migration" <|
                \_ ->
                    bag [ ( Persist.groupsKey "h1", Groups.encodeSet [] ), group "h0", lineage "origin:o" "h0" True ]
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal Persist.NoMigration
            , test "origin with no record: unclaimed keys are offered (the upgrade)" <|
                \_ ->
                    bag [ group "old-a", tuning "old-b", group "h9", lineage "origin:other" "h9" False ]
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal (Persist.Offer [ "old-a", "old-b" ])
            , test "origin with no record and nothing unclaimed: no offer" <|
                \_ ->
                    bag [ group "h9", lineage "origin:other" "h9" False ]
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal Persist.NoMigration
            , test "a file with no record is never offered unclaimed keys" <|
                \_ ->
                    bag [ group "old-a" ]
                        |> Persist.migrationFor "file:graph.json" "fp1"
                        |> Expect.equal Persist.NoMigration
            , test "carried entries: groups and tuning re-keyed, never the edit log" <|
                \_ ->
                    bag [ group "h0", tuning "h0", editlog "h0" ]
                        |> Persist.carryEntries "h0" "h1"
                        |> List.map Tuple.first
                        |> Expect.equal [ Persist.groupsKey "h1", Persist.tuningKey "h1" ]
            , test "carried values are the stored ones" <|
                \_ ->
                    bag [ group "h0" ]
                        |> Persist.carryEntries "h0" "h1"
                        |> List.map (Tuple.second >> Groups.decodeSet >> Result.map (List.map .name))
                        |> Expect.equal [ Ok [ "auth" ] ]
            , test "lineage round-trips" <|
                \_ ->
                    Persist.encodeLineage { hash = "h0", ownEdit = True }
                        |> D.decodeValue Persist.lineageDecoder
                        |> Expect.equal (Ok { hash = "h0", ownEdit = True })
            , test "a candidate names its group count and tuning" <|
                \_ ->
                    Persist.candidate (bag [ group "h0", tuning "h0" ]) "h0"
                        |> Expect.equal { identity = "h0", groups = 1, tuning = True }
            ]
        ]


bag : List ( String, D.Value ) -> Dict String D.Value
bag =
    Dict.fromList


group : String -> ( String, D.Value )
group identity =
    ( Persist.groupsKey identity
    , Groups.encodeSet [ Groups.newGroup "auth" "label:auth" "#3b82f6" ]
    )


tuning : String -> ( String, D.Value )
tuning identity =
    ( Persist.tuningKey identity, E.object [ ( "page_size", E.int 800 ) ] )


editlog : String -> ( String, D.Value )
editlog identity =
    ( Persist.editlogKey identity, E.list E.string [] )


lineage : String -> String -> Bool -> ( String, D.Value )
lineage source hash ownEdit =
    ( Persist.lineageKey source, Persist.encodeLineage { hash = hash, ownEdit = ownEdit } )
