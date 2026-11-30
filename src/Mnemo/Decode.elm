module Mnemo.Decode exposing
    ( AnswerField
    , CardItem
    , Decision
    , DecisionKind(..)
    , Graph
    , GraphEdge
    , GraphNode
    , Launch
    , Orchestrator
    , OrchestratorRun
    , Refusal
    , SavedNote
    , Schema

    , StartAnswer
    , Run
    , RunDetail
    , Session
    , Step
    , StepRun
    , StepRunDetail
    , Tokens
    , WorkflowEntry
    , Write
    , cardItemDecoder
    , decisionDecoder
    , decodeRuns
    , fieldsForSchema
    , inboxDecoder
    , graphDecoder
    , orchestratorDecoder
    , refusalDecoder
    , runDecoder
    , runDetailDecoder
    , saveNoteDecoder
    , startAnswerDecoder
    , runsDecoder
    , sessionDecoder
    , stepDecoder
    , stepRunDetailDecoder
    , workflowDecoder
    , workflowsDecoder
    , writeDecoder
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
    , gate : Maybe Decision
    }


type alias RunDetail =
    { run : Run
    , steps : List Step
    }


{-| A workflow the console may start, one per `console.startable` entry, in
the configuration order `GET /api/workflows` gives them. `available` is the
console's verdict; when it is false the `reason` says why, so the page says
before a start what the console would refuse. The `params` are the declared
parameters of the imported workflow; an unavailable workflow has none to
start from.
-}
type alias WorkflowEntry =
    { workflow : String
    , description : Maybe String
    , params : List String
    , available : Bool
    , reason : Maybe String
    }


{-| The launch a start `202` records alongside the run: the process `pid` the
console queued it into, and the log it writes to, when the console names one.
-}
type alias Launch =
    { pid : Int
    , log : Maybe String
    }


{-| The `202` answer of `POST /api/runs`: the run object of `/api/runs/<run>`,
its steps, and its `launch`. The steps let the thread open on the run the
console accepted without a second read.
-}
type alias StartAnswer =
    { run : Run
    , steps : List Step
    , launch : Launch
    }


{-| A start refusal. Every status carries a `message` the page shows; a `409`
also names the live run that won, as `key`, and a `503` keeps the stored run,
still `queued`, as `run`.
-}
type alias Refusal =
    { status : Int
    , message : String
    , key : Maybe String
    , run : Maybe Run
    }


{-| What a write of a question or a gate recorded: the status the console
answered, its message when it says one, and the author and time it recorded.
A `409` names the decision that won and its author; a `422` carries the
console's message.
-}
type alias Write =
    { status : Int
    , message : String
    , author : Maybe String
    , time : Maybe String
    }


{-| Whether a gate the run waits on is a question, answered from a schema, or
an approval. -}
type DecisionKind
    = Question
    | Approval


{-| A JSON schema of the answer form of a question: the fields it declares, as
names mapped to their own schema, the names the schema requires, and the
element type of an array field. A gate with no answer form has a `null`
schema, shown as the empty schema.

`Schema` is a `type`, not an alias: a property of an object schema is itself a
schema, and Elm refuses a cycle of aliases.
-}
type Schema
    = Schema
        { type_ : String
        , properties : List ( String, Schema )
        , required : List String
        , itemType : Maybe String
        }


{-| The type a schema declares, `"object"` when it declares none. -}
schemaType : Schema -> String
schemaType (Schema details) =
    details.type_


{-| The properties an object schema declares, in the order the console gives
them. -}
schemaProperties : Schema -> List ( String, Schema )
schemaProperties (Schema details) =
    details.properties


{-| The names the schema requires of an answer. -}
schemaRequired : Schema -> List String
schemaRequired (Schema details) =
    details.required


{-| A field of the answer form, drawn from a schema: its name, a label, and
whether the schema requires it. -}
type alias AnswerField =
    { name : String
    , label : String
    , required : Bool
    }


{-| A question or a gate a run waits on, in the thread, with the write route
identifiers. `kind` is a question or an approval; a question carries the
answer `schema`, an approval a `null` one. The `prompt` is the ask the thread
shows. `step` and `step_run` are the console's write-route identifiers.
-}
type alias Decision =
    { kind : DecisionKind
    , prompt : String
    , schema : Schema
    , step : String
    , stepRun : String
    , item : Maybe Int
    , since : Maybe String
    , run : String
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
    , output : Maybe String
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
    D.map5 Step
        (D.field "id" D.string)
        (D.field "status" D.string)
        (D.maybe (D.field "reason" D.string))
        (D.field "step_runs" (D.list stepRunDecoder))
        (D.maybe decisionDecoder)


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
    D.map7 StepRunDetail
        (D.field "key" D.string)
        (D.field "status" D.string)
        (D.field "attempt" D.int)
        (D.maybe (D.field "reason" D.string))
        (D.oneOf [ D.field "card_tokens" D.int, D.succeed 0 ])
        (D.oneOf [ D.field "prompt_tokens" D.int, D.succeed 0 ])
        (D.oneOf [ D.map Just (D.field "output" D.string), D.succeed Nothing ])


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


{-| A workflow the console may start, as `GET /api/workflows` gives it. The
answer carries the list under `workflows` and a `digest`; a console that
answers a bare list still decodes, so the page does not depend on the wrapper.
-}
workflowDecoder : Decoder WorkflowEntry
workflowDecoder =
    D.map5 WorkflowEntry
        (D.field "workflow" D.string)
        (D.maybe (D.field "description" D.string))
        (D.oneOf [ D.field "params" (D.list D.string), D.succeed [] ])
        (D.oneOf [ D.field "available" D.bool, D.succeed False ])
        (D.maybe (D.field "reason" D.string))


workflowsDecoder : Decoder (List WorkflowEntry)
workflowsDecoder =
    D.oneOf
        [ D.field "workflows" (D.list workflowDecoder)
        , D.list workflowDecoder
        ]


{-| The `launch` a start `202` records with the run. -}
launchDecoder : Decoder Launch
launchDecoder =
    D.map2 Launch
        (D.field "pid" D.int)
        (D.maybe (D.field "log" D.string))


{-| The `202` answer of `POST /api/runs`: the run, its steps and its launch.
A console that omits `steps` still decodes the run and the launch.
-}
startAnswerDecoder : Decoder StartAnswer
startAnswerDecoder =
    D.map3 StartAnswer
        (D.field "run" runDecoder)
        (D.oneOf [ D.field "steps" (D.list stepDecoder), D.succeed [] ])
        (D.field "launch" launchDecoder)


{-| A start refusal, decoded from the body of any `4xx`/`5xx` answer: the
`status` the page read, the `message` it shows (the console's `error` field),
the live run that won on `409` as `key`, and the stored run still `queued` on
`503` as `run`.
-}
refusalDecoder : Decoder Refusal
refusalDecoder =
    D.map4 Refusal
        (D.oneOf [ D.field "status" D.int, D.succeed 0 ])
        (D.oneOf [ D.field "error" D.string, D.field "message" D.string, D.succeed "" ])
        (D.maybe (D.field "key" D.string))
        (D.maybe (D.field "run" runDecoder))


{-| A JSON schema of the answer form of a question or the null schema of an
approval, decoded lazily so a property of a schema can be another schema. The
`type` defaults to `object`, the `required` list to empty, the `properties`
map to empty, and a missing `item_type` to `null`. -}
schemaFrom : String -> List String -> List ( String, Schema ) -> Maybe String -> Schema
schemaFrom type_ required properties itemType =
    Schema { type_ = type_, required = required, properties = properties, itemType = itemType }


schemaDecoder : Decoder Schema
schemaDecoder =
    D.lazy
        (\_ ->
            D.map4 schemaFrom
                (D.oneOf [ D.field "type" D.string, D.succeed "object" ])
                (D.oneOf [ D.field "required" (D.list D.string), D.succeed [] ])
                (D.oneOf
                    [ D.field "properties" (D.keyValuePairs schemaDecoder)
                    , D.succeed []
                    ]
                )
                (D.field "item_type" D.string |> D.maybe)
        )


decisionDecoder : Decoder Decision
decisionDecoder =
    D.map8 Decision
        kindDecoder
        (D.field "prompt" D.string)
        (D.oneOf [ D.field "schema" (D.maybe schemaDecoder), D.succeed Nothing ]
            |> D.map (Maybe.withDefault emptySchema)
        )
        (D.field "step" D.string)
        (D.field "step_run" D.string)
        (D.maybe (D.field "item" D.int))
        (D.maybe (D.field "since" D.string))
        (D.field "run" D.string)


{-| The waiting questions and approvals of the space, as `GET /api/inbox`
gives them under `inbox`. The thread keeps the items whose `run` is the run it
follows.
-}
inboxDecoder : Decoder (List Decision)
inboxDecoder =
    D.field "inbox" (D.list decisionDecoder)


{-| The answer of a question or gate write: what it recorded. The console
carries the refusal's text in `error`; a conflict also carries the decision
that won under `recorded`.
-}
writeDecoder : Decoder Write
writeDecoder =
    D.map4 Write
        (D.oneOf [ D.field "status" D.int, D.succeed 0 ])
        (D.oneOf [ D.field "error" D.string, D.field "message" D.string, D.succeed "" ])
        (D.oneOf
            [ D.field "author" D.string |> D.map Just
            , D.at [ "recorded", "author" ] D.string |> D.map Just
            , D.succeed Nothing
            ]
        )
        (D.oneOf
            [ D.field "time" D.string |> D.map Just
            , D.at [ "recorded", "time" ] D.string |> D.map Just
            , D.succeed Nothing
            ]
        )


kindDecoder : Decoder DecisionKind
kindDecoder =
    D.field "kind" D.string
        |> D.map
            (\kind ->
                if kind == "question" then
                    Question

                else
                    Approval
            )


emptySchema : Schema
emptySchema =
    Schema { type_ = "object", properties = [], required = [], itemType = Nothing }


{-| The answer form of a question, one field per schema property the person
can fill: a string property, an array of strings, or an object's own string
properties, each marked required when the schema requires it. -}
fieldsForSchema : Schema -> List AnswerField
fieldsForSchema schema =
    List.concatMap
        (\(name, fieldSchema) ->
            let
                required = List.member name (schemaRequired schema)
            in
            case fieldSchema of
                Schema _ ->
                    case schemaType fieldSchema of
                        "string" -> [ AnswerField name (humanize name) required ]
                        "array" -> [ AnswerField name (humanize name) required ]
                        _ -> []
        )
        (schemaProperties schema)


humanize : String -> String
humanize name =
    let
        spaced =
            name
                |> String.replace "_" " "
                |> String.replace "-" " "
    in
    case String.uncons spaced of
        Just ( first, rest ) ->
            String.cons (Char.toUpper first) rest

        Nothing ->
            spaced
