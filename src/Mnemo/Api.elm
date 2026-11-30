module Mnemo.Api exposing
    ( Error(..)
    , RunList
    , writes
    , beatOrchestrator
    , getGraph
    , getOrchestrator
    , getOrchestrators
    , getRun
    , getRuns
    , getSession
    , getStepRun
    , orchestratorWrite
    , OrchestratorWrite
    , saveNote
    , selectSpace
    , startOrchestrator
    , stopOrchestrator
    )


{-| The console's `/api` client. Every read keeps the same-origin session
cookie; the writes are the space selection, the note, and the Start, Stop and
Beat now of an orchestrator. They all carry the session's `X-CSRF-Token` and no
credential.
-}

import Http
import Json.Decode as D
import Json.Encode as E
import Mnemo.Decode as Decode exposing (Graph, Orchestrator, Orchestrators, Run, RunDetail, SavedNote, Session, StepRunDetail, WriteOutcome)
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
    , "POST /api/orchestrators/<name>/start"
    , "POST /api/orchestrators/<name>/stop"
    , "POST /api/orchestrators/<name>/beat"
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
expectWrite : D.Decoder WriteOutcome -> (Result Error WriteOutcome -> msg) -> Http.Expect msg
expectWrite decoder toMsg =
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
        , expect = expectWrite Decode.writeOutcomeDecoder toMsg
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
