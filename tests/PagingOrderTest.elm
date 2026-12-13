module PagingOrderTest exposing (suite)

{-| Pages and answers that arrive out of order (review of #29/#30): a page is
merged only when it continues its community's walk, each request has its own
token, nothing is requested while the overview reloads, and a late overview is
refused once the user moved on.
-}

import Dict
import Expect
import SliceFixtures as F
import Studio.Data.Connection as Connection exposing (OverviewFetch(..))
import Studio.Data.Payload as Payload exposing (Payload(..))
import Studio.Data.Residency as Residency exposing (CommunityState(..), PageOutcome(..), SliceKey(..))
import Studio.Data.Slice as Slice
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


{-| The first page Graphos sends when member 499 alone exceeds the edge cap:
it carries members 0..499, ends inside 499 and resumes there with a skip.
-}
firstSplit : Slice.CommunityPage
firstSplit =
    let
        p =
            F.syntheticPage "h1" 483 { from = 0, count = 500, total = 2000 }
    in
    { p | nextCursor = Just "h1:499:20000", edgesTruncated = True }


{-| A resumed `:skip` page as `communitySlice` answers it: offset of the split
member, no member, more of its edges, `loaded_through` = offset + 1.
-}
edgesOnly : String -> Maybe String -> Int -> Slice.CommunityPage
edgesOnly cursor next through =
    let
        p =
            F.syntheticPage "h1" 483 { from = 0, count = 0, total = 2000 }

        offset =
            case String.split ":" cursor of
                _ :: o :: _ ->
                    String.toInt o |> Maybe.withDefault 0

                _ ->
                    0

        edge n =
            { id = Slice.edgeId "c483-499" ("c483-" ++ String.fromInt n) "calls"
            , source = "c483-499"
            , target = "c483-" ++ String.fromInt n
            , relation = "calls"
            , weight = Just 1
            , confidence = Nothing
            , extra = Nothing
            }
    in
    { p
        | offset = offset
        , loadedThrough = through
        , nodes = []
        , edges = List.map edge [ 0, 1, 2 ]
        , nextCursor = next
        , edgesTruncated = next /= Nothing
    }


cursorAndLoaded : Residency.Store -> ( Maybe String, Int )
cursorAndLoaded store =
    case Residency.communityState 483 store of
        Partial p ->
            ( p.nextCursor, p.loadedThrough )

        Complete p ->
            ( p.nextCursor, p.loadedThrough )

        _ ->
            ( Nothing, -1 )


isComplete : CommunityState -> Bool
isComplete state =
    case state of
        Complete _ ->
            True

        _ ->
            False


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
            , test "a page that ends inside a split member records the resume cursor" <|
                \_ ->
                    Residency.empty "h1"
                        |> Residency.addCommunityPage firstSplit
                        |> cursorAndLoaded
                        |> Expect.equal ( Just "h1:499:20000", 500 )
            , test "a resumed page that carries only edges of the split member is merged" <|
                \_ ->
                    Residency.empty "h1"
                        |> Residency.addCommunityPage firstSplit
                        |> Residency.addCommunityPageFor (Just "h1:499:20000") (edgesOnly "h1:499:20000" (Just "h1:499:40000") 500)
                        |> (\( store, outcome ) -> ( outcome, cursorAndLoaded store, Residency.toGraph [] store |> .edges |> Dict.size ))
                        |> Expect.equal ( Merged, ( Just "h1:499:40000", 500 ), 499 + 3 )
            , test "the split member's last piece then new members continue the walk" <|
                \_ ->
                    let
                        resumed =
                            F.syntheticPage "h1" 483 { from = 500, count = 300, total = 2000 }
                    in
                    Residency.empty "h1"
                        |> Residency.addCommunityPage firstSplit
                        |> Residency.addCommunityPage (edgesOnly "h1:499:20000" (Just "h1:499:40000") 500)
                        -- server: offset 499, members 500..799, loaded_through 499 + 300 + 1
                        |> Residency.addCommunityPage { resumed | offset = 499 }
                        |> loaded
                        |> Expect.equal (Just ( 800, 800 ))
            , test "a split member that ends the community completes it" <|
                \_ ->
                    let
                        whole =
                            F.syntheticPage "h1" 483 { from = 0, count = 500, total = 500 }

                        split =
                            { whole | nextCursor = Just "h1:499:20000", edgesTruncated = True }
                    in
                    Residency.empty "h1"
                        |> Residency.addCommunityPage split
                        |> Residency.addCommunityPage (edgesOnly "h1:499:20000" Nothing 500)
                        |> Residency.communityState 483
                        |> isComplete
                        |> Expect.equal True
            , test "an answer that names the requested cursor again stalls the walk" <|
                \_ ->
                    let
                        ( store, outcome ) =
                            Residency.empty "h1"
                                |> Residency.addCommunityPage firstSplit
                                |> Residency.markInFlight (CommunitySlice 483)
                                |> Residency.addCommunityPageFor (Just "h1:499:20000") (edgesOnly "h1:499:20000" (Just "h1:499:20000") 500)

                        payload =
                            Remote store
                    in
                    ( outcome
                    , ( Residency.isInFlight (CommunitySlice 483) store, Payload.nextPage payload 483 )
                    , Payload.stillNeeded payload (Payload.FetchCommunity { community = 483, cursor = Just "h1:499:20000" })
                    )
                        |> Expect.equal ( Stalled, ( False, Nothing ), False )
            , test "a stalled walk keeps its members and reports it" <|
                \_ ->
                    Residency.empty "h1"
                        |> Residency.addCommunityPage firstSplit
                        |> Residency.addCommunityPage (edgesOnly "h1:499:20000" (Just "h1:499:20000") 500)
                        |> (\store ->
                                case Residency.communityState 483 store of
                                    Partial p ->
                                        Just ( p.stalled, p.loadedThrough, Residency.residentCount store )

                                    _ ->
                                        Nothing
                           )
                        |> Expect.equal (Just ( True, 500, 500 ))
            , test "a late answer to an earlier cursor of the member is refused, not a stall" <|
                \_ ->
                    let
                        ( store, outcome ) =
                            Residency.empty "h1"
                                |> Residency.addCommunityPage firstSplit
                                |> Residency.addCommunityPage (edgesOnly "h1:499:20000" (Just "h1:499:40000") 500)
                                |> Residency.addCommunityPageFor (Just "h1:499:20000") (edgesOnly "h1:499:20000" (Just "h1:499:40000") 500)
                    in
                    ( outcome, cursorAndLoaded store, Payload.nextPage (Remote store) 483 )
                        |> Expect.equal
                            ( Refused
                            , ( Just "h1:499:40000", 500 )
                            , Just (Payload.FetchCommunity { community = 483, cursor = Just "h1:499:40000" })
                            )
            , test "a page sent for another cursor than the walk's is refused" <|
                \_ ->
                    Residency.empty "h1"
                        |> page 0 500
                        |> Residency.addCommunityPageFor (Just "h1:900") (F.syntheticPage "h1" 483 { from = 500, count = 500, total = 2000 })
                        |> Tuple.second
                        |> Expect.equal Refused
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
