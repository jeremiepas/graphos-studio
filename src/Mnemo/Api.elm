port module Mnemo.Api exposing
    ( Error(..)
    , RunList
    , copyString
    , getGraph
    , getOrchestrator
    , getRun
    , getRuns
    , getSession
    , getStepRun
    , saveNote
    , saveTheme
    , selectSpace
    )

{-| The console's `/api` client. Every read keeps the same-origin session
cookie; the only write is the session's space selection, which carries the
session's `X-CSRF-Token`. That same route also takes the note and its tags in
the body and answers `200` with what it saved.
-}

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


{-| Copy a value to the clipboard through the browser. It is a port declared
here, where the state already imports the api, so the run list can copy a run
key without a state-import cycle. The boot glue writes the value.
-}
port copyString : String -> Cmd msg


{-| Store the chosen theme under `graphos-studio:theme`, the key the graph
Studio already reads, so both pages open in the same theme. The boot glue wraps
the write in try/catch: a browser without storage does not fail the page.
-}
port saveTheme : String -> Cmd msg
