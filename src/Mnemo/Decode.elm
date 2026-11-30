module Mnemo.Decode exposing
    ( CardItem
    , Graph
    , GraphEdge
    , GraphNode
    , Orchestrator
    , OrchestratorRun
    , Proposal
    , Run
    , RunDetail
    , SavedNote
    , Session
    , Step
    , StepRun
    , StepRunDetail
    , Tokens
    , cardItemDecoder
    , decodeRuns
    , graphDecoder
    , orchestratorDecoder
    , proposalDecoder
    , runDecoder
    , runDetailDecoder
    , runsDecoder
    , saveNoteDecoder
    , sessionDecoder
    , stepRunDetailDecoder
    )

{-| The shapes of the console's `/api` routes (`mnemo-console-in-studio` and
`console-spaces`). Every decoder is total: a missing or renamed field is an
error, so the tests fail when the fixtures move. The run list decodes run by
run, so one bad run leaves the others.
-}

import Json.Decode as D exposing (Decoder)


type alias Tokens =
    { card : Maybe Int
    , prompt : Maybe Int
    }


type alias Session =
    { space : String
    , spaces : List String
    , poll : Int
    , csrf : String
    }


{-| The console's answer to the note's write on a space (`POST /api/session/space`): the saved
note and its tags. The write answers `200` with the saved values.
-}
type alias SavedNote =
    { note : Maybe String
    , tags : List String
    }


type alias Run =
    { key : String
    , workflow : String
    , status : String
    , started : String
    , ended : Maybe String
    , stepRuns : Int
    , waiting : Int
    , tokens : Maybe Tokens
    }


type alias StepRun =
    { key : String
    , item : Maybe Int
    , attempt : Int
    , status : String
    , reason : Maybe String
    , started : String
    , ended : Maybe String
    }


type alias Step =
    { id : String
    , status : String
    , reason : Maybe String
    , stepRuns : List StepRun
    }


type alias RunDetail =
    { run : Run
    , steps : List Step
    }


type alias GraphNode =
    { id : String
    , executor : String
    , layer : Int
    , foreach : Bool
    }


type alias GraphEdge =
    { from : String
    , to : String
    , implied : Bool
    }


type alias Graph =
    { run : String
    , workflow : String
    , nodes : List GraphNode
    , edges : List GraphEdge
    }


type alias StepRunDetail =
    { key : String
    , status : String
    , attempt : Int
    , reason : Maybe String
    , cardTokens : Int
    , promptTokens : Int
    }


type alias CardItem =
    { key : String
    , tier : Maybe Int
    , score : Maybe Float
    , reason : Maybe String
    }


{-| The content of `mnemo orchestrate status --json`, plus the `digest` a
console route adds. The command has no field for the workflow of a run, its
cap of runs or a due time of its own; the page joins the workflow from
`/api/runs` and shows a due time only when the reason carries it.
-}
type alias Orchestrator =
    { live : Bool
    , lastHeartbeat : Maybe String
    , sequence : Maybe Int
    , held : Maybe Int
    , launched : Maybe Int
    , leftToPerson : Maybe Int
    , causes : List String
    , runs : List OrchestratorRun
    }


type alias OrchestratorRun =
    { run : String
    , status : String
    , word : String
    , reason : String
    , logFile : Maybe String
    }


{-| The content of a `/api/runs/<run>/proposal` answer: the summary of the
OpenSpec change the run works on. The console gives the summary sentence, the
Why, the What Changes, the new and modified capabilities, the task counts and
the source path. Every field is required, so a body that drops the summary or
one of the changes does not decode.
-}
type alias Proposal =
    { summary : String
    , why : String
    , whatChanges : List String
    , newCapabilities : List String
    , modifiedCapabilities : List String
    , tasksDone : Int
    , tasksOpen : Int
    , sourcePath : String
    }


tokensDecoder : Decoder (Maybe Tokens)
tokensDecoder =
    D.maybe
        (D.map2 Tokens
            (D.field "card" (D.maybe D.int))
            (D.field "prompt" (D.maybe D.int))
        )


sessionDecoder : Decoder Session
sessionDecoder =
    D.map4 Session
        (D.field "space" D.string)
        (D.field "spaces" (D.list D.string))
        (D.oneOf [ D.field "poll" D.int, D.field "poll_seconds" D.int, D.field "poll_interval" D.int ])
        (D.oneOf [ D.field "csrf" D.string, D.field "csrf_token" D.string ])


{-| The saved note and its tags, read back from the space's write answer.
-}
saveNoteDecoder : Decoder SavedNote
saveNoteDecoder =
    D.map2 SavedNote
        (D.field "note" (D.maybe D.string))
        (D.field "tags" (D.list D.string))


runDecoder : Decoder Run
runDecoder =
    D.map8 Run
        (D.field "key" D.string)
        (D.field "workflow" D.string)
        (D.field "status" D.string)
        (D.field "started" D.string)
        (D.maybe (D.field "ended" D.string))
        (D.field "step_runs" D.int)
        (D.field "waiting" D.int)
        (D.oneOf [ D.field "tokens" tokensDecoder, D.succeed Nothing ])


runsDecoder : Decoder (List D.Value)
runsDecoder =
    D.field "runs" (D.list D.value)


{-| The runs of a `/api/runs` answer, decoded run by run: a run that does not
decode is left out, the others kept, the first decode error saved, and the
count of the runs left out. It is pure, so it is tested without HTTP.
-}
decodeRuns : List D.Value -> { runs : List Run, skipped : Int, firstError : Maybe String }
decodeRuns values =
    let
        results =
            List.map (D.decodeValue runDecoder) values

        kept =
            List.concatMap
                (\result ->
                    case result of
                        Ok run ->
                            [ run ]

                        Err _ ->
                            []
                )
                results

        errors =
            List.concatMap
                (\result ->
                    case result of
                        Ok _ ->
                            []

                        Err err ->
                            [ D.errorToString err ]
                )
                results
    in
    { runs = kept
    , skipped = List.length errors
    , firstError = errors |> List.head
    }


stepRunDecoder : Decoder StepRun
stepRunDecoder =
    D.map7 StepRun
        (D.field "key" D.string)
        (D.maybe (D.field "item" D.int))
        (D.field "attempt" D.int)
        (D.field "status" D.string)
        (D.maybe (D.field "reason" D.string))
        (D.field "started" D.string)
        (D.maybe (D.field "ended" D.string))


stepDecoder : Decoder Step
stepDecoder =
    D.map4 Step
        (D.field "id" D.string)
        (D.field "status" D.string)
        (D.maybe (D.field "reason" D.string))
        (D.field "step_runs" (D.list stepRunDecoder))


runDetailDecoder : Decoder RunDetail
runDetailDecoder =
    D.map2 RunDetail
        (D.field "run" runDecoder)
        (D.field "steps" (D.list stepDecoder))


graphNodeDecoder : Decoder GraphNode
graphNodeDecoder =
    D.map4 GraphNode
        (D.field "id" D.string)
        (D.field "executor" D.string)
        (D.field "layer" D.int)
        (D.field "foreach" D.bool)


graphEdgeDecoder : Decoder GraphEdge
graphEdgeDecoder =
    D.map3 GraphEdge
        (D.field "from" D.string)
        (D.field "to" D.string)
        (D.field "implied" D.bool)


graphDecoder : Decoder Graph
graphDecoder =
    D.map4 Graph
        (D.field "run" D.string)
        (D.field "workflow" D.string)
        (D.field "nodes" (D.list graphNodeDecoder))
        (D.field "edges" (D.list graphEdgeDecoder))


stepRunDetailDecoder : Decoder StepRunDetail
stepRunDetailDecoder =
    D.map6 StepRunDetail
        (D.field "key" D.string)
        (D.field "status" D.string)
        (D.field "attempt" D.int)
        (D.maybe (D.field "reason" D.string))
        (D.oneOf [ D.field "card_tokens" D.int, D.succeed 0 ])
        (D.oneOf [ D.field "prompt_tokens" D.int, D.succeed 0 ])


cardItemDecoder : Decoder CardItem
cardItemDecoder =
    D.map4 CardItem
        (D.field "key" D.string)
        (D.maybe (D.field "tier" D.int))
        (D.maybe (D.field "score" D.float))
        (D.maybe (D.field "reason" D.string))


orchestratorRunDecoder : Decoder OrchestratorRun
orchestratorRunDecoder =
    D.map5 OrchestratorRun
        (D.field "run" D.string)
        (D.field "status" D.string)
        (D.field "word" D.string)
        (D.field "reason" D.string)
        (D.maybe (D.field "log_file" D.string))


orchestratorDecoder : Decoder Orchestrator
orchestratorDecoder =
    D.map8 Orchestrator
        (D.field "live" D.bool)
        (D.maybe (D.field "last_heartbeat" D.string))
        (D.maybe (D.field "sequence" D.int))
        (D.maybe (D.field "held" D.int))
        (D.maybe (D.field "launched" D.int))
        (D.maybe (D.field "left_to_person" D.int))
        (D.field "causes" (D.list D.string))
        (D.field "runs" (D.list orchestratorRunDecoder))


{-| The proposal of a run's change, read once. Every field is strict: the summary
and the What Changes are the parts a validator decides on, so a body that drops
either does not decode. The capabilities, the task counts and the source path
are nested under `capabilities`, `tasks` and `paths`, not flat.
-}
proposalDecoder : Decoder Proposal
proposalDecoder =
    D.map8 Proposal
        (D.field "summary" D.string)
        (D.field "why" D.string)
        (D.field "what_changes" (D.list D.string))
        (D.at [ "capabilities", "new" ] (D.list D.string))
        (D.at [ "capabilities", "modified" ] (D.list D.string))
        (D.at [ "tasks", "done" ] D.int)
        (D.at [ "tasks", "open" ] D.int)
        (D.at [ "paths", "proposal" ] D.string)
