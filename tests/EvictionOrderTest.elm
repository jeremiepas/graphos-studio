module EvictionOrderTest exposing (suite)

{-| A page on the wire while its community is evicted, and Retry toasts that
outlive what they retry (review of #30).
-}

import Expect
import Set
import SliceFixtures as F
import Studio.Data.Payload as Payload exposing (Payload(..), Request(..))
import Studio.Data.Residency as Residency exposing (CommunityState(..), SliceKey(..))
import Studio.Navigation exposing (Position(..))
import Test exposing (Test, describe, test)


hash : String
hash =
    "h1"


{-| Community 1 has its first page resident and its second in flight; then
community 2 arrives under a 2,000 budget and community 1 is evicted.
-}
evictedWithPageInFlight : Residency.Store
evictedWithPageInFlight =
    Residency.empty hash
        |> Residency.addCommunityPage (F.syntheticPage hash 1 { from = 0, count = 1000, total = 3000 })
        |> Residency.markInFlight (CommunitySlice 1)
        |> Residency.addCommunityPage (F.communityPage hash 2 2000)
        |> Residency.enforceBudget 2000 { keys = [ CommunitySlice 2 ], nodes = Set.empty }
        |> Tuple.first


secondPage : Residency.Store -> Residency.Store
secondPage =
    Residency.addCommunityPage (F.syntheticPage hash 1 { from = 1000, count = 1000, total = 3000 })


partial : Payload
partial =
    Remote
        (Residency.empty hash
            |> Residency.addCommunityPage (F.syntheticPage hash 1 { from = 0, count = 500, total = 2000 })
            |> Residency.addCommunityPage (F.syntheticPage hash 1 { from = 500, count = 500, total = 2000 })
        )


suite : Test
suite =
    describe "eviction and retries out of order"
        [ describe "a page in flight across an eviction"
            [ test "the eviction keeps the in-flight mark, so no duplicate first page is sent meanwhile" <|
                \_ ->
                    ( Residency.isInFlight (CommunitySlice 1) evictedWithPageInFlight
                    , Payload.requestsFor (Remote evictedWithPageInFlight) (Community 1)
                    )
                        |> Expect.equal ( True, [] )
            , test "the late page is refused, not merged as a first page" <|
                \_ ->
                    secondPage evictedWithPageInFlight
                        |> Residency.communityState 1
                        |> Expect.equal NotLoaded
            , test "once it lands, the walk restarts from the first page" <|
                \_ ->
                    Payload.requestsFor (Remote (secondPage evictedWithPageInFlight)) (Community 1)
                        |> Expect.equal [ FetchCommunity { community = 1, cursor = Nothing } ]
            , test "after a fresh request, the old answer is no longer the current one" <|
                \_ ->
                    let
                        oldToken =
                            Residency.requestToken (CommunitySlice 1) evictedWithPageInFlight |> Maybe.withDefault -1

                        fresh =
                            evictedWithPageInFlight |> Residency.clearInFlight (CommunitySlice 1) |> Residency.markInFlight (CommunitySlice 1)
                    in
                    Residency.isCurrentRequest (CommunitySlice 1) oldToken fresh
                        |> Expect.equal False
            , test "a fresh first page followed by the stale second page keeps an honest count" <|
                \_ ->
                    evictedWithPageInFlight
                        |> Residency.addCommunityPage (F.syntheticPage hash 1 { from = 0, count = 500, total = 3000 })
                        |> secondPage
                        |> Residency.communityState 1
                        |> (\s ->
                                case s of
                                    Partial p ->
                                        Just p.loadedThrough

                                    _ ->
                                        Nothing
                           )
                        |> Expect.equal (Just 500)
            ]
        , describe "stale Retry toasts"
            [ test "the retry of the current next page is still needed" <|
                \_ ->
                    Payload.stillNeeded partial (FetchCommunity { community = 1, cursor = Just "h1:1000" })
                        |> Expect.equal True
            , test "the retry of an earlier page is dropped" <|
                \_ ->
                    Payload.stillNeeded partial (FetchCommunity { community = 1, cursor = Just "h1:500" })
                        |> Expect.equal False
            , test "the retry of a first page that has since arrived is dropped" <|
                \_ ->
                    Payload.stillNeeded partial (FetchCommunity { community = 1, cursor = Nothing })
                        |> Expect.equal False
            , test "the retry of a first page still missing is needed" <|
                \_ ->
                    Payload.stillNeeded partial (FetchCommunity { community = 9, cursor = Nothing })
                        |> Expect.equal True
            , test "a retry while the request is in flight is dropped" <|
                \_ ->
                    Payload.stillNeeded
                        (Payload.mapStore (Residency.markInFlight (CommunitySlice 9)) partial)
                        (FetchCommunity { community = 9, cursor = Nothing })
                        |> Expect.equal False
            , test "nothing is retried while the overview reloads" <|
                \_ ->
                    Payload.stillNeeded (Remote (Residency.empty "")) (FetchNeighborhood "a")
                        |> Expect.equal False
            , test "answers are ignored while the overview reloads" <|
                \_ ->
                    Payload.answerFate (Residency.empty "") { issuedFor = "", answerHash = "h2" }
                        |> Expect.equal Payload.Ignore
            ]
        ]
