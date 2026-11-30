module Mnemo.Decode exposing
    ( Card
    , CardItem
    , Controls
    , HeldRun
    , Orchestrators
    , Graph
    , GraphEdge
    , GraphNode
    , Orchestrator
    , OrchestratorRun
    , SavedNote
    , WriteOutcome(..)
    , Run
    , RunDetail
    , Session
    , Step
    , StepRun
    , StepRunDetail
    , Tokens
    , cardDecoder
    , cardItemDecoder
    , decodeRuns
    , graphDecoder
    , heldRunDecoder
    , orchestratorsDecoder
    , orchestratorDecoder
    , runDecoder
    , runDetailDecoder
    , saveNoteDecoder
    , runsDecoder
    , sessionDecoder
    , stepRunDetailDecoder
    , writeOutcomeDecoder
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


{-| One configured orchestrator of `GET /api/orchestrators`, across all the
spaces the console serves. It carries the identity of the orchestrator and its
space, the run processes it holds now (`holding`), and the three writes the
console offers for it (`controls`).
-}
type alias Card =
    { name : String
    , space : String
    , directory : String
    , live : Bool
    , pid : Maybe Int
    , host : Maybe String
    , lastHeartbeat : Maybe String
    , sequence : Maybe Int
    , held : Maybe Int
    , launched : Maybe Int
    , leftToPerson : Maybe Int
    , causes : List String
    , restarts : Maybe Int
    , lastExit : Maybe String
    , log : Maybe String
    , workflows : List String
    , controls : Controls
    , holding : List HeldRun
    }


{-| The three writes an orchestrator card offers. A control the console does
not offer is never shown.
-}
type alias Controls =
    { start : Bool
    , stop : Bool
    , beat : Bool
    }


{-| One run process an orchestrator holds now, one row of the held-run table.
-}
type alias HeldRun =
    { run : String
    , workflow : String
    , space : String
    , pid : Maybe Int
    , host : Maybe String
    , since : String
    , what : String
    }


{-| The whole answer of `GET /api/orchestrators`: the digest the page compares
so an unchanged answer replaces nothing, and the configured orchestrators.
-}
type alias Orchestrators =
    { digest : Maybe String
    , cards : List Card
    }


{-| What the console answered to one of Start, Stop or Beat now: the record it
holds with the orchestrator's new state, or its refusal with the decision.
-}
type WriteOutcome
    = Recorded Card String
    | Refused String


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


controlsDecoder : Decoder Controls
controlsDecoder =
    D.map3 Controls
        (D.field "start" D.bool)
        (D.field "stop" D.bool)
        (D.field "beat" D.bool)


heldRunDecoder : Decoder HeldRun
heldRunDecoder =
    D.map7 HeldRun
        (D.field "run" D.string)
        (D.field "workflow" D.string)
        (D.field "space" D.string)
        (D.maybe (D.field "pid" D.int))
        (D.maybe (D.field "host" D.string))
        (D.field "since" D.string)
        (D.field "what" D.string)


{-| The identity of a card, the fields used to look it up and to say which
space it is on.
-}
type alias CardIdentity =
    { name : String
    , space : String
    , directory : String
    , live : Bool
    }


type alias CardDetails =
    { pid : Maybe Int
    , host : Maybe String
    , lastHeartbeat : Maybe String
    , sequence : Maybe Int
    , held : Maybe Int
    , launched : Maybe Int
    , leftToPerson : Maybe Int
    , causes : List String
    }


type alias CardMeta =
    { restarts : Maybe Int
    , lastExit : Maybe String
    , log : Maybe String
    , workflows : List String
    , controls : Controls
    , holding : List HeldRun
    }


cardIdentityDecoder : Decoder CardIdentity
cardIdentityDecoder =
    D.map4 CardIdentity
        (D.field "name" D.string)
        (D.field "space" D.string)
        (D.field "directory" D.string)
        (D.field "live" D.bool)


cardDetailsDecoder : Decoder CardDetails
cardDetailsDecoder =
    D.map8 CardDetails
        (D.maybe (D.field "pid" D.int))
        (D.maybe (D.field "host" D.string))
        (D.maybe (D.field "last_heartbeat" D.string))
        (D.maybe (D.field "sequence" D.int))
        (D.maybe (D.field "held" D.int))
        (D.maybe (D.field "launched" D.int))
        (D.maybe (D.field "left_to_person" D.int))
        (D.field "causes" (D.list D.string))


cardMetaDecoder : Decoder CardMeta
cardMetaDecoder =
    D.map6 CardMeta
        (D.maybe (D.field "restarts" D.int))
        (D.maybe (D.field "last_exit" D.string))
        (D.maybe (D.field "log" D.string))
        (D.field "workflows" (D.list D.string))
        (D.field "controls" controlsDecoder)
        (D.field "holding" (D.list heldRunDecoder))


makeCard : CardIdentity -> CardDetails -> CardMeta -> Card
makeCard identity details meta =
    { name = identity.name
    , space = identity.space
    , directory = identity.directory
    , live = identity.live
    , pid = details.pid
    , host = details.host
    , lastHeartbeat = details.lastHeartbeat
    , sequence = details.sequence
    , held = details.held
    , launched = details.launched
    , leftToPerson = details.leftToPerson
    , causes = details.causes
    , restarts = meta.restarts
    , lastExit = meta.lastExit
    , log = meta.log
    , workflows = meta.workflows
    , controls = meta.controls
    , holding = meta.holding
    }


cardDecoder : Decoder Card
cardDecoder =
    D.map3 makeCard cardIdentityDecoder cardDetailsDecoder cardMetaDecoder


orchestratorsDecoder : Decoder Orchestrators
orchestratorsDecoder =
    D.map2 Orchestrators
        (D.maybe (D.field "digest" D.string))
        (D.field "orchestrators" (D.list cardDecoder))


{-| The answer of a Start, Stop or Beat now. A `200` carries the console's
record and the orchestrator's new state; a refusal carries its decision. `Api`
maps the HTTP status to the outcome, so a `401` never reaches this decoder.
-}
writeOutcomeDecoder : Decoder WriteOutcome
writeOutcomeDecoder =
    D.oneOf
        [ D.map2 Recorded
            (D.field "orchestrator" cardDecoder)
            (D.field "recorded" D.string)
        , D.map Refused (D.field "decision" D.string)
        ]
