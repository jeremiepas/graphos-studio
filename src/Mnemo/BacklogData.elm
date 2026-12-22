module Mnemo.BacklogData exposing
    ( Backlog
    , Counts
    , Filter(..)
    , Item
    , LastRun
    , Requirement
    , RunCounts
    , Started
    , backlogDecoder
    , blockedText
    , blockers
    , filterFromKey
    , filterKey
    , sorted
    , startedDecoder
    , visible
    )

{-| The shapes of `GET /api/workflows/backlog` (poc-graphos
`console-workflow-backlog`) and the pure rules of the Backlog view
(`mnemo-backlog`): which workflows a filter keeps, the order they are listed
in, and what blocks one.

The console sorts nothing: entries come in configuration order, with `blocked`
and `created` present, and the page orders them (decision 8 of the console
change). The three filters are applied here, from the one unfiltered read, so
the nav count (`counts.never_started`) never depends on the toggle and a
filter change needs no new read.

-}

import Json.Decode as D exposing (Decoder)


type alias Backlog =
    { counts : Counts
    , digest : Maybe String
    , workflows : List Item
    }


{-| The counts over every startable workflow of the space, whatever the filter.
-}
type alias Counts =
    { workflows : Int
    , neverStarted : Int
    , allCancelled : Int
    }


type alias Item =
    { workflow : String
    , description : Maybe String
    , available : Bool
    , params : List String
    , reason : Maybe String
    , source : Maybe String
    , change : Maybe String
    , created : Maybe String
    , runs : RunCounts
    , lastRun : Maybe LastRun
    , neverStarted : Bool
    , allCancelled : Bool
    , requires : List Requirement
    , blocked : Bool
    , queuedBy : List String
    }


type alias RunCounts =
    { passed : Int
    , failed : Int
    , cancelled : Int
    , running : Int
    , queued : Int
    , waiting : Int
    , stopped : Int
    , abandoned : Int
    , total : Int
    }


type alias LastRun =
    { run : String
    , status : String
    , started : String
    }


{-| A prerequisite of the workflow: `passed` when some run of it passed.
-}
type alias Requirement =
    { workflow : String
    , passed : Bool
    , lastStatus : Maybe String
    }


{-| What the page lists: the workflows never started (the default), those and
the ones whose runs were all cancelled, or every workflow.
-}
type Filter
    = NeverStarted
    | NeverOrCancelled
    | All


filterKey : Filter -> String
filterKey filter =
    case filter of
        NeverStarted ->
            "never"

        NeverOrCancelled ->
            "cancelled"

        All ->
            "all"


filterFromKey : String -> Filter
filterFromKey key =
    case key of
        "cancelled" ->
            NeverOrCancelled

        "all" ->
            All

        _ ->
            NeverStarted


visible : Filter -> List Item -> List Item
visible filter items =
    case filter of
        NeverStarted ->
            List.filter .neverStarted items

        NeverOrCancelled ->
            List.filter (\item -> item.neverStarted || item.allCancelled) items

        All ->
            items


{-| Unblocked workflows first, then the oldest `created`; a workflow whose
creation date the console could not find comes after the dated ones. Ties keep
the console's configuration order.
-}
sorted : List Item -> List Item
sorted items =
    List.sortWith compareItems items


compareItems : Item -> Item -> Order
compareItems a b =
    case compare (boolRank a.blocked) (boolRank b.blocked) of
        EQ ->
            case ( a.created, b.created ) of
                ( Just x, Just y ) ->
                    compare x y

                ( Just _, Nothing ) ->
                    LT

                ( Nothing, Just _ ) ->
                    GT

                ( Nothing, Nothing ) ->
                    EQ

        other ->
            other


boolRank : Bool -> Int
boolRank blocked =
    if blocked then
        1

    else
        0


{-| The prerequisites that have not passed.
-}
blockers : Item -> List Requirement
blockers item =
    List.filter (\requirement -> not requirement.passed) item.requires


{-| `blocked by hlib-build-c (last run cancelled)`, or `Nothing` when nothing blocks.
-}
blockedText : Item -> Maybe String
blockedText item =
    case blockers item of
        [] ->
            if item.blocked then
                Just "blocked by a prerequisite"

            else
                Nothing

        some ->
            Just ("blocked by " ++ String.join ", " (List.map describeBlocker some))


describeBlocker : Requirement -> String
describeBlocker requirement =
    requirement.workflow
        ++ (case requirement.lastStatus of
                Just status ->
                    " (last run " ++ status ++ ")"

                Nothing ->
                    " (never run)"
           )


backlogDecoder : Decoder Backlog
backlogDecoder =
    D.map3 Backlog
        (D.field "counts" countsDecoder)
        (D.maybe (D.field "digest" D.string))
        (D.field "workflows" (D.list itemDecoder))


countsDecoder : Decoder Counts
countsDecoder =
    D.map3 Counts
        (D.field "workflows" D.int)
        (D.field "never_started" D.int)
        (D.field "all_cancelled" D.int)


itemDecoder : Decoder Item
itemDecoder =
    D.map8
        (\workflow description available params reason source change created ->
            \runs lastRun neverStarted allCancelled requires blocked queuedBy ->
                { workflow = workflow
                , description = description
                , available = available
                , params = params
                , reason = reason
                , source = source
                , change = change
                , created = created
                , runs = runs
                , lastRun = lastRun
                , neverStarted = neverStarted
                , allCancelled = allCancelled
                , requires = requires
                , blocked = blocked
                , queuedBy = queuedBy
                }
        )
        (D.field "workflow" D.string)
        (nullable "description" D.string)
        (D.field "available" D.bool)
        (D.oneOf [ D.field "params" (D.list D.string), D.succeed [] ])
        (nullable "reason" D.string)
        (nullable "source" (D.field "path" D.string))
        (nullable "change" D.string)
        (nullable "created" D.string)
        |> D.andThen
            (\partial ->
                D.map7 partial
                    (D.field "runs" runCountsDecoder)
                    (nullable "last_run" lastRunDecoder)
                    (D.field "never_started" D.bool)
                    (D.field "all_cancelled" D.bool)
                    (D.oneOf [ D.field "requires" (D.list requirementDecoder), D.succeed [] ])
                    (D.field "blocked" D.bool)
                    (D.oneOf [ D.field "queued_by" (D.list D.string), D.succeed [] ])
            )


{-| A field that may be absent or `null`.
-}
nullable : String -> Decoder a -> Decoder (Maybe a)
nullable name decoder =
    D.oneOf [ D.field name (D.nullable decoder), D.succeed Nothing ]


runCountsDecoder : Decoder RunCounts
runCountsDecoder =
    D.map8
        (\passed failed cancelled running queued waiting stopped abandoned ->
            \total ->
                { passed = passed
                , failed = failed
                , cancelled = cancelled
                , running = running
                , queued = queued
                , waiting = waiting
                , stopped = stopped
                , abandoned = abandoned
                , total = total
                }
        )
        (count "passed")
        (count "failed")
        (count "cancelled")
        (count "running")
        (count "queued")
        (count "waiting")
        (count "stopped")
        (count "abandoned")
        |> D.andThen (\partial -> D.map partial (D.field "total" D.int))


count : String -> Decoder Int
count name =
    D.oneOf [ D.field name D.int, D.succeed 0 ]


lastRunDecoder : Decoder LastRun
lastRunDecoder =
    D.map3 LastRun
        (D.field "run" D.string)
        (D.field "status" D.string)
        (D.field "started" D.string)


requirementDecoder : Decoder Requirement
requirementDecoder =
    D.map3 Requirement
        (D.field "workflow" D.string)
        (D.field "passed" D.bool)
        (nullable "last_status" D.string)


{-| What the console accepted: the run and whether it was launched. A start
answers `launch` with the process, a queued start answers `launch: null`.
-}
type alias Started =
    { run : String
    , status : String
    , launched : Bool
    }


startedDecoder : Decoder Started
startedDecoder =
    D.map3 Started
        (D.at [ "run", "key" ] D.string)
        (D.at [ "run", "status" ] D.string)
        (D.oneOf [ D.field "launch" (D.nullable (D.succeed True)) |> D.map (Maybe.withDefault False), D.succeed False ])
