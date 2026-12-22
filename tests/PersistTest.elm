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
            , test "the record already names the identity" <|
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
            , test "a superseded hash stays claimed by its lineage's history" <|
                \_ ->
                    bag [ group "h8", group "h9", ( Persist.lineageKey "origin:other", Persist.encodeLineage { hash = "h9", ownEdit = False, history = [ "h8" ], seen = 5 } ) ]
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal Persist.NoMigration
            , test "a claimed identity is not offered, whatever the history cap" <|
                \_ ->
                    bag [ group "old-a", ( Persist.claimedKey "old-a", E.bool True ) ]
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal Persist.NoMigration
            , test "an unchanged origin connected first does not hide the upgrade offer from another" <|
                \_ ->
                    bag [ group "hX", group "hA_old" ]
                        -- origin X loads hX, which has state: settled, no offer
                        |> settleAndRead { source = "origin:x", identity = "hX", now = 1 } Persist.Settled
                        |> Persist.migrationFor "origin:a" "hA"
                        |> Expect.equal (Persist.Offer [ "hA_old" ])
            , test "adopting one candidate leaves the others for another origin" <|
                \_ ->
                    bag [ group "hA_old", group "hB_old" ]
                        |> settleAndRead { source = "origin:a", identity = "hA", now = 1 } (Persist.Adopted "hA_old")
                        |> Persist.migrationFor "origin:b" "hB"
                        |> Expect.equal (Persist.Offer [ "hB_old" ])
            , test "an origin that answered its offer is not asked again" <|
                \_ ->
                    bag [ group "hB_old" ]
                        |> settleAndRead { source = "origin:a", identity = "hA", now = 1 } Persist.Declined
                        |> Persist.migrationFor "origin:a" "hA2"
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
            , test "carried entries never replace a key the target has" <|
                \_ ->
                    bag [ group "h0", tuning "h0", tuning "h1" ]
                        |> Persist.carryEntries "h0" "h1"
                        |> List.map Tuple.first
                        |> Expect.equal [ Persist.groupsKey "h1" ]
            , test "carried values are the stored ones" <|
                \_ ->
                    bag [ group "h0" ]
                        |> Persist.carryEntries "h0" "h1"
                        |> List.map (Tuple.second >> Groups.decodeSet >> Result.map (List.map .name))
                        |> Expect.equal [ Ok [ "auth" ] ]
            , test "lineage round-trips" <|
                \_ ->
                    Persist.encodeLineage { hash = "h0", ownEdit = True, history = [ "g" ], seen = 7 }
                        |> D.decodeValue Persist.lineageDecoder
                        |> Expect.equal (Ok { hash = "h0", ownEdit = True, history = [ "g" ], seen = 7 })
            , test "a lineage written before history and time decodes" <|
                \_ ->
                    E.object [ ( "hash", E.string "h0" ), ( "own_edit", E.bool True ) ]
                        |> D.decodeValue Persist.lineageDecoder
                        |> Expect.equal (Ok { hash = "h0", ownEdit = True, history = [], seen = 0 })
            , test "a lineage with no known time gives its identities no time" <|
                \_ ->
                    Persist.candidates (bag [ group "h0", lineage "origin:o" "h0" False ]) [ "h0" ]
                        |> List.map .seen
                        |> Expect.equal [ Nothing ]
            , test "candidates name their groups and tuning, most recently seen first" <|
                \_ ->
                    Persist.candidates
                        (bag
                            [ group "old"
                            , group "h0"
                            , tuning "h0"
                            , ( Persist.lineageKey "origin:o", Persist.encodeLineage { hash = "h2", ownEdit = False, history = [ "h0" ], seen = 99 } )
                            ]
                        )
                        [ "old", "h0" ]
                        |> Expect.equal
                            [ { identity = "h0", groupNames = [ "auth" ], tuning = True, seen = Just 99 }
                            , { identity = "old", groupNames = [ "auth" ], tuning = False, seen = Nothing }
                            ]
            ]
        , describe "settling a load (#34)"
            [ test "settled: the lineage advances and the old hash joins its history" <|
                \_ ->
                    bag [ lineage "origin:o" "h0" True ]
                        |> settleAndRead { source = "origin:o", identity = "h1", now = 10 } Persist.Settled
                        |> Persist.lineageFor "origin:o"
                        |> Expect.equal (Just { hash = "h1", ownEdit = False, history = [ "h0" ], seen = 10 })
            , test "settling on the version the lineage names clears its own-edit mark" <|
                \_ ->
                    bag [ lineage "origin:o" "h0" True ]
                        |> settleAndRead { source = "origin:o", identity = "h0", now = 4 } Persist.Settled
                        |> Persist.lineageFor "origin:o"
                        |> Maybe.map .ownEdit
                        |> Expect.equal (Just False)
            , test "after an undo back to h0, a foreign rebuild is offered, not carried" <|
                \_ ->
                    bag [ group "h0", lineage "origin:o" "h0" True ]
                        |> settleAndRead { source = "origin:o", identity = "h0", now = 4 } Persist.Settled
                        |> Persist.migrationFor "origin:o" "h5"
                        |> Expect.equal (Persist.Offer [ "h0" ])
            , test "the superseded and the adopted identities are claimed" <|
                \_ ->
                    bag [ group "old", lineage "origin:o" "h0" False ]
                        |> settleAndRead { source = "origin:o", identity = "h1", now = 1 } (Persist.Adopted "old")
                        |> (\st -> ( Dict.member (Persist.claimedKey "h0") st, Dict.member (Persist.claimedKey "old") st, Maybe.map .history (Persist.lineageFor "origin:o" st) ))
                        |> Expect.equal ( True, True, Just [ "old", "h0" ] )
            , test "adopted: groups and tuning copied, the source keeps its keys" <|
                \_ ->
                    bag [ group "h0", tuning "h0", editlog "h0", lineage "origin:o" "h0" False ]
                        |> settleAndRead { source = "origin:o", identity = "h1", now = 1 } (Persist.Adopted "h0")
                        |> (\st ->
                                List.map (\k -> Dict.member k st)
                                    [ Persist.groupsKey "h1", Persist.tuningKey "h1", Persist.editlogKey "h1", Persist.groupsKey "h0" ]
                           )
                        |> Expect.equal [ True, True, False, True ]
            , test "adopted onto an identity that got state meanwhile copies nothing" <|
                \_ ->
                    bag [ group "h0", tuning "h1", lineage "origin:o" "h0" False ]
                        |> Persist.settle { source = "origin:o", identity = "h1", now = 1 } (Persist.Adopted "h0")
                        |> List.map Tuple.first
                        |> List.filter (\k -> k == Persist.groupsKey "h1" || k == Persist.tuningKey "h1")
                        |> Expect.equal []
            , test "declined: remembered for the identity, even after the lineage moves on" <|
                \_ ->
                    bag [ group "h0", lineage "origin:o" "h0" False ]
                        |> settleAndRead { source = "origin:o", identity = "h1", now = 1 } Persist.Declined
                        |> settleAndRead { source = "origin:o", identity = "h2", now = 2 } Persist.Settled
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal Persist.NoMigration
            , test "an offer not yet answered writes nothing: it is made again" <|
                \_ ->
                    bag [ group "h0", lineage "origin:o" "h0" False ]
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal (Persist.Offer [ "h0" ])
            ]
        , describe "the Studio's own edits (#34)"
            [ test "an edit on the current version marks it" <|
                \_ ->
                    bag [ group "h0", lineage "origin:o" "h0" False ]
                        |> applyWrites (Persist.ownEditWrites { source = "origin:o", base = "h0" })
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal (Persist.Carry "h0")
            , test "a late answer for a version already moved past writes nothing" <|
                \_ ->
                    bag [ lineage "origin:o" "h1" False ]
                        |> Persist.ownEditWrites { source = "origin:o", base = "h0" }
                        |> Expect.equal []
            , test "an edit while an unclaimed offer is pending does not hide it" <|
                \_ ->
                    bag [ group "old" ]
                        |> applyWrites (Persist.ownEditWrites { source = "origin:o", base = "h1" })
                        |> Persist.migrationFor "origin:o" "h1"
                        |> Expect.equal (Persist.Offer [ "old" ])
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
    ( Persist.lineageKey source, Persist.encodeLineage { hash = hash, ownEdit = ownEdit, history = [], seen = 0 } )


applyWrites : (Dict String D.Value -> List ( String, D.Value )) -> Dict String D.Value -> Dict String D.Value
applyWrites writes stored =
    List.foldl (\( k, v ) acc -> Dict.insert k v acc) stored (writes stored)


settleAndRead : { source : String, identity : String, now : Int } -> Persist.Settlement -> Dict String D.Value -> Dict String D.Value
settleAndRead r settlement =
    applyWrites (Persist.settle r settlement)
