module PagingOrderTest exposing (suite)

{-| Pages and answers that arrive out of order (review of #29/#30): a page is
merged only when it continues its community's walk, each request has its own
token, nothing is requested while the overview reloads, and a late overview is
refused once the user moved on.
-}

import Expect
import SliceFixtures as F
import Studio.Data.Connection as Connection exposing (OverviewFetch(..))
import Studio.Data.Payload as Payload exposing (Payload(..))
import Studio.Data.Residency as Residency exposing (CommunityState(..), SliceKey(..))
import Studio.Navigation exposing (Position(..))
import Test exposing (Test, describe, test)


page : Int -> Int -> Residency.Store -> Residency.Store
page from count =
    Residency.addCommunityPage (F.syntheticPage "h1" 483 { from = from, count = count, total = 2000 })


loaded : Residency.Store -> Maybe ( Int, Int )
loaded store =
    case Residency.communityState 483 store of
        Partial p ->
            Just ( p.loadedThrough, Residency.residentCount store )

        Complete p ->
            Just ( p.loadedThrough, Residency.residentCount store )

        _ ->
            Nothing


suite : Test
suite =
    describe "out-of-order answers"
        [ describe "page offset guard"
            [ test "pages in order are merged" <|
                \_ ->
                    Residency.empty "h1"
                        |> page 0 500
                        |> page 500 500
                        |> loaded
                        |> Expect.equal (Just ( 1000, 1000 ))
            , test "a later page without its walk is not a first page" <|
                \_ ->
                    Residency.empty "h1"
                        |> page 500 500
                        |> loaded
                        |> Expect.equal Nothing
            , test "a page that skips ahead is refused (no members skipped)" <|
                \_ ->
                    Residency.empty "h1"
                        |> page 0 500
                        |> page 1000 500
                        |> loaded
                        |> Expect.equal (Just ( 500, 500 ))
            , test "a stale retry of an earlier page does not rewind progress" <|
                \_ ->
                    Residency.empty "h1"
                        |> page 0 500
                        |> page 500 500
                        |> page 0 500
                        |> page 500 500
                        |> loaded
                        |> Expect.equal (Just ( 1000, 1000 ))
            , test "a complete community refuses any further page" <|
                \_ ->
                    Residency.empty "h1"
                        |> Residency.addCommunityPage (F.communityPage "h1" 483 10)
                        |> Residency.addCommunityPage (F.syntheticPage "h1" 483 { from = 0, count = 10, total = 2000 })
                        |> Residency.communityState 483
                        |> (\s ->
                                case s of
                                    Complete p ->
                                        p.totalMembers

                                    _ ->
                                        -1
                           )
                        |> Expect.equal 10
            , test "a page split inside a member resumes at that member" <|
                \_ ->
                    let
                        first =
                            F.syntheticPage "h1" 483 { from = 0, count = 500, total = 2000 }

                        split =
                            { first | nextCursor = Just "h1:499:7" }

                        resumed =
                            F.syntheticPage "h1" 483 { from = 499, count = 300, total = 2000 }
                    in
                    Residency.empty "h1"
                        |> Residency.addCommunityPage split
                        |> Residency.addCommunityPage resumed
                        |> loaded
                        |> Expect.equal (Just ( 799, 799 ))
            , test "a refused page still clears its in-flight mark, so the walk can restart" <|
                \_ ->
                    Residency.empty "h1"
                        |> Residency.markInFlight (CommunitySlice 483)
                        |> page 500 500
                        |> Residency.isInFlight (CommunitySlice 483)
                        |> Expect.equal False
            ]
        , describe "request tokens"
            [ test "a new request supersedes the one in flight" <|
                \_ ->
                    let
                        first =
                            Residency.markInFlight (CommunitySlice 483) (Residency.empty "h1")

                        oldToken =
                            Residency.requestToken (CommunitySlice 483) first |> Maybe.withDefault -1

                        second =
                            Residency.markInFlight (CommunitySlice 483) first
                    in
                    ( Residency.isCurrentRequest (CommunitySlice 483) oldToken first
                    , Residency.isCurrentRequest (CommunitySlice 483) oldToken second
                    )
                        |> Expect.equal ( True, False )
            , test "tokens are per slice" <|
                \_ ->
                    Residency.empty "h1"
                        |> Residency.markInFlight (CommunitySlice 1)
                        |> Residency.markInFlight (NeighborhoodSlice "a")
                        |> (\s -> ( Residency.requestToken (CommunitySlice 1) s, Residency.requestToken (NeighborhoodSlice "a") s ))
                        |> Expect.equal ( Just 1, Just 2 )
            ]
        , describe "while the overview reloads (store hash \"\")"
            [ test "no slice is requested" <|
                \_ ->
                    [ Community 483, Node 483 "a" ]
                        |> List.concatMap (Payload.requestsFor (Remote (Residency.empty "")))
                        |> Expect.equal []
            ]
        , describe "which overview answer is taken"
            [ test "the one awaited from that origin" <|
                \_ ->
                    Connection.acceptsOverview (Fetching "http://a") "http://a" |> Expect.equal True
            , test "none after a disconnect or a file drop" <|
                \_ ->
                    Connection.acceptsOverview Idle "http://a" |> Expect.equal False
            , test "none from an origin the user left for another" <|
                \_ ->
                    Connection.acceptsOverview (Fetching "http://b") "http://a" |> Expect.equal False
            , test "a failed fetch is offered for a retry, not taken late" <|
                \_ ->
                    ( Connection.acceptsOverview (FetchFailed "http://a") "http://a", Connection.failedOrigin (FetchFailed "http://a") )
                        |> Expect.equal ( False, Just "http://a" )
            ]
        ]
