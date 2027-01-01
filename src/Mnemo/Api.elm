port module Mnemo.Api exposing
    ( ApprovalOutcome(..)
    , BacklogOutcome(..)
    , ConfigAnswer
    , Error(..)
    , OrchestratorWrite
    , RunList
    , StartOutcome(..)
    , WriteOutcomeOf(..)
    , WriteResult
    , abortChat
    , answerBody
    , answerQuestion
    , answerRoute
    , approveBody
    , approveDelivery
    , approveGate
    , approveLibraryProposal
    , approveRoute
    , beatOrchestrator
    , beginChat
    , chatEvents
    , copyString
    , createIssueProposal
    , deliveryApproval
    , deliveryApprovalRoute
    , discardIssueProposal
    , getApprovals
    , getBacklog
    , getChatModels
    , getConfig
    , getDeliveries
    , getDelivery
    , getGraph
    , getInbox
    , getIssueProposalSimilar
    , getLibraryProposals
    , getOrchestrator
    , getOrchestrators
    , getProposal
    , getRun
    , getRuns
    , getSession
    , getSpaces
    , getStepRun
    , getStepRunIssueProposals
    , getStepRunTranscript
    , getTrace
    , getTraceHealth
    , getWorkflows
    , orchestratorWrite
    , postConfig
    , queueBody
    , refuseLibraryProposal
    , rerun
    , retryWithNote
    , saveNote
    , saveTheme
    , selectSpace
    , sendApproval
    , startBody
    , startFromBacklog
    , startOrchestrator
    , startRun
    , stopOrchestrator
    , transcriptUrl
    , writes
    )

{-| The console's `/api` client. Every read keeps the same-origin session
cookie; the writes are the session's space selection (`X-CSRF-Token`), the
note and its tags on the same route, and the writes of `mnemo-new-proposal`
(`mnemo-workbench`): the start of a run through `POST /api/runs`, and the
answer or approval of a question or gate through the console's own write
route, each with the session's `X-CSRF-Token` and no credential.
-}

import Http
import Json.Decode as D
import Json.Encode as E
import Mnemo.ApprovalData as ApprovalData
import Mnemo.BacklogData as BacklogData
import Mnemo.Decode as Decode exposing (Graph, Orchestrator, Orchestrators, Proposal, Run, RunDetail, SavedNote, Session, StepRunDetail, WriteOutcome)
import Mnemo.IssueData as IssueData
import Mnemo.LibraryData as LibraryData
import Mnemo.RunControl as RunControl
import Mnemo.SpaceChatData as SpaceChatData
import Mnemo.TraceHealth as TraceHealth
import Url


type Error
    = Unauthorized
    | NotFound
    | BadStatus Int
    | BadBody String
    | Network


{-| The runs of a `/api/runs` answer and what the read left out. A run that did
not decode is left out of `runs`, counted in `skipped`, with the first decode
error in `firstError`; a partial answer is still a run list.
-}
type alias RunList =
    { runs : List Run
    , skipped : Int
    , firstError : Maybe String
    }


{-| Every request the page can send that is not a read. A test lists it, so a
write added later without being named here fails that test. The note and the
space selection share one route and one write.
-}
writes : List String
writes =
    [ "POST /api/session/space"
    , "POST /api/runs"
    , "POST /inbox/<step-run>/answer"
    , "POST /inbox/<step-run>/approve"
    , "POST /api/orchestrators/<name>/start"
    , "POST /api/orchestrators/<name>/stop"
    , "POST /api/orchestrators/<name>/beat"
    , "POST /api/deliveries/<issue>/approvals/<approval>"
    , "POST /api/runs/<run>/rerun"
    , "POST /api/runs/<run>/retry"
    , "POST /api/runs/<run>/cancel"
    , "POST /api/runs/<run>/resume"
    , "POST /api/config/preview"
    , "POST /api/config/apply"
    , "POST /api/issue-proposals/<id>/create"
    , "POST /api/issue-proposals/<id>/discard"
    , "POST /api/library-proposals/<id>/approve"
    , "POST /api/library-proposals/<id>/refuse"
    ]


expectJson : D.Decoder a -> (Result Error a -> msg) -> Http.Expect msg
expectJson decoder toMsg =
    Http.expectStringResponse toMsg <|
        \response ->
            case response of
                Http.BadUrl_ _ ->
                    Err Network

                Http.Timeout_ ->
                    Err Network

                Http.NetworkError_ ->
                    Err Network

                Http.BadStatus_ metadata body ->
                    case metadata.statusCode of
                        401 ->
                            Err Unauthorized

                        404 ->
                            Err NotFound

                        code ->
                            Err (BadStatus code)

                Http.GoodStatus_ _ body ->
                    case D.decodeString decoder body of
                        Ok value ->
                            Ok value

                        Err err ->
                            Err (BadBody (D.errorToString err))


{-| The console's answer to one of the orchestrator writes. A `200` records; a
refusal (`403`, `409`, `422`) carries the console's decision and is decoded
into `Refused`; a `401` is the session, as everywhere else. A write is never
optimistic: the page sees only the console's answer.
-}
expectOrchestratorWrite : D.Decoder WriteOutcome -> (Result Error WriteOutcome -> msg) -> Http.Expect msg
expectOrchestratorWrite decoder toMsg =
    Http.expectStringResponse toMsg <|
        \response ->
            case response of
                Http.BadUrl_ _ ->
                    Err Network

                Http.Timeout_ ->
                    Err Network

                Http.NetworkError_ ->
                    Err Network

                Http.BadStatus_ metadata body ->
                    if metadata.statusCode == 401 then
                        Err Unauthorized

                    else
                        case D.decodeString decoder body of
                            Ok outcome ->
                                Ok outcome

                            Err err ->
                                Err (BadBody (D.errorToString err))

                Http.GoodStatus_ _ body ->
                    case D.decodeString decoder body of
                        Ok outcome ->
                            Ok outcome

                        Err err ->
                            Err (BadBody (D.errorToString err))


{-| The console's effective configuration (`GET /api/config`, `mnemo-config-editor`),
or the file of one served space (`?space=S`, `mnemo-space-config`), kept as the JSON value so the page can decode it and compare two reads. A console
without the route answers `404`.
-}
getConfig : Maybe String -> (Result Error D.Value -> msg) -> Cmd msg
getConfig scope toMsg =
    Http.get
        { url =
            case scope of
                Just space ->
                    "/api/config?space=" ++ Url.percentEncode space

                Nothing ->
                    "/api/config"
        , expect = expectJson D.value toMsg
        }


{-| What the console answered to a configuration write, whatever its status:
the page reads the status and the body, because a `400`, `403`, `404`, `422` and
`503` each mean something different. Only a `401` and a failed request are errors.
-}
type alias ConfigAnswer =
    { status : Int
    , body : String
    }


{-| `POST /api/config/preview` or `/api/config/apply` with the session's
`X-CSRF-Token`. The route is `"preview"` or `"apply"`.
-}
postConfig : { csrf : String, route : String, body : E.Value } -> (Result Error ConfigAnswer -> msg) -> Cmd msg
postConfig config toMsg =
    Http.request
        { method = "POST"
        , headers =
            [ Http.header "X-CSRF-Token" config.csrf
            , Http.header "Accept" "application/json"
            ]
        , url = "/api/config/" ++ config.route
        , body = Http.jsonBody config.body
        , expect =
            Http.expectStringResponse toMsg <|
                \response ->
                    case response of
                        Http.BadUrl_ _ ->
                            Err Network

                        Http.Timeout_ ->
                            Err Network

                        Http.NetworkError_ ->
                            Err Network

                        Http.BadStatus_ metadata body ->
                            if metadata.statusCode == 401 then
                                Err Unauthorized

                            else
                                Ok { status = metadata.statusCode, body = body }

                        Http.GoodStatus_ metadata body ->
                            Ok { status = metadata.statusCode, body = body }
        , timeout = Nothing
        , tracker = Nothing
        }


getSession : (Result Error Session -> msg) -> Cmd msg
getSession toMsg =
    Http.get
        { url = "/api/session"
        , expect = expectJson Decode.sessionDecoder toMsg
        }


{-| Every space the memory graph holds, served or not (`GET /api/spaces`,
`console-delivery-links-spaces`). A read: it selects no space. A console that
does not serve the route answers `404`.
-}
getSpaces : (Result Error Decode.SpaceList -> msg) -> Cmd msg
getSpaces toMsg =
    Http.get
        { url = "/api/spaces"
        , expect = expectJson Decode.spaceListDecoder toMsg
        }


getRuns : (Result Error RunList -> msg) -> Cmd msg
getRuns toMsg =
    Http.get
        { url = "/api/runs"
        , expect =
            expectJson Decode.runsDecoder
                (\result ->
                    toMsg
                        (Result.map
                            (\values -> Decode.decodeRuns values)
                            result
                        )
                )
        }


{-| The console's one read of the orchestrator's state: the content of
`mnemo orchestrate status --json` for the selected space. A console that does
not serve it answers `404`, which the page shows as "not served".
-}
getOrchestrator : (Result Error Orchestrator -> msg) -> Cmd msg
getOrchestrator toMsg =
    Http.get
        { url = "/api/orchestrator"
        , expect = expectJson Decode.orchestratorDecoder toMsg
        }


{-| The console's one read of every configured orchestrator across the spaces
it serves (`GET /api/orchestrators`). A console that does not serve it answers
`404`, which the page shows as "not served".
-}
getOrchestrators : (Result Error Orchestrators -> msg) -> Cmd msg
getOrchestrators toMsg =
    Http.get
        { url = "/api/orchestrators"
        , expect = expectJson Decode.orchestratorsDecoder toMsg
        }


{-| The deliveries of the selected space (`GET /api/deliveries`), the line
`mnemo delivery status --json` prints for each, with the approvals the
catalogue declares. A console that does not serve it answers `404`, which the
page shows as "not served".
-}
getDeliveries : (Result Error Decode.Deliveries -> msg) -> Cmd msg
getDeliveries toMsg =
    Http.get
        { url = "/api/deliveries"
        , expect = expectJson Decode.deliveriesDecoder toMsg
        }


{-| The board of one delivery (`GET /api/deliveries/<issue>`): its steps and
gates in order, its blockers, its approvals and its last events. An unknown
delivery answers `404`.
-}
getDelivery : String -> (Result Error Decode.Board -> msg) -> Cmd msg
getDelivery issue toMsg =
    Http.get
        { url = deliveryRoute issue
        , expect = expectJson Decode.boardDecoder toMsg
        }


deliveryRoute : String -> String
deliveryRoute issue =
    "/api/deliveries/" ++ Url.percentEncode issue


{-| The console's own approval route: `POST
/api/deliveries/<issue>/approvals/<approval>`.
-}
deliveryApprovalRoute : String -> String -> String
deliveryApprovalRoute issue approval =
    deliveryRoute issue ++ "/approvals/" ++ Url.percentEncode approval


getRun : String -> (Result Error RunDetail -> msg) -> Cmd msg
getRun key toMsg =
    Http.get
        { url = "/api/runs/" ++ Url.percentEncode key
        , expect = expectJson Decode.runDetailDecoder toMsg
        }


{-| The waiting questions and approvals of the selected space. The thread
keeps the items of the run it follows.
-}
getInbox : (Result Error (List Decode.Decision) -> msg) -> Cmd msg
getInbox toMsg =
    Http.get
        { url = "/api/inbox"
        , expect = expectJson Decode.inboxDecoder toMsg
        }


getGraph : String -> (Result Error Graph -> msg) -> Cmd msg
getGraph key toMsg =
    Http.get
        { url = "/api/runs/" ++ Url.percentEncode key ++ "/graph"
        , expect = expectJson Decode.graphDecoder toMsg
        }


{-| The one read of a run's proposal summary: the summary of the OpenSpec change
the run works on. A run without one is answered `404`; the page shows no section
for it.
-}
getProposal : String -> (Result Error Proposal -> msg) -> Cmd msg
getProposal key toMsg =
    Http.get
        { url = "/api/runs/" ++ Url.percentEncode key ++ "/proposal"
        , expect = expectJson Decode.proposalDecoder toMsg
        }


{-| The dialog of a step run, read on demand when Debug opens or the shown step
run changes (`GET /api/step-runs/<step-run>/trace`). A read: it is not in
`writes`. A console that does not serve the route answers `404`.
-}
getTrace : String -> (Result Error Decode.Trace -> msg) -> Cmd msg
getTrace key toMsg =
    Http.get
        { url = "/api/step-runs/" ++ Url.percentEncode key ++ "/trace"
        , expect = expectJson Decode.traceDecoder toMsg
        }


{-| `GET /api/trace/health` (`console-trace-links`): the trace settings and the
last push of each sink as the answering process saw it. A console older than
that change answers `404`.
-}
getTraceHealth : (Result Error TraceHealth.Health -> msg) -> Cmd msg
getTraceHealth toMsg =
    Http.get
        { url = "/api/trace/health"
        , expect = expectJson TraceHealth.decoder toMsg
        }


getStepRun : String -> (Result Error StepRunDetail -> msg) -> Cmd msg
getStepRun key toMsg =
    Http.get
        { url = "/api/step-runs/" ++ Url.percentEncode key
        , expect = expectJson Decode.stepRunDetailDecoder toMsg
        }


transcriptUrl : String -> Int -> String
transcriptUrl key after =
    "/api/step-runs/" ++ Url.percentEncode key ++ "/transcript?after=" ++ String.fromInt after


{-| One page of a step run's transcript: the turns from index `after`.
-}
getStepRunTranscript : String -> Int -> (Result Error Decode.Transcript -> msg) -> Cmd msg
getStepRunTranscript key after toMsg =
    Http.get
        { url = transcriptUrl key after
        , expect = expectJson Decode.transcriptDecoder toMsg
        }


selectSpace : { csrf : String, space : String } -> (Result Error Session -> msg) -> Cmd msg
selectSpace config toMsg =
    Http.request
        { method = "POST"
        , headers =
            [ Http.header "X-CSRF-Token" config.csrf
            , Http.header "Accept" "application/json"
            ]
        , url = "/api/session/space"
        , body = Http.jsonBody (E.object [ ( "space", E.string config.space ) ])
        , expect = expectJson Decode.sessionDecoder toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


{-| Encode a note as `null` when it is empty, a string otherwise.
-}
noteField : Maybe String -> E.Value
noteField note =
    case note of
        Nothing ->
            E.null

        Just value ->
            E.string value


{-| The note's write on the selected space. The body carries the note and its
tags with the session's `X-CSRF-Token` and no credential; the answer `200`
returns what it saved.
-}
saveNote : { csrf : String, space : String, note : Maybe String, tags : List String } -> (Result Error SavedNote -> msg) -> Cmd msg
saveNote config toMsg =
    Http.request
        { method = "POST"
        , headers =
            [ Http.header "X-CSRF-Token" config.csrf
            , Http.header "Accept" "application/json"
            ]
        , url = "/api/session/space"
        , body =
            Http.jsonBody
                (E.object
                    [ ( "space", E.string config.space )
                    , ( "note", noteField config.note )
                    , ( "tags", E.list E.string config.tags )
                    ]
                )
        , expect = expectJson Decode.saveNoteDecoder toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


{-| Copy a value to the clipboard through the browser. It is a port declared
here, where the state already imports the api, so the run list can copy a run
key without a state-import cycle. The boot glue writes the value.
-}
port copyString : String -> Cmd msg


{-| `GET /api/chat/models` (`mnemo-space-chat`): the models the person may chat
with in the session's space. A console started without a model endpoint answers
`404`, which is `NotFound` here.
-}
getChatModels : (Result Error SpaceChatData.ModelList -> msg) -> Cmd msg
getChatModels toMsg =
    Http.get
        { url = "/api/chat/models"
        , expect = expectJson SpaceChatData.modelListDecoder toMsg
        }


{-| Start `POST /api/chat`. Elm's Http cannot read a body while it arrives, so
the request is handed to `public/mnemo/chat-stream.js` as
`{turn, url, csrf, body}`; the glue posts it with the session cookie and the
CSRF header, and the Server-Sent Events come back through `chatEvents`.
-}
beginChat : { turn : Int, csrf : String, body : E.Value } -> Cmd msg
beginChat request =
    startChat
        (E.object
            [ ( "turn", E.int request.turn )
            , ( "url", E.string "/api/chat" )
            , ( "csrf", E.string request.csrf )
            , ( "body", E.string (E.encode 0 request.body) )
            ]
        )


port startChat : E.Value -> Cmd msg


{-| Stop reading the stream of a turn; the glue aborts the request.
-}
port abortChat : Int -> Cmd msg


{-| The messages of the stream, as `chat-stream.js` sends them: each carries
its turn, so a late message of a stopped turn is ignored.
-}
port chatEvents : (D.Value -> msg) -> Sub msg


{-| Store the chosen theme under `graphos-studio:theme`, the key the graph
Studio already reads, so both pages open in the same theme. The boot glue wraps
the write in try/catch: a browser without storage does not fail the page.
-}
port saveTheme : String -> Cmd msg


{-| The result of a write of a question or gate: the status the console read,
its message when it says one, and the author and time it recorded. A `200`
records the author and the time; a `409` names the decision that won and its
author; a `422` carries the console's message.
-}
type alias WriteResult =
    Decode.Write


{-| The two answers a start of a run can take: the console accepted (`202`,
the run and its launch), or it refused with a status and what it said.
-}
type StartOutcome
    = Accepted Decode.StartAnswer
    | Refused Decode.Refusal


{-| The routes are the console's own: the inbox writes its answer and its
approval per step run, the identifier the `waiting` step carries in the thread,
so `mnemo-decisions` and this page write the same decision at the same place.
-}
answerRoute : String -> String
answerRoute stepRun =
    "/inbox/" ++ Url.percentEncode stepRun ++ "/answer"


approveRoute : String -> String
approveRoute stepRun =
    "/inbox/" ++ Url.percentEncode stepRun ++ "/approve"


{-| The start's body, no key beyond `workflow`, `params` and `by`: the body
`POST /api/runs` takes, the `by` the person typed.
-}
startBody : { workflow : String, params : List ( String, String ), by : String } -> E.Value
startBody config =
    E.object
        [ ( "workflow", E.string config.workflow )
        , ( "params", E.object (List.map (\( name, value ) -> ( name, E.string value )) config.params) )
        , ( "by", E.string config.by )
        ]


{-| A form field, URL-encoded: the console's write routes read a URL-encoded
body, as its pages post it.
-}
formField : ( String, String ) -> String
formField ( name, value ) =
    Url.percentEncode name ++ "=" ++ Url.percentEncode value


{-| The body an answer carries: the fields of the answer schema, filled, and
the `by` of the person who signs it, as the console's answer form posts them.
-}
answerBody : { answer : List ( String, String ), by : String } -> String
answerBody config =
    String.join "&" (List.map formField (config.answer ++ [ ( "by", config.by ) ]))


{-| The body an approval carries: the `by` of the person who approves.
-}
approveBody : { by : String } -> String
approveBody config =
    String.join "&" [ formField ( "by", config.by ) ]


writeResultDecoder : D.Decoder WriteResult
writeResultDecoder =
    Decode.writeDecoder


{-| The `GET /api/workflows` read: for the selected space, the startable
workflows in the order the console gives them. A console that does not serve
the route answers `404`, which the page shows as "not served".
-}
getWorkflows : (Result Error (List Decode.WorkflowEntry) -> msg) -> Cmd msg
getWorkflows toMsg =
    Http.get
        { url = "/api/workflows"
        , expect = expectJson Decode.workflowsDecoder toMsg
        }


expectStart : (Result Error StartOutcome -> msg) -> Http.Expect msg
expectStart toMsg =
    Http.expectStringResponse toMsg <|
        \response ->
            case response of
                Http.BadUrl_ _ ->
                    Err Network

                Http.Timeout_ ->
                    Err Network

                Http.NetworkError_ ->
                    Err Network

                Http.BadStatus_ metadata body ->
                    case metadata.statusCode of
                        401 ->
                            Err Unauthorized

                        code ->
                            Ok (Refused (refusalOf code body))

                Http.GoodStatus_ _ body ->
                    case D.decodeString Decode.startAnswerDecoder body of
                        Ok answer ->
                            Ok (Accepted answer)

                        Err err ->
                            Err (BadBody (D.errorToString err))


{-| The refusal a start took, from the body when the console said one, from
the status alone when it said nothing.
-}
refusalOf : Int -> String -> Decode.Refusal
refusalOf status body =
    case D.decodeString Decode.refusalDecoder body of
        Ok refusal ->
            { refusal | status = status }

        Err _ ->
            { status = status, message = "", key = Nothing, run = Nothing }


{-| The write of a start of a run: `POST /api/runs` with the session's
`X-CSRF-Token`, the workflow, its parameters and the `by`. A `202` answers the
run and its launch; every refusal is a status and what the console said.
-}
startRun :
    { csrf : String, workflow : String, params : List ( String, String ), by : String }
    -> (Result Error StartOutcome -> msg)
    -> Cmd msg
startRun config toMsg =
    Http.request
        { method = "POST"
        , headers =
            [ Http.header "X-CSRF-Token" config.csrf
            , Http.header "Accept" "application/json"
            ]
        , url = "/api/runs"
        , body = Http.jsonBody (startBody { workflow = config.workflow, params = config.params, by = config.by })
        , expect = expectStart toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


expectWrite : (Result Error WriteResult -> msg) -> Http.Expect msg
expectWrite toMsg =
    Http.expectStringResponse toMsg <|
        \response ->
            case response of
                Http.BadUrl_ _ ->
                    Err Network

                Http.Timeout_ ->
                    Err Network

                Http.NetworkError_ ->
                    Err Network

                Http.BadStatus_ metadata body ->
                    case metadata.statusCode of
                        401 ->
                            Err Unauthorized

                        code ->
                            Ok (written code body)

                Http.GoodStatus_ _ body ->
                    Ok (written 200 body)


{-| What a write recorded, from the body when the console said one.
-}
written : Int -> String -> WriteResult
written status body =
    case D.decodeString writeResultDecoder body of
        Ok result ->
            { result | status = status }

        Err _ ->
            { status = status, message = "", author = Nothing, time = Nothing }


{-| The write of a question's answer, on the console's own route for the gate
the run waits on, with the session's `X-CSRF-Token`. An item is answered only
after the console answered `200`.
-}
answerQuestion :
    { csrf : String, stepRun : String, answer : List ( String, String ), by : String }
    -> (Result Error WriteResult -> msg)
    -> Cmd msg
answerQuestion config toMsg =
    Http.request
        { method = "POST"
        , headers =
            [ Http.header "X-CSRF-Token" config.csrf
            , Http.header "Accept" "application/json"
            ]
        , url = answerRoute config.stepRun
        , body = Http.stringBody "application/x-www-form-urlencoded" (answerBody { answer = config.answer, by = config.by })
        , expect = expectWrite toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


{-| The write of an approval, on the console's own route for the gate, with
the session's `X-CSRF-Token`.
-}
approveGate :
    { csrf : String, stepRun : String, by : String }
    -> (Result Error WriteResult -> msg)
    -> Cmd msg
approveGate config toMsg =
    Http.request
        { method = "POST"
        , headers =
            [ Http.header "X-CSRF-Token" config.csrf
            , Http.header "Accept" "application/json"
            ]
        , url = approveRoute config.stepRun
        , body = Http.stringBody "application/x-www-form-urlencoded" (approveBody { by = config.by })
        , expect = expectWrite toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


{-| What the console answered to the approval of a delivery: the board on
`200`, or its refusal with who gave it first or the declared approvals.
-}
type ApprovalOutcome
    = Approved Decode.Board
    | RefusedApproval Decode.ApprovalRefusal


{-| The approval request of a delivery, as values a test can read: the route,
the header the console checks the session with, and the JSON body `{"by"}`.
-}
type alias DeliveryApproval =
    { method : String
    , url : String
    , headers : List ( String, String )
    , body : E.Value
    }


deliveryApproval : String -> String -> { csrf : String, by : String } -> DeliveryApproval
deliveryApproval issue approval config =
    { method = "POST"
    , url = deliveryApprovalRoute issue approval
    , headers =
        [ ( "X-CSRF-Token", config.csrf )
        , ( "Accept", "application/json" )
        ]
    , body = E.object [ ( "by", E.string config.by ) ]
    }


expectApproval : (Result Error ApprovalOutcome -> msg) -> Http.Expect msg
expectApproval toMsg =
    Http.expectStringResponse toMsg <|
        \response ->
            case response of
                Http.BadUrl_ _ ->
                    Err Network

                Http.Timeout_ ->
                    Err Network

                Http.NetworkError_ ->
                    Err Network

                Http.BadStatus_ metadata body ->
                    if metadata.statusCode == 401 then
                        Err Unauthorized

                    else
                        Ok (RefusedApproval (Decode.approvalRefusalFrom metadata.statusCode body))

                Http.GoodStatus_ _ body ->
                    case D.decodeString Decode.boardDecoder body of
                        Ok board ->
                            Ok (Approved board)

                        Err err ->
                            Err (BadBody (D.errorToString err))


{-| The approval of a declared approval: `POST
/api/deliveries/<issue>/approvals/<approval>` with the session's
`X-CSRF-Token`, the JSON body `{"by"}` and no credential. Nothing is shown as
approved before the console answered.
-}
approveDelivery :
    { csrf : String, issue : String, approval : String, by : String }
    -> (Result Error ApprovalOutcome -> msg)
    -> Cmd msg
approveDelivery config toMsg =
    let
        request =
            deliveryApproval config.issue config.approval { csrf = config.csrf, by = config.by }
    in
    Http.request
        { method = request.method
        , headers = List.map (\( key, value ) -> Http.header key value) request.headers
        , url = request.url
        , body = Http.jsonBody request.body
        , expect = expectApproval toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


{-| The request of one orchestrator write, as values a test can read: the
route, the header the console checks the session with, and the person's `by`.
-}
type alias OrchestratorWrite =
    { method : String
    , url : String
    , headers : List ( String, String )
    , body : List ( String, String )
    }


orchestratorWrite : String -> String -> { csrf : String, by : String } -> OrchestratorWrite
orchestratorWrite name action config =
    { method = "POST"
    , url = "/api/orchestrators/" ++ Url.percentEncode name ++ "/" ++ action
    , headers =
        [ ( "X-CSRF-Token", config.csrf )
        , ( "Accept", "application/json" )
        ]
    , body = [ ( "by", config.by ) ]
    }


{-| The three orchestrator writes share the route `POST
/api/orchestrators/<name>/<action>`, the session's `X-CSRF-Token`, and the
person's `by` in the body. A `200` records; a refusal is decoded into
`Refused`; a `401` is the session, as everywhere else.
-}
writeOrchestrator : String -> String -> { csrf : String, by : String } -> (Result Error WriteOutcome -> msg) -> Cmd msg
writeOrchestrator name action config toMsg =
    let
        request =
            orchestratorWrite name action config
    in
    Http.request
        { method = request.method
        , headers = List.map (\( key, value ) -> Http.header key value) request.headers
        , url = request.url
        , body =
            Http.jsonBody
                (E.object (List.map (\( key, value ) -> ( key, E.string value )) request.body))
        , expect = expectOrchestratorWrite Decode.writeOutcomeDecoder toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


startOrchestrator : String -> { csrf : String, by : String } -> (Result Error WriteOutcome -> msg) -> Cmd msg
startOrchestrator name config toMsg =
    writeOrchestrator name "start" config toMsg


stopOrchestrator : String -> { csrf : String, by : String } -> (Result Error WriteOutcome -> msg) -> Cmd msg
stopOrchestrator name config toMsg =
    writeOrchestrator name "stop" config toMsg


beatOrchestrator : String -> { csrf : String, by : String } -> (Result Error WriteOutcome -> msg) -> Cmd msg
beatOrchestrator name config toMsg =
    writeOrchestrator name "beat" config toMsg


{-| The rerun of a step or of a run's last failed step (`mnemo-step-run-actions`):
`POST /api/runs/<run>/rerun` with the session's `X-CSRF-Token` and the JSON body
of `RunControl.rerunRequest`. A `200` answers the run and its launch; every
refusal is decoded with the console's reason; a `401` is the session, as
everywhere else.
-}
rerun :
    String
    -> RunControl.Target
    -> { csrf : String, by : String, note : String }
    -> (Result Error RunControl.Outcome -> msg)
    -> Cmd msg
rerun run target config toMsg =
    let
        request =
            RunControl.rerunRequest run target config
    in
    Http.request
        { method = request.method
        , headers = List.map (\( key, value ) -> Http.header key value) request.headers
        , url = request.url
        , body = Http.jsonBody request.body
        , expect = expectRerun toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


expectRerun : (Result Error RunControl.Outcome -> msg) -> Http.Expect msg
expectRerun toMsg =
    Http.expectStringResponse toMsg outcomeResponse


outcomeResponse : Http.Response String -> Result Error RunControl.Outcome
outcomeResponse response =
    case response of
        Http.BadUrl_ _ ->
            Err Network

        Http.Timeout_ ->
            Err Network

        Http.NetworkError_ ->
            Err Network

        Http.BadStatus_ metadata body ->
            if metadata.statusCode == 401 then
                Err Unauthorized

            else
                RunControl.outcomeFrom metadata.statusCode body
                    |> Result.mapError BadBody

        Http.GoodStatus_ metadata body ->
            RunControl.outcomeFrom metadata.statusCode body
                |> Result.mapError BadBody


{-| Retry a failed step with a note (`console-retry-note`):
`POST /api/runs/<run>/retry` with the JSON `{by, step, note?}` and the session's
CSRF header. The console records the grant and launches the resume itself, so
the studio sends nothing else. A `200` is the run and its `launch` (the status
may still read `failed`); a `409` names why nothing was written. A `503` means
the grant is recorded and the launch failed: the run is resumable, and the
refusal says so.
-}
retryWithNote :
    String
    -> String
    -> { csrf : String, by : String, note : String }
    -> (Result Error RunControl.Outcome -> msg)
    -> Cmd msg
retryWithNote run step config toMsg =
    let
        request =
            RunControl.rerunRequest run (RunControl.RetryStep step) config
    in
    Http.request
        { method = request.method
        , headers = List.map (\( key, value ) -> Http.header key value) request.headers
        , url = request.url
        , body = Http.jsonBody request.body
        , expect = Http.expectStringResponse toMsg (outcomeResponse >> Result.map RunControl.retryLaunchFailed)
        , timeout = Nothing
        , tracker = Nothing
        }


{-| Every approval that waits for a person, in every served space
(`GET /api/approvals`, poc-graphos `console-approvals`). A console built before
that route answers `404`, which the page shows as "this console does not offer
approvals yet".
-}
getApprovals : (Result Error ApprovalData.Approvals -> msg) -> Cmd msg
getApprovals toMsg =
    Http.get
        { url = "/api/approvals"
        , expect = expectJson ApprovalData.approvalsDecoder toMsg
        }


{-| What the console answered to one write of an approval: done on a `2xx`, or
its refusal (`409` given first, `404`, `4xx`/`5xx`) with its message.
-}
type WriteOutcomeOf
    = WriteDone
    | WriteRefused Decode.ApprovalRefusal


{-| Send one request built from the `approve` descriptor of an item, as it is:
its method, its path, its headers and its body. Nothing is shown as approved
before the console answered `2xx`.
-}
sendApproval : ApprovalData.Request -> (Result Error WriteOutcomeOf -> msg) -> Cmd msg
sendApproval request toMsg =
    Http.request
        { method = request.method
        , headers = List.map (\( key, value ) -> Http.header key value) request.headers
        , url = request.url
        , body =
            case request.body of
                ApprovalData.FormBody text ->
                    Http.stringBody "application/x-www-form-urlencoded" text

                ApprovalData.JsonBody value ->
                    Http.jsonBody value
        , expect = expectWriteOutcome toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


expectWriteOutcome : (Result Error WriteOutcomeOf -> msg) -> Http.Expect msg
expectWriteOutcome toMsg =
    Http.expectStringResponse toMsg <|
        \response ->
            case response of
                Http.BadUrl_ _ ->
                    Err Network

                Http.Timeout_ ->
                    Err Network

                Http.NetworkError_ ->
                    Err Network

                Http.BadStatus_ metadata body ->
                    if metadata.statusCode == 401 then
                        Err Unauthorized

                    else
                        Ok (WriteRefused (Decode.approvalRefusalFrom metadata.statusCode body))

                Http.GoodStatus_ _ _ ->
                    Ok WriteDone


{-| The backlog of the selected space (`GET /api/workflows/backlog`, poc-graphos
`console-workflow-backlog`), read whole: the page filters it, so `counts` and
the nav never depend on the toggle. A console built before that route answers
`404`, which the page shows as "this console does not offer the backlog yet".
-}
getBacklog : (Result Error BacklogData.Backlog -> msg) -> Cmd msg
getBacklog toMsg =
    Http.get
        { url = "/api/workflows/backlog"
        , expect = expectJson BacklogData.backlogDecoder toMsg
        }


{-| What the console answered to a Start or Queue from the backlog: `202` with
the run (and its launch, `null` when queued), or a refusal.
-}
type BacklogOutcome
    = BacklogAccepted BacklogData.Started
    | BacklogRefused Decode.Refusal


{-| The queued start's body: the start's body and `"queue": true`. The console
stores the run `stopped` by `queued` and launches nothing.
-}
queueBody : { workflow : String, params : List ( String, String ), by : String } -> E.Value
queueBody config =
    E.object
        [ ( "workflow", E.string config.workflow )
        , ( "params", E.object (List.map (\( name, value ) -> ( name, E.string value )) config.params) )
        , ( "by", E.string config.by )
        , ( "queue", E.bool True )
        ]


{-| Start or queue a workflow of the backlog through the one route of the New
proposal panel, `POST /api/runs`, with the session's `X-CSRF-Token`.
-}
startFromBacklog :
    { csrf : String, workflow : String, params : List ( String, String ), by : String, queue : Bool }
    -> (Result Error BacklogOutcome -> msg)
    -> Cmd msg
startFromBacklog config toMsg =
    let
        body =
            { workflow = config.workflow, params = config.params, by = config.by }
    in
    Http.request
        { method = "POST"
        , headers =
            [ Http.header "X-CSRF-Token" config.csrf
            , Http.header "Accept" "application/json"
            ]
        , url = "/api/runs"
        , body =
            Http.jsonBody
                (if config.queue then
                    queueBody body

                 else
                    startBody body
                )
        , expect = expectBacklogStart toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


expectBacklogStart : (Result Error BacklogOutcome -> msg) -> Http.Expect msg
expectBacklogStart toMsg =
    Http.expectStringResponse toMsg <|
        \response ->
            case response of
                Http.BadUrl_ _ ->
                    Err Network

                Http.Timeout_ ->
                    Err Network

                Http.NetworkError_ ->
                    Err Network

                Http.BadStatus_ metadata body ->
                    if metadata.statusCode == 401 then
                        Err Unauthorized

                    else
                        Ok (BacklogRefused (refusalOf metadata.statusCode body))

                Http.GoodStatus_ _ body ->
                    case D.decodeString BacklogData.startedDecoder body of
                        Ok started ->
                            Ok (BacklogAccepted started)

                        Err err ->
                            Err (BadBody (D.errorToString err))


{-| `GET /api/step-runs/<key>/issue-proposals` (console API v3): the proposals
the step run's agent recorded. A console that does not serve it answers `404`.
-}
getStepRunIssueProposals : String -> (Result Error (List IssueData.Proposal) -> msg) -> Cmd msg
getStepRunIssueProposals key toMsg =
    Http.get
        { url = "/api/step-runs/" ++ Url.percentEncode key ++ "/issue-proposals"
        , expect = expectJson IssueData.stepRunProposalsDecoder toMsg
        }


{-| `GET /api/issue-proposals/<id>/similar`: the open issues of the target
repository that look like the proposal. It creates nothing.
-}
getIssueProposalSimilar : String -> (Result Error (List IssueData.Similar) -> msg) -> Cmd msg
getIssueProposalSimilar id toMsg =
    Http.get
        { url = issueProposalRoute id ++ "/similar"
        , expect = expectJson IssueData.similarDecoder toMsg
        }


issueProposalRoute : String -> String
issueProposalRoute id =
    "/api/issue-proposals/" ++ Url.percentEncode id


expectOutcome : (Result Error IssueData.Outcome -> msg) -> Http.Expect msg
expectOutcome toMsg =
    Http.expectStringResponse toMsg <|
        \response ->
            case response of
                Http.BadUrl_ _ ->
                    Err Network

                Http.Timeout_ ->
                    Err Network

                Http.NetworkError_ ->
                    Err Network

                Http.BadStatus_ metadata body ->
                    case metadata.statusCode of
                        401 ->
                            Err Unauthorized

                        code ->
                            Ok (IssueData.outcomeFromResponse code body)

                Http.GoodStatus_ _ body ->
                    Ok (IssueData.outcomeFromResponse 200 body)


issueWrite : String -> String -> String -> E.Value -> (Result Error IssueData.Outcome -> msg) -> Cmd msg
issueWrite csrf id action body toMsg =
    Http.request
        { method = "POST"
        , headers =
            [ Http.header "X-CSRF-Token" csrf
            , Http.header "Accept" "application/json"
            ]
        , url = issueProposalRoute id ++ "/" ++ action
        , body = Http.jsonBody body
        , expect = expectOutcome toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


{-| `POST /api/issue-proposals/<id>/create` with the session's CSRF token: it
opens the issue on GitHub, so the page sends it only after a person pressed the
button. `409` with similar issues creates nothing; `acknowledgeSimilar` says the
person read them.
-}
createIssueProposal :
    { csrf : String, id : String, by : String, acknowledgeSimilar : Bool }
    -> (Result Error IssueData.Outcome -> msg)
    -> Cmd msg
createIssueProposal config toMsg =
    issueWrite config.csrf
        config.id
        "create"
        (IssueData.createBody { by = config.by, acknowledgeSimilar = config.acknowledgeSimilar })
        toMsg


{-| `POST /api/issue-proposals/<id>/discard` with the person's name and reason.
-}
discardIssueProposal :
    { csrf : String, id : String, by : String, reason : String }
    -> (Result Error IssueData.Outcome -> msg)
    -> Cmd msg
discardIssueProposal config toMsg =
    issueWrite config.csrf
        config.id
        "discard"
        (IssueData.discardBody { by = config.by, reason = config.reason })
        toMsg


{-| `GET /api/library-proposals` (console API v6, `library-refactor-proposals`):
the libraries the selected space watches, the count per status and every
proposal. A console that does not serve it answers `404`.
-}
getLibraryProposals : (Result Error LibraryData.Listing -> msg) -> Cmd msg
getLibraryProposals toMsg =
    Http.get
        { url = "/api/library-proposals"
        , expect = expectJson LibraryData.listingDecoder toMsg
        }


libraryProposalRoute : String -> String
libraryProposalRoute id =
    "/api/library-proposals/" ++ Url.percentEncode id


expectLibraryOutcome : (Result Error LibraryData.Outcome -> msg) -> Http.Expect msg
expectLibraryOutcome toMsg =
    Http.expectStringResponse toMsg <|
        \response ->
            case response of
                Http.BadUrl_ _ ->
                    Err Network

                Http.Timeout_ ->
                    Err Network

                Http.NetworkError_ ->
                    Err Network

                Http.BadStatus_ metadata body ->
                    case metadata.statusCode of
                        401 ->
                            Err Unauthorized

                        code ->
                            Ok (LibraryData.outcomeFromResponse code body)

                Http.GoodStatus_ _ body ->
                    Ok (LibraryData.outcomeFromResponse 200 body)


libraryWrite : String -> String -> String -> E.Value -> (Result Error LibraryData.Outcome -> msg) -> Cmd msg
libraryWrite csrf id action body toMsg =
    Http.request
        { method = "POST"
        , headers =
            [ Http.header "X-CSRF-Token" csrf
            , Http.header "Accept" "application/json"
            ]
        , url = libraryProposalRoute id ++ "/" ++ action
        , body = Http.jsonBody body
        , expect = expectLibraryOutcome toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


{-| `POST /api/library-proposals/<id>/approve` with the session's CSRF token:
the console records the approval, then starts the generated dev workflow, so
the page sends it only after a person pressed the button.
-}
approveLibraryProposal :
    { csrf : String, id : String, by : String }
    -> (Result Error LibraryData.Outcome -> msg)
    -> Cmd msg
approveLibraryProposal config toMsg =
    libraryWrite config.csrf config.id "approve" (LibraryData.approveBody { by = config.by }) toMsg


{-| `POST /api/library-proposals/<id>/refuse` with the person's name and reason.
-}
refuseLibraryProposal :
    { csrf : String, id : String, by : String, reason : String }
    -> (Result Error LibraryData.Outcome -> msg)
    -> Cmd msg
refuseLibraryProposal config toMsg =
    libraryWrite config.csrf
        config.id
        "refuse"
        (LibraryData.refuseBody { by = config.by, reason = config.reason })
        toMsg
