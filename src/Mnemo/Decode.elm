module Mnemo.Decode exposing
    ( AnswerField
    , ApprovalRefusal
    , Board
    , Card
    , CardItem
    , Changes(..)
    , Decision
    , DecisionKind(..)
    , DeclaredApproval
    , Deliveries
    , Delivery
    , DeliveryEvent
    , DeliveryStep
    , EvidenceCheck
    , Given
    , Grant
    , Graph
    , GraphEdge
    , GraphNode
    , Heartbeat
    , HeldRun
    , Holder
    , LastExit
    , Launch
    , Orchestrator
    , OrchestratorRun
    , Orchestrators
    , Proposal
    , PullRequest
    , Refusal
    , Run
    , RunDetail
    , SavedNote
    , Schema
    , Session
    , SpaceCounts
    , SpaceEntry
    , SpaceList
    , StartAnswer
    , Step
    , StepRun
    , StepRunDetail
    , StepRunLog
    , Tokens
    , Trace
    , TraceCall
    , TraceMessage
    , TraceSummary
    , TraceToolCall
    , Transcript
    , Turn
    , TurnKind(..)
    , WorkflowEntry
    , Write
    , WriteOutcome(..)
    , apiVersionMismatch
    , approvalRefusalFrom
    , approvalsDecoder
    , boardDecoder
    , cardDecoder
    , cardItemDecoder
    , decisionDecoder
    , decodeCards
    , decodeRuns
    , deliveriesDecoder
    , deliveryDecoder
    , expectedApiVersion
    , fieldsForSchema
    , grantDecoder
    , graphDecoder
    , heldRunDecoder
    , inboxDecoder
    , launchDecoder
    , orchestratorDecoder
    , orchestratorsDecoder
    , proposalDecoder
    , pullRequestDecoder
    , refusalDecoder
    , runDecoder
    , runDetailDecoder
    , runsDecoder
    , saveNoteDecoder
    , sessionDecoder
    , spaceListDecoder
    , startAnswerDecoder
    , stepDecoder
    , stepRunDetailDecoder
    , traceDecoder
    , transcriptDecoder
    , workflowDecoder
    , workflowsDecoder
    , writeDecoder
    , writeOutcomeDecoder
    )

{-| The shapes of the console's `/api` routes (`mnemo-console-in-studio` and
`console-spaces`). Every decoder is total: a missing or renamed field is an
error, so the tests fail when the fixtures move. The run list decodes run by
run, so one bad run leaves the others.
-}

import Json.Decode as D exposing (Decoder)
import Json.Encode as E


type alias Tokens =
    { card : Maybe Int
    , prompt : Maybe Int
    }


type alias Session =
    { space : String
    , spaces : List String
    , poll : Int
    , csrf : String
    , apiVersion : Maybe Int
    }


{-| The console's answer to the note's write on a space (`POST /api/session/space`): the saved
note and its tags. The write answers `200` with the saved values.
-}
type alias SavedNote =
    { note : Maybe String
    , tags : List String
    }


{-| A run the console lists (`GET /api/runs`): its key, workflow, status,
times, the step-run and waiting counts and the token totals it reports. The
`params` are the workflow parameters the console adds later, as the key/value
pairs the order gives; absent here they decode to `Nothing` and the name rules
that take a parameter fall through.
-}
type alias Run =
    { key : String
    , workflow : String
    , status : String
    , started : String
    , ended : Maybe String
    , stepRuns : Int
    , waiting : Int
    , tokens : Maybe Tokens
    , params : Maybe (List ( String, String ))
    , stoppedBy : Maybe String
    , held : Bool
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
an approval.
-}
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


{-| The type a schema declares, `"object"` when it declares none.
-}
schemaType : Schema -> String
schemaType (Schema details) =
    details.type_


{-| The properties an object schema declares, in the order the console gives
them.
-}
schemaProperties : Schema -> List ( String, Schema )
schemaProperties (Schema details) =
    details.properties


{-| The names the schema requires of an answer.
-}
schemaRequired : Schema -> List String
schemaRequired (Schema details) =
    details.required


{-| A field of the answer form, drawn from a schema: its name, a label, and
whether the schema requires it.
-}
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


{-| A step run as `/api/step-runs/<step-run>` answers it. `output` keeps the
reading the thread and the pull request link rely on (a JSON string output);
`outputText` is the whole output as the panel shows it: a string as its text,
any other value pretty-printed. `page` is the console's step-run page, and
`trace` what that page holds; both are absent from a console older than
`console-step-run-links`. `traceId` (32 hex), `spanId` (16 hex) and
`grafanaUrl` come with `console-trace-links`; an older console omits them, and
`grafanaUrl` is `null` when no Grafana template is set or Lens tracing is not
configured in the console's environment. The page checks `grafanaUrl` before it
makes a link of it.
-}
type alias StepRunDetail =
    { key : String
    , status : String
    , attempt : Int
    , reason : Maybe String
    , started : Maybe String
    , ended : Maybe String
    , cardTokens : Int
    , promptTokens : Int
    , output : Maybe String
    , outputText : Maybe String
    , page : Maybe String
    , trace : Maybe TraceSummary
    , traceId : Maybe String
    , spanId : Maybe String
    , grafanaUrl : Maybe String
    , log : Maybe StepRunLog
    , logPruned : Bool
    , grants : List Grant
    , evidenceChecks : List EvidenceCheck
    , changes : Maybe Changes
    }


{-| A check an evidence failure names (`evidence_checks` of a step run, console
API v3): its name, whether a failure of it is `transient` or `permanent`, and the
one remediation hint of a known check. An older console sends none; a bare string
is a check with only a name.
-}
type alias EvidenceCheck =
    { check : String
    , class : Maybe String
    , hint : Maybe String
    }


{-| What an interrupted attempt changed in the working tree (`changes` of a step
run, console API v3): the paths and their total, or why the console does not
know. `Nothing` on the step run means the attempt was not interrupted.
-}
type Changes
    = ChangesKnown { paths : List String, total : Int }
    | ChangesUnknown String


{-| A grant the step run lists: who asked for the new attempt, when, and the
note that said what to do differently.
-}
type alias Grant =
    { by : String
    , at : String
    , note : Maybe String
    }


{-| The raw output the step run recorded (`log` of `/api/step-runs/<step-run>`):
standard output and standard error, and whether each was cut.
-}
type alias StepRunLog =
    { stdout : String
    , stderr : String
    , stdoutTruncated : Bool
    , stderrTruncated : Bool
    }


{-| The summary of a step run's trace: its mode, the number of model and tool
calls, whether content was recorded, and why it is not shown when it is not.
-}
type alias TraceSummary =
    { mode : String
    , modelCalls : Int
    , toolCalls : Int
    , content : Bool
    , unavailable : Maybe String
    }


{-| The dialog a step run had with the model, read from the trace route: the
mode the console recorded, why the content is unavailable when it is, and the
model calls in order.
-}
type alias Trace =
    { key : String
    , mode : Maybe String
    , unavailable : Maybe String
    , calls : List TraceCall
    }


type alias TraceCall =
    { index : Int
    , messages : List TraceMessage
    , response : Maybe String
    , reasoning : Maybe String
    , toolCalls : List TraceToolCall
    }


type alias TraceMessage =
    { role : String
    , content : String
    }


type alias TraceToolCall =
    { id : Maybe String
    , name : String
    , arguments : Maybe String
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


{-| One item of `GET /api/orchestrators` (the `console-orchestrators`
contract): one per space the console serves. A space with no configured entry
has `name`, `directory`, `program`, `config`, `intervalSeconds`, `state` and
`restarts` at `Nothing` and `supervised` false. The lock holder and the last
heartbeat are nested records, `Nothing` when there is none.
-}
type alias Card =
    { space : String
    , name : Maybe String
    , directory : Maybe String
    , program : Maybe String
    , wrapper : List String
    , config : Maybe String
    , intervalSeconds : Maybe Int
    , supervised : Bool
    , live : Bool
    , holder : Maybe Holder
    , heartbeat : Maybe Heartbeat
    , state : Maybe String
    , restarts : Maybe Int
    , lastStart : Maybe String
    , lastExit : Maybe LastExit
    , nextStart : Maybe String
    , stoppedBy : Maybe String
    , log : Maybe String
    }


{-| The record of the orchestrator lock: who holds it and the writes the
console offers for it (`controls`, a subset of `stop` and `beat`).
-}
type alias Holder =
    { pid : Int
    , host : String
    , since : String
    , controls : List String
    }


{-| The last heartbeat of the space's orchestrator node.
-}
type alias Heartbeat =
    { at : String
    , sequence : Int
    , held : Int
    , launched : Int
    , leftToPerson : Int
    , causes : List String
    }


type alias LastExit =
    { code : Int
    , at : String
    }


{-| One run process held now, one row of the held-run table (`processes` of
the answer). A process with no readable lock has no `pid`, `host`, `since`
or `what`.
-}
type alias HeldRun =
    { run : String
    , workflow : String
    , space : String
    , pid : Maybe Int
    , host : Maybe String
    , since : Maybe String
    , what : Maybe String
    }


{-| The whole answer of `GET /api/orchestrators`: the digest the page compares
so an unchanged answer replaces nothing, the items that decoded, the held
runs, and how many items could not be read (with the first decode error). One
bad item never hides the others.
-}
type alias Orchestrators =
    { digest : Maybe String
    , cards : List Card
    , processes : List HeldRun
    , skipped : Int
    , firstError : Maybe String
    }


{-| What the console answered to one of Start, Stop or Beat now: the record it
holds with the orchestrator's new state, or its refusal with the decision.
-}
type WriteOutcome
    = Recorded Card String
    | Refused String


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


{-| Who gave an approval, and when.
-}
type alias Given =
    { by : String
    , at : String
    }


{-| One approval the catalogue declares. `gates` is the step it gates; `given`
is `null` until a person records it; `reached` is whether the delivery's
current step is the gated step or a later one. The list answer has no
`reached`, so the list decodes it as false.
-}
type alias DeclaredApproval =
    { id : String
    , label : String
    , gates : String
    , given : Maybe Given
    , reached : Bool
    }


{-| One pull request the GitHub sync linked to a delivery
(`console-delivery-links-spaces`). `url` is the link the console serves: the
stored URL, or the GitHub URL it built from an `owner/name` repository;
`Nothing` when the console knows neither, and the page then shows the pull
request as text. The page never builds a URL itself.
-}
type alias PullRequest =
    { repo : String
    , number : Int
    , title : String
    , state : String
    , merged : Bool
    , url : Maybe String
    }


{-| One delivery of the space, the line `mnemo delivery status --json` prints,
with the approvals the catalogue declares. `workflow` names the delivery (the
issue); `linear` is its Linear state, `Nothing` when Linear was never synced;
`current` is `Nothing` when every step is done. `pullRequests` holds the linked
pull requests with their links; a console that does not serve
`pull_requests` gives none, and the row shows `prs` as text.
-}
type alias Delivery =
    { workflow : String
    , linear : Maybe String
    , current : Maybe String
    , model : Maybe String
    , done : Int
    , total : Int
    , prs : List String
    , blockers : List String
    , approvals : List DeclaredApproval
    , pullRequests : List PullRequest
    }


{-| The `GET /api/deliveries` answer: every delivery of the selected space,
with the digest the page compares so an unchanged answer replaces nothing.
-}
type alias Deliveries =
    { digest : Maybe String
    , deliveries : List Delivery
    }


{-| One row of a delivery board: a step or a gate, in board order. `current`
is the step the delivery stands at; a gate has `gate` true.
-}
type alias DeliveryStep =
    { id : String
    , title : String
    , state : String
    , gate : Bool
    , current : Bool
    }


{-| One delivery event, newest first. A step's approval is stored under the
gated step, so `step` is the step the event is stored under, `summary` names
the approval, and `by` is the person when the event has one. `evidence` is the
event's evidence texts and `pr` the pull request it names; a console that does
not serve them gives none.
-}
type alias DeliveryEvent =
    { step : String
    , kind : String
    , summary : String
    , by : Maybe String
    , at : String
    , evidence : List String
    , pr : Maybe Int
    }


{-| The board of one delivery: its steps and gates in order, its blockers, its
approvals with whether the delivery has reached the gated step, and its last
events. An approval given is shown once, with its author and time.
-}
type alias Board =
    { workflow : String
    , current : Maybe String
    , blockers : List String
    , steps : List DeliveryStep
    , approvals : List DeclaredApproval
    , events : List DeliveryEvent
    , digest : Maybe String
    , done : Maybe Int
    , total : Maybe Int
    , pullRequests : List PullRequest
    , changes : List String
    }


{-| What one space holds, as `GET /api/spaces` counts it.
-}
type alias SpaceCounts =
    { nodes : Int
    , runs : Int
    , waiting : Int
    , failed : Int
    , deliveries : Int
    , lastActivity : Maybe String
    }


{-| One space of the memory graph: whether this console serves it (only a
served space can be selected), whether the session selected it, its counts
(`Nothing` when the console could not read them) and, for a space that is not
served, the console's hint to serve it.
-}
type alias SpaceEntry =
    { space : String
    , served : Bool
    , selected : Bool
    , counts : Maybe SpaceCounts
    , hint : Maybe String
    }


{-| The `GET /api/spaces` answer: every space the memory graph holds, and the
reason the counts could not be read, if they could not.
-}
type alias SpaceList =
    { spaces : List SpaceEntry
    , error : Maybe String
    , digest : Maybe String
    }


{-| What a refused approval says: the status the page read, the console's
message, who gave it first on a `409`, and the declared approvals on a `404`.
-}
type alias ApprovalRefusal =
    { status : Int
    , message : String
    , given : Maybe Given
    , declared : List String
    }


tokensDecoder : Decoder (Maybe Tokens)
tokensDecoder =
    D.maybe
        (D.map2 Tokens
            (D.field "card" (D.maybe D.int))
            (D.field "prompt" (D.maybe D.int))
        )


{-| The console API version this studio was written for: the `api_version` of the
`mnemo/test/fixtures/console-api/manifest.json` recorded in
`dev-stack/console-api-manifest.json`. `.scripts/fixture-drift-check.sh` fails when the two
differ, so a manifest bump and this constant move together.
-}
expectedApiVersion : Int
expectedApiVersion =
    4


{-| The muted line for a console whose `api_version` is not the one the studio expects.
A console that does not say (`Nothing`, an older build) shows nothing.
-}
apiVersionMismatch : Maybe Int -> Maybe String
apiVersionMismatch seen =
    case seen of
        Just version ->
            if version == expectedApiVersion then
                Nothing

            else
                Just
                    ("console API v"
                        ++ String.fromInt version
                        ++ ", the studio expects v"
                        ++ String.fromInt expectedApiVersion
                    )

        Nothing ->
            Nothing


sessionDecoder : Decoder Session
sessionDecoder =
    D.map5 Session
        (D.field "space" D.string)
        (D.field "spaces" (D.list D.string))
        (D.oneOf [ D.field "poll" D.int, D.field "poll_seconds" D.int, D.field "poll_interval" D.int ])
        (D.oneOf [ D.field "csrf" D.string, D.field "csrf_token" D.string ])
        (D.maybe (D.field "api_version" D.int))


{-| The saved note and its tags, read back from the space's write answer.
-}
saveNoteDecoder : Decoder SavedNote
saveNoteDecoder =
    D.map2 SavedNote
        (D.field "note" (D.maybe D.string))
        (D.field "tags" (D.list D.string))


runDecoder : Decoder Run
runDecoder =
    D.map4
        (\run params stoppedBy held -> { run | params = params, stoppedBy = stoppedBy, held = held })
        (D.map8
            (\key workflow status started ended stepRuns waiting tokens ->
                { key = key
                , workflow = workflow
                , status = status
                , started = started
                , ended = ended
                , stepRuns = stepRuns
                , waiting = waiting
                , tokens = tokens
                , params = Nothing
                , stoppedBy = Nothing
                , held = False
                }
            )
            (D.field "key" D.string)
            (D.field "workflow" D.string)
            (D.field "status" D.string)
            (D.field "started" D.string)
            (D.maybe (D.field "ended" D.string))
            (D.field "step_runs" D.int)
            (D.field "waiting" D.int)
            (D.oneOf [ D.field "tokens" tokensDecoder, D.succeed Nothing ])
        )
        (D.maybe (D.field "params" (D.keyValuePairs D.string)))
        (D.oneOf [ D.field "stopped_by" (D.nullable D.string), D.succeed Nothing ])
        (D.oneOf [ D.at [ "process", "held" ] D.bool, D.succeed False ])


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
    D.map3
        (\detail ( traceId, spanId, grafanaUrl ) ( checks, changes ) ->
            { detail
                | traceId = traceId
                , spanId = spanId
                , grafanaUrl = grafanaUrl
                , evidenceChecks = checks
                , changes = changes
            }
        )
        stepRunBaseDecoder
        (D.map3 (\a b c -> ( a, b, c ))
            (optionalString "trace_id")
            (optionalString "span_id")
            (optionalString "grafana_url")
        )
        (D.map2 Tuple.pair
            (D.oneOf [ D.field "evidence_checks" (D.list evidenceCheckDecoder), D.succeed [] ])
            (D.oneOf [ D.field "changes" (D.nullable changesDecoder), D.succeed Nothing ])
        )


evidenceCheckDecoder : Decoder EvidenceCheck
evidenceCheckDecoder =
    D.oneOf
        [ D.map (\name -> { check = name, class = Nothing, hint = Nothing }) D.string
        , D.map3 EvidenceCheck
            (D.field "check" D.string)
            (optionalString "class")
            (optionalString "hint")
        ]


{-| `{known: true, total, paths}` or `{known: false, reason}`. Tolerant: a missing
`total` is the number of paths, a missing `reason` says so, and a shape that is
neither is no changes at all.
-}
changesDecoder : Decoder Changes
changesDecoder =
    D.field "known" D.bool
        |> D.andThen
            (\known ->
                if known then
                    D.map2 (\paths total -> ChangesKnown { paths = paths, total = Maybe.withDefault (List.length paths) total })
                        (D.oneOf [ D.field "paths" (D.list D.string), D.succeed [] ])
                        (D.oneOf [ D.field "total" (D.nullable D.int), D.succeed Nothing ])

                else
                    D.map ChangesUnknown
                        (D.oneOf [ D.field "reason" D.string, D.succeed "no reason given" ])
            )


optionalString : String -> Decoder (Maybe String)
optionalString name =
    D.oneOf [ D.field name (D.nullable D.string), D.succeed Nothing ]


stepRunBaseDecoder : Decoder StepRunDetail
stepRunBaseDecoder =
    D.map8
        (\detail outputText page trace ( started, ended ) log pruned grants ->
            { detail | outputText = outputText, page = page, trace = trace, started = started, ended = ended, log = log, logPruned = pruned, grants = grants }
        )
        (D.map7
            (\key status attempt reason cardTokens promptTokens output ->
                { key = key
                , status = status
                , attempt = attempt
                , reason = reason
                , started = Nothing
                , ended = Nothing
                , cardTokens = cardTokens
                , promptTokens = promptTokens
                , output = output
                , outputText = Nothing
                , page = Nothing
                , trace = Nothing
                , traceId = Nothing
                , spanId = Nothing
                , grafanaUrl = Nothing
                , log = Nothing
                , logPruned = False
                , grants = []
                , evidenceChecks = []
                , changes = Nothing
                }
            )
            (D.field "key" D.string)
            (D.field "status" D.string)
            (D.field "attempt" D.int)
            (D.maybe (D.field "reason" D.string))
            (D.oneOf [ D.field "card_tokens" D.int, D.succeed 0 ])
            (D.oneOf [ D.field "prompt_tokens" D.int, D.succeed 0 ])
            (D.oneOf [ D.map Just (D.field "output" D.string), D.succeed Nothing ])
        )
        (D.oneOf [ D.field "output" outputTextDecoder, D.succeed Nothing ])
        (D.oneOf [ D.field "page" (D.nullable D.string), D.succeed Nothing ])
        (D.oneOf [ D.field "trace" (D.nullable traceSummaryDecoder), D.succeed Nothing ])
        (D.map2 Tuple.pair
            (D.oneOf [ D.field "started" (D.nullable D.string), D.succeed Nothing ])
            (D.oneOf [ D.field "ended" (D.nullable D.string), D.succeed Nothing ])
        )
        (D.oneOf [ D.field "log" (D.nullable stepRunLogDecoder), D.succeed Nothing ])
        (D.oneOf [ D.field "log_pruned" D.bool, D.succeed False ])
        (D.oneOf [ D.field "grants" (D.list grantDecoder), D.succeed [] ])


grantDecoder : Decoder Grant
grantDecoder =
    D.map3 Grant
        (D.field "by" D.string)
        (D.field "at" D.string)
        (D.oneOf [ D.field "note" (D.nullable D.string), D.succeed Nothing ])


{-| The trace route's answer. Fields the page does not know are ignored and a
missing optional field is absent; the calls keep the console's order.
-}
traceDecoder : Decoder Trace
traceDecoder =
    D.map4 Trace
        (D.field "key" D.string)
        (D.oneOf [ D.field "mode" (D.nullable D.string), D.succeed Nothing ])
        (D.oneOf [ D.field "unavailable" (D.nullable D.string), D.succeed Nothing ])
        (D.oneOf [ D.field "calls" (D.list traceCallDecoder), D.succeed [] ])


traceCallDecoder : Decoder TraceCall
traceCallDecoder =
    D.map5 TraceCall
        (D.oneOf [ D.field "index" D.int, D.succeed 0 ])
        (D.oneOf [ D.field "messages" (D.list traceMessageDecoder), D.succeed [] ])
        (D.oneOf [ D.field "response" (D.nullable D.string), D.succeed Nothing ])
        (D.oneOf [ D.field "reasoning" (D.nullable D.string), D.succeed Nothing ])
        (D.oneOf [ D.field "tool_calls" (D.list traceToolCallDecoder), D.succeed [] ])


traceMessageDecoder : Decoder TraceMessage
traceMessageDecoder =
    D.map2 TraceMessage
        (D.oneOf [ D.field "role" D.string, D.succeed "" ])
        (D.oneOf [ D.field "content" D.string, D.succeed "" ])


traceToolCallDecoder : Decoder TraceToolCall
traceToolCallDecoder =
    D.map4 TraceToolCall
        (D.oneOf [ D.field "id" (D.nullable D.string), D.succeed Nothing ])
        (D.oneOf [ D.field "name" D.string, D.succeed "" ])
        (D.oneOf [ D.field "arguments" (D.nullable D.string), D.succeed Nothing ])
        (D.oneOf [ D.field "output" (D.nullable D.string), D.succeed Nothing ])


stepRunLogDecoder : Decoder StepRunLog
stepRunLogDecoder =
    let
        text name =
            D.oneOf [ D.field name D.string, D.succeed "" ]

        cut name =
            D.oneOf [ D.at [ "truncated", name ] D.bool, D.succeed False ]
    in
    D.map4 StepRunLog (text "stdout") (text "stderr") (cut "stdout") (cut "stderr")


{-| One turn of a step run's transcript, as `/api/step-runs/<step-run>/transcript`
answers it. `index` is the turn's order; a turn of a kind this page does not
know is kept as `Generic`, with its kind and its `text` when it has one.
-}
type alias Turn =
    { index : Int
    , kind : TurnKind
    }


type TurnKind
    = UserTurn String
    | AssistantTurn String
    | ReasoningTurn String
    | ToolCallTurn { id : String, name : String, arguments : String }
    | ToolResultTurn { id : String, output : String, error : Bool }
    | StepTurn { phase : String, tokens : Maybe Int, cost : Maybe Float }
    | OutputTurn String
    | TruncatedTurn
    | Generic String String


{-| An answer of the transcript route. `live` is true while the step run runs;
`next` is the `after` to ask with to get only newer turns; `source` is
`delegate`, `trace` or `none`, with `unavailable` saying why for `none`.
-}
type alias Transcript =
    { key : String
    , status : String
    , live : Bool
    , source : String
    , turns : List Turn
    , next : Int
    , truncated : Bool
    , unavailable : Maybe String
    }


transcriptDecoder : Decoder Transcript
transcriptDecoder =
    D.map8 Transcript
        (D.field "key" D.string)
        (D.oneOf [ D.field "status" D.string, D.succeed "" ])
        (D.oneOf [ D.field "live" D.bool, D.succeed False ])
        (D.oneOf [ D.field "source" D.string, D.succeed "none" ])
        (D.oneOf [ D.field "turns" (D.list turnDecoder), D.succeed [] ])
        (D.field "next" D.int)
        (D.oneOf [ D.field "truncated" D.bool, D.succeed False ])
        (D.oneOf [ D.field "unavailable" (D.nullable D.string), D.succeed Nothing ])


turnDecoder : Decoder Turn
turnDecoder =
    D.map2 Turn
        (D.field "index" D.int)
        (D.field "kind" D.string |> D.andThen turnKindDecoder)


turnKindDecoder : String -> Decoder TurnKind
turnKindDecoder kind =
    let
        text =
            D.oneOf [ D.field "text" D.string, D.succeed "" ]
    in
    case kind of
        "user" ->
            D.map UserTurn text

        "assistant" ->
            D.map AssistantTurn text

        "reasoning" ->
            D.map ReasoningTurn text

        "tool_call" ->
            D.map3 (\id name arguments -> ToolCallTurn { id = id, name = name, arguments = arguments })
                (D.oneOf [ D.field "id" D.string, D.succeed "" ])
                (D.oneOf [ D.field "name" D.string, D.succeed "" ])
                (D.oneOf [ D.field "arguments" jsonText, D.succeed "" ])

        "tool_result" ->
            D.map3 (\id output error -> ToolResultTurn { id = id, output = output, error = error })
                (D.oneOf [ D.field "id" D.string, D.succeed "" ])
                (D.oneOf [ D.field "output" jsonText, D.succeed "" ])
                (D.oneOf
                    [ D.field "error" (D.oneOf [ D.bool, D.null False, D.map (\_ -> True) D.string ])
                    , D.succeed False
                    ]
                )

        "step" ->
            D.map3 (\phase tokens cost -> StepTurn { phase = phase, tokens = tokens, cost = cost })
                (D.oneOf [ D.field "phase" D.string, D.succeed "" ])
                (D.oneOf [ D.field "tokens" stepTokens, D.succeed Nothing ])
                (D.oneOf [ D.field "cost" (D.nullable D.float), D.succeed Nothing ])

        "output" ->
            D.map OutputTurn text

        "truncated" ->
            D.succeed TruncatedTurn

        other ->
            D.map (Generic other) text


{-| The tokens of a `step` finish marker. The console sends an object
(`input`, `output`, `reasoning` and a `cache` object); the marker shows one
number, the sum of input, output and reasoning tokens. A plain number (the
earlier hand-made fixtures) and `null` are accepted too.
-}
stepTokens : Decoder (Maybe Int)
stepTokens =
    D.oneOf
        [ D.null Nothing
        , D.map Just D.int
        , D.map3 (\i o r -> Just (i + o + r))
            (tokenCount "input")
            (tokenCount "output")
            (tokenCount "reasoning")
        ]


tokenCount : String -> Decoder Int
tokenCount name =
    D.oneOf [ D.field name D.int, D.succeed 0 ]


{-| A value that is text when it is a string and its compact JSON otherwise
(tool arguments and results are objects as often as strings).
-}
jsonText : Decoder String
jsonText =
    D.oneOf
        [ D.string
        , D.null ""
        , D.map (E.encode 0) D.value
        ]


{-| The output of a step run as the panel shows it: `null` is no output, a
string is its own text, and any other JSON value is pretty-printed with two
spaces of indentation.
-}
outputTextDecoder : Decoder (Maybe String)
outputTextDecoder =
    D.oneOf
        [ D.null Nothing
        , D.map Just D.string
        , D.map (\value -> Just (E.encode 2 value)) D.value
        ]


traceSummaryDecoder : Decoder TraceSummary
traceSummaryDecoder =
    D.map5 TraceSummary
        (D.field "mode" D.string)
        (D.oneOf [ D.field "model_calls" D.int, D.succeed 0 ])
        (D.oneOf [ D.field "tool_calls" D.int, D.succeed 0 ])
        (D.oneOf [ D.field "content" D.bool, D.succeed False ])
        (D.oneOf [ D.field "unavailable" (D.nullable D.string), D.succeed Nothing ])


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


andMap : Decoder a -> Decoder (a -> b) -> Decoder b
andMap =
    D.map2 (|>)


holderDecoder : Decoder Holder
holderDecoder =
    D.map4 Holder
        (D.field "pid" D.int)
        (D.field "host" D.string)
        (D.field "since" D.string)
        (D.field "controls" (D.list D.string))


heartbeatDecoder : Decoder Heartbeat
heartbeatDecoder =
    D.map6 Heartbeat
        (D.field "at" D.string)
        (D.field "sequence" D.int)
        (D.field "held" D.int)
        (D.field "launched" D.int)
        (D.field "left_to_person" D.int)
        (D.field "causes" (D.list D.string))


lastExitDecoder : Decoder LastExit
lastExitDecoder =
    D.map2 LastExit
        (D.field "code" D.int)
        (D.field "at" D.string)


heldRunDecoder : Decoder HeldRun
heldRunDecoder =
    D.map7 HeldRun
        (D.field "run" D.string)
        (D.field "workflow" D.string)
        (D.field "space" D.string)
        (D.field "pid" (D.nullable D.int))
        (D.field "host" (D.nullable D.string))
        (D.field "since" (D.nullable D.string))
        (D.field "what" (D.nullable D.string))


{-| One item of the answer. Every key is required, and the nullable ones are
read as `Maybe`, so a renamed field fails the decoder instead of reading as
absent.
-}
cardDecoder : Decoder Card
cardDecoder =
    D.succeed Card
        |> andMap (D.field "space" D.string)
        |> andMap (D.field "name" (D.nullable D.string))
        |> andMap (D.field "directory" (D.nullable D.string))
        |> andMap (D.field "program" (D.nullable D.string))
        |> andMap (D.field "wrapper" (D.nullable (D.list D.string)) |> D.map (Maybe.withDefault []))
        |> andMap (D.field "config" (D.nullable D.string))
        |> andMap (D.field "interval_seconds" (D.nullable D.int))
        |> andMap (D.field "supervised" D.bool)
        |> andMap (D.field "live" D.bool)
        |> andMap (D.field "holder" (D.nullable holderDecoder))
        |> andMap (D.field "heartbeat" (D.nullable heartbeatDecoder))
        |> andMap (D.field "state" (D.nullable D.string))
        |> andMap (D.field "restarts" (D.nullable D.int))
        |> andMap (D.field "last_start" (D.nullable D.string))
        |> andMap (D.field "last_exit" (D.nullable lastExitDecoder))
        |> andMap (D.field "next_start" (D.nullable D.string))
        |> andMap (D.field "stopped_by" (D.nullable D.string))
        |> andMap (D.field "log" (D.nullable D.string))


{-| The items of an answer, decoded one by one: an item that does not decode
is left out, the others kept, the first decode error saved, and the count of
the items left out. It is pure, so it is tested without HTTP.
-}
decodeCards : List D.Value -> { cards : List Card, skipped : Int, firstError : Maybe String }
decodeCards values =
    let
        results =
            List.map (D.decodeValue cardDecoder) values

        errors =
            List.filterMap
                (\result ->
                    case result of
                        Ok _ ->
                            Nothing

                        Err err ->
                            Just (D.errorToString err)
                )
                results
    in
    { cards = List.filterMap Result.toMaybe results
    , skipped = List.length errors
    , firstError = List.head errors
    }


orchestratorsDecoder : Decoder Orchestrators
orchestratorsDecoder =
    D.map3
        (\digest items processes ->
            let
                decoded =
                    decodeCards items
            in
            { digest = digest
            , cards = decoded.cards
            , processes = processes
            , skipped = decoded.skipped
            , firstError = decoded.firstError
            }
        )
        (D.maybe (D.field "digest" D.string))
        (D.field "orchestrators" (D.list D.value))
        (D.field "processes" (D.list heldRunDecoder))


{-| The answer of a Start, Stop or Beat now. A `200` is the item the console
now holds (with its `digest`); a refusal carries the reason in `error` (or
`decision`), and a `409` the item too. `Api` maps the HTTP status to the
outcome, so a `401` never reaches this decoder.
-}
writeOutcomeDecoder : Decoder WriteOutcome
writeOutcomeDecoder =
    D.oneOf
        [ D.map Refused (D.field "decision" D.string)
        , D.map Refused (D.field "error" D.string)
        , D.map (\card -> Recorded card (recordedText card)) cardDecoder
        ]


recordedText : Card -> String
recordedText card =
    "Recorded: "
        ++ Maybe.withDefault card.space card.name
        ++ " is "
        ++ (case card.state of
                Just state ->
                    state

                Nothing ->
                    if card.live then
                        "live"

                    else
                        "not live"
           )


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


{-| The `launch` a start `202` records with the run.
-}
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
map to empty, and a missing `item_type` to `null`.
-}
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
properties, each marked required when the schema requires it.
-}
fieldsForSchema : Schema -> List AnswerField
fieldsForSchema schema =
    List.concatMap
        (\( name, fieldSchema ) ->
            let
                required =
                    List.member name (schemaRequired schema)
            in
            case fieldSchema of
                Schema _ ->
                    case schemaType fieldSchema of
                        "string" ->
                            [ AnswerField name (humanize name) required ]

                        "array" ->
                            [ AnswerField name (humanize name) required ]

                        _ ->
                            []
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


{-| Who gave an approval and when, as the list, the board and a `409` carry
it.
-}
givenDecoder : Decoder Given
givenDecoder =
    D.map2 Given
        (D.field "by" D.string)
        (D.field "at" D.string)


{-| One declared approval: its id, its label, the step it gates, who gave it
(or nothing), and whether the delivery reached it. The list answer omits
`reached`, so it decodes as false there.
-}
approvalDecoder : Decoder DeclaredApproval
approvalDecoder =
    D.map5 DeclaredApproval
        (D.field "id" D.string)
        (D.field "label" D.string)
        (D.field "gates" D.string)
        (D.maybe (D.field "given" givenDecoder))
        (D.oneOf [ D.field "reached" D.bool, D.succeed False ])


approvalsDecoder : Decoder (List DeclaredApproval)
approvalsDecoder =
    D.list approvalDecoder


type alias DeliveryHead =
    { workflow : String
    , linear : Maybe String
    , current : Maybe String
    , model : Maybe String
    , done : Int
    , total : Int
    }


deliveryHeadDecoder : Decoder DeliveryHead
deliveryHeadDecoder =
    D.map6 DeliveryHead
        (D.field "workflow" D.string)
        (D.maybe (D.field "linear" D.string))
        (D.maybe (D.field "current" D.string))
        (D.maybe (D.field "model" D.string))
        (D.field "done" D.int)
        (D.field "total" D.int)


type alias DeliveryTail =
    { prs : List String
    , blockers : List String
    , approvals : List DeclaredApproval
    , pullRequests : List PullRequest
    }


deliveryTailDecoder : Decoder DeliveryTail
deliveryTailDecoder =
    D.map4 DeliveryTail
        (D.field "prs" (D.list D.string))
        (D.field "blockers" (D.list D.string))
        (D.field "approvals" approvalsDecoder)
        pullRequestsDecoder


{-| One linked pull request. `url` is `null` when the console knows no link.
-}
pullRequestDecoder : Decoder PullRequest
pullRequestDecoder =
    D.map6 PullRequest
        (D.field "repo" D.string)
        (D.field "number" D.int)
        (D.field "title" D.string)
        (D.field "state" D.string)
        (D.field "merged" D.bool)
        (D.field "url" (D.nullable D.string))


{-| The `pull_requests` of a delivery or a board; none from a console that
does not serve the field.
-}
pullRequestsDecoder : Decoder (List PullRequest)
pullRequestsDecoder =
    D.oneOf
        [ D.field "pull_requests" (D.list pullRequestDecoder)
        , D.succeed []
        ]


makeDelivery : DeliveryHead -> DeliveryTail -> Delivery
makeDelivery head tail =
    { workflow = head.workflow
    , linear = head.linear
    , current = head.current
    , model = head.model
    , done = head.done
    , total = head.total
    , prs = tail.prs
    , blockers = tail.blockers
    , approvals = tail.approvals
    , pullRequests = tail.pullRequests
    }


deliveryDecoder : Decoder Delivery
deliveryDecoder =
    D.map2 makeDelivery deliveryHeadDecoder deliveryTailDecoder


deliveriesDecoder : Decoder Deliveries
deliveriesDecoder =
    D.map2 Deliveries
        (D.maybe (D.field "digest" D.string))
        (D.field "deliveries" (D.list deliveryDecoder))


deliveryStepDecoder : Decoder DeliveryStep
deliveryStepDecoder =
    D.map5 DeliveryStep
        (D.field "id" D.string)
        (D.field "title" D.string)
        (D.field "state" D.string)
        (D.field "gate" D.bool)
        (D.field "current" D.bool)


deliveryEventDecoder : Decoder DeliveryEvent
deliveryEventDecoder =
    D.map7 DeliveryEvent
        (D.field "step" D.string)
        (D.field "kind" D.string)
        (D.field "summary" D.string)
        (D.maybe (D.field "by" D.string))
        (D.field "at" D.string)
        (D.oneOf [ D.field "evidence" (D.list D.string), D.succeed [] ])
        (D.oneOf [ D.field "pr" (D.nullable D.int), D.succeed Nothing ])


{-| The board. `done`, `total`, `pull_requests` and `changes` come from a
console that serves the approval summary (`console-delivery-links-spaces`);
an older console gives none, and the summary says "not available".
-}
boardDecoder : Decoder Board
boardDecoder =
    D.map2
        (\board extra ->
            { board
                | done = extra.done
                , total = extra.total
                , pullRequests = extra.pullRequests
                , changes = extra.changes
            }
        )
        (D.map7
            (\workflow current blockers steps approvals events digest ->
                { workflow = workflow
                , current = current
                , blockers = blockers
                , steps = steps
                , approvals = approvals
                , events = events
                , digest = digest
                , done = Nothing
                , total = Nothing
                , pullRequests = []
                , changes = []
                }
            )
            (D.field "workflow" D.string)
            (D.maybe (D.field "current" D.string))
            (D.field "blockers" (D.list D.string))
            (D.field "steps" (D.list deliveryStepDecoder))
            (D.field "approvals" approvalsDecoder)
            (D.field "events" (D.list deliveryEventDecoder))
            (D.maybe (D.field "digest" D.string))
        )
        (D.map4
            (\done total pullRequests changes ->
                { done = done, total = total, pullRequests = pullRequests, changes = changes }
            )
            (D.maybe (D.field "done" D.int))
            (D.maybe (D.field "total" D.int))
            pullRequestsDecoder
            (D.oneOf [ D.field "changes" (D.list D.string), D.succeed [] ])
        )


spaceCountsDecoder : Decoder SpaceCounts
spaceCountsDecoder =
    D.map6 SpaceCounts
        (D.field "nodes" D.int)
        (D.field "runs" D.int)
        (D.field "waiting" D.int)
        (D.field "failed" D.int)
        (D.field "deliveries" D.int)
        (D.field "last_activity" (D.nullable D.string))


spaceEntryDecoder : Decoder SpaceEntry
spaceEntryDecoder =
    D.map5 SpaceEntry
        (D.field "space" D.string)
        (D.field "served" D.bool)
        (D.field "selected" D.bool)
        (D.field "counts" (D.nullable spaceCountsDecoder))
        (D.field "hint" (D.nullable D.string))


{-| The `GET /api/spaces` answer (`console-delivery-links-spaces`).
-}
spaceListDecoder : Decoder SpaceList
spaceListDecoder =
    D.map3 SpaceList
        (D.field "spaces" (D.list spaceEntryDecoder))
        (D.field "error" (D.nullable D.string))
        (D.maybe (D.field "digest" D.string))


{-| The person an approval refusal names, from the body's `given`, its top-level
`by`/`at`, or its `recorded` object.
-}
refusalGivenDecoder : Decoder (Maybe Given)
refusalGivenDecoder =
    D.oneOf
        [ D.map Just (D.field "given" givenDecoder)
        , D.map Just (D.map2 Given (D.field "by" D.string) (D.field "at" D.string))
        , D.map Just
            (D.map2 Given
                (D.at [ "recorded", "by" ] D.string)
                (D.at [ "recorded", "at" ] D.string)
            )
        , D.succeed Nothing
        ]


{-| The declared approvals a `404` names, as ids: a list of strings or a list
of objects with an `id`.
-}
declaredDecoder : Decoder (List String)
declaredDecoder =
    D.oneOf
        [ D.field "approvals"
            (D.list
                (D.oneOf
                    [ D.string
                    , D.field "id" D.string
                    ]
                )
            )
        , D.succeed []
        ]


approvalRefusalDecoder : Decoder ApprovalRefusal
approvalRefusalDecoder =
    D.map4 ApprovalRefusal
        (D.succeed 0)
        (D.oneOf [ D.field "error" D.string, D.field "message" D.string, D.succeed "" ])
        refusalGivenDecoder
        declaredDecoder


{-| A refusal read from the body of a `4xx`/`5xx` answer: the status the page
read, the console's message, who gave it first, and the declared approvals.
-}
approvalRefusalFrom : Int -> String -> ApprovalRefusal
approvalRefusalFrom status body =
    case D.decodeString approvalRefusalDecoder body of
        Ok refusal ->
            { refusal | status = status }

        Err _ ->
            { status = status, message = "", given = Nothing, declared = [] }
