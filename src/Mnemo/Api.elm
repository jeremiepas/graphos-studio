module Mnemo.Api exposing
    ( Error(..)
    , RunList
    , StartOutcome(..)
    , answerBody
    , answerQuestion
    , approveBody
    , approveGate
    , getGraph
    , getOrchestrator
    , getRun
    , getRuns
    , getSession
    , getStepRun
    , getWorkflows
    , saveNote
    , selectSpace
    , startBody
    , startRun
    )

{-| The console's `/api` client. Every read keeps the same-origin session
cookie; the writes are the session's space selection (`X-CSRF-Token`), the
note and its tags on the same route, and the writes of `mnemo-new-proposal`
(`mnemo-workbench`): the start of a run through `POST /api/runs`, and the
answer or approval of a question or gate through the console's own write
route, each with the session's `X-CSRF-Token` and no credential. -}

import Http
import Json.Decode as D
import Json.Encode as E
import Mnemo.Decode as Decode exposing (Graph, Orchestrator, Run, RunDetail, SavedNote, Session, StepRunDetail)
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


getSession : (Result Error Session -> msg) -> Cmd msg
getSession toMsg =
    Http.get
        { url = "/api/session"
        , expect = expectJson Decode.sessionDecoder toMsg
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


getRun : String -> (Result Error RunDetail -> msg) -> Cmd msg
getRun key toMsg =
    Http.get
        { url = "/api/runs/" ++ Url.percentEncode key
        , expect = expectJson Decode.runDetailDecoder toMsg
        }


getGraph : String -> (Result Error Graph -> msg) -> Cmd msg
getGraph key toMsg =
    Http.get
        { url = "/api/runs/" ++ Url.percentEncode key ++ "/graph"
        , expect = expectJson Decode.graphDecoder toMsg
        }


getStepRun : String -> (Result Error StepRunDetail -> msg) -> Cmd msg
getStepRun key toMsg =
    Http.get
        { url = "/api/step-runs/" ++ Url.percentEncode key
        , expect = expectJson Decode.stepRunDetailDecoder toMsg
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
        , body = Http.jsonBody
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


{-| The result of a write of a question or gate: the status the console read,
its message when it says one, and the author it recorded. A `200` records the
author and the time; a `409` names the decision that won and its author; a
`422` carries the console's message.
-}
type alias WriteResult =
    { status : Int
    , message : String
    , author : Maybe String
    }


{-| The two answers a start of a run can take: the console accepted (`202`,
the run and its launch), or it refused with a status and what it said. -}
type StartOutcome
    = Accepted Decode.StartAnswer
    | Refused Decode.Refusal


{-| The routes are the console's own. An answer and an approval are written
per step run, the identifier the `waiting` step carries in the thread, so
`mnemo-decisions` and this page write the same decision at the same place. -}
answerRoute : String -> String -> String
answerRoute run stepRun =
    "/api/runs/" ++ Url.percentEncode run ++ "/step-runs/" ++ Url.percentEncode stepRun ++ "/answer"


approveRoute : String -> String -> String
approveRoute run stepRun =
    "/api/runs/" ++ Url.percentEncode run ++ "/step-runs/" ++ Url.percentEncode stepRun ++ "/approve"


{-| The start's body, no key beyond `workflow`, `params` and `by`: the body
`POST /api/runs` takes, the `by` the person typed. -}
startBody : { workflow : String, params : List ( String, String ), by : String } -> E.Value
startBody config =
    E.object
        [ ( "workflow", E.string config.workflow )
        , ( "params", E.object (List.map (\( name, value ) -> ( name, E.string value )) config.params) )
        , ( "by", E.string config.by )
        ]


{-| The body an answer carries: the fields of the answer schema, filled, and
the `by` of the person who signs it. -}
answerBody : { answer : List ( String, String ), by : String } -> E.Value
answerBody config =
    E.object
        [ ( "answer", E.object (List.map (\( name, value ) -> ( name, E.string value )) config.answer) )
        , ( "by", E.string config.by )
        ]


{-| The body an approval carries: the `by` of the person who approves. -}
approveBody : { by : String } -> E.Value
approveBody config =
    E.object
        [ ( "by", E.string config.by )
        ]


writeResultDecoder : D.Decoder WriteResult
writeResultDecoder =
    D.map3 WriteResult
        (D.oneOf [ D.field "status" D.int, D.succeed 0 ])
        (D.oneOf [ D.field "message" D.string, D.succeed "" ])
        (D.maybe (D.field "author" D.string))


{-| The `GET /api/workflows` read: for the selected space, the startable
workflows in the order the console gives them. A console that does not serve
the route answers `404`, which the page shows as "not served". -}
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
the status alone when it said nothing. -}
refusalOf : Int -> String -> Decode.Refusal
refusalOf status body =
    case D.decodeString Decode.refusalDecoder body of
        Ok refusal ->
            { refusal | status = status }

        Err _ ->
            { status = status, message = "", key = Nothing, run = Nothing }


{-| The write of a start of a run: `POST /api/runs` with the session's
`X-CSRF-Token`, the workflow, its parameters and the `by`. A `202` answers the
run and its launch; every refusal is a status and what the console said. -}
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


{-| What a write recorded, from the body when the console said one. -}
written : Int -> String -> WriteResult
written status body =
    case D.decodeString writeResultDecoder body of
        Ok result ->
            { result | status = status }

        Err _ ->
            { status = status, message = "", author = Nothing }


{-| The write of a question's answer, on the console's own route for the gate
the run waits on, with the session's `X-CSRF-Token`. An item is answered only
after the console answered `200`. -}
answerQuestion :
    { csrf : String, run : String, stepRun : String, answer : List ( String, String ), by : String }
    -> (Result Error WriteResult -> msg)
    -> Cmd msg
answerQuestion config toMsg =
    Http.request
        { method = "POST"
        , headers =
            [ Http.header "X-CSRF-Token" config.csrf
            , Http.header "Accept" "application/json"
            ]
        , url = answerRoute config.run config.stepRun
        , body = Http.jsonBody (answerBody { answer = config.answer, by = config.by })
        , expect = expectWrite toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


{-| The write of an approval, on the console's own route for the gate, with
the session's `X-CSRF-Token`. -}
approveGate :
    { csrf : String, run : String, stepRun : String, by : String }
    -> (Result Error WriteResult -> msg)
    -> Cmd msg
approveGate config toMsg =
    Http.request
        { method = "POST"
        , headers =
            [ Http.header "X-CSRF-Token" config.csrf
            , Http.header "Accept" "application/json"
            ]
        , url = approveRoute config.run config.stepRun
        , body = Http.jsonBody (approveBody { by = config.by })
        , expect = expectWrite toMsg
        , timeout = Nothing
        , tracker = Nothing
        }
