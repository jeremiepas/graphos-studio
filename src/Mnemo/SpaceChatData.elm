module Mnemo.SpaceChatData exposing
    ( ChatModel
    , Citation
    , Event(..)
    , Limits
    , ModelList
    , Price
    , Proposed
    , StreamMessage(..)
    , Turn(..)
    , Usage
    , eventDecoder
    , maxMessageChars
    , maxMessages
    , modelListDecoder
    , requestBody
    , streamMessageDecoder
    )

{-| The shapes of the console chat (poc-graphos `console-chat`, #125): the
answer of `GET /api/chat/models`, the Server-Sent Events of `POST /api/chat`
as `chat-stream.js` hands them over, and the body the page posts.

Decoders are tolerant of an optional field that is missing or `null` (a price,
a cost, a note) and strict about the fields a line cannot be drawn without.

-}

import Json.Decode as D exposing (Decoder)
import Json.Encode as E


{-| What the console accepts in one request, from `Domain/Chat.hs`: at most
this many messages, each at most this many characters.
-}
maxMessages : Int
maxMessages =
    40


maxMessageChars : Int
maxMessageChars =
    20000


{-| Dollars per million tokens, when the model has a price.
-}
type alias Price =
    { input : Float
    , output : Float
    }


type alias ChatModel =
    { id : String
    , source : String
    , model : String
    , context : Int
    , tools : Bool
    , price : Maybe Price
    }


type alias Limits =
    { maxTokens : Maybe Int
    , maxToolCalls : Maybe Int
    , maxToolBytes : Maybe Int
    }


type alias ModelList =
    { models : List ChatModel
    , default : String
    , space : String
    , limits : Limits
    }


modelListDecoder : Decoder ModelList
modelListDecoder =
    D.map4 ModelList
        (D.field "models" (D.list modelDecoder))
        (D.field "default" D.string)
        (D.field "space" D.string)
        (D.oneOf [ D.field "limits" limitsDecoder, D.succeed (Limits Nothing Nothing Nothing) ])


modelDecoder : Decoder ChatModel
modelDecoder =
    D.map6 ChatModel
        (D.field "id" D.string)
        (D.field "source" D.string)
        (D.field "model" D.string)
        (D.field "context" D.int)
        (D.field "tools" D.bool)
        (optional "price" priceDecoder)


priceDecoder : Decoder Price
priceDecoder =
    D.map2 Price
        (D.field "input" D.float)
        (D.field "output" D.float)


limitsDecoder : Decoder Limits
limitsDecoder =
    D.map3 Limits
        (optional "max_tokens" D.int)
        (optional "max_tool_calls" D.int)
        (optional "max_tool_bytes" D.int)


optional : String -> Decoder a -> Decoder (Maybe a)
optional name decoder =
    D.oneOf
        [ D.field name (D.nullable decoder)
        , D.succeed Nothing
        ]



-- THE STREAM


{-| An object the answer relies on: a run, a step run or a pull request. `href`
is a console path, or the pull request URL.
-}
type alias Citation =
    { kind : String
    , key : String
    , href : String
    }


{-| An action the model proposes, as data. Nothing is done by it: the page
opens the existing form and the person confirms there.
-}
type alias Proposed =
    { action : String
    , run : Maybe String
    , step : Maybe String
    , note : Maybe String
    }


type alias Usage =
    { promptTokens : Maybe Int
    , completionTokens : Maybe Int
    , totalTokens : Maybe Int
    , cost : Maybe Float
    , modelCalls : Maybe Int
    , toolCalls : Maybe Int
    }


{-| One event of the stream. `ToolCall` keeps its arguments as compact JSON
text: the page shows them and never interprets them.
-}
type Event
    = Start { model : String, tools : Bool }
    | ToolCall { id : String, name : String, arguments : String }
    | ToolResult { id : String, name : String, ok : Bool, bytes : Int, truncated : Bool }
    | ProposedAction Proposed
    | Delta String
    | CitationEvent Citation
    | UsageEvent Usage
    | StreamError { code : String, message : String }
    | Done


{-| Decode one event from its name and its `data` text.
-}
eventDecoder : String -> String -> Result String Event
eventDecoder name data =
    case D.decodeString (payload name) data of
        Ok event ->
            Ok event

        Err err ->
            Err ("the " ++ name ++ " event could not be read: " ++ D.errorToString err)


payload : String -> Decoder Event
payload name =
    case name of
        "start" ->
            D.map2 (\model tools -> Start { model = model, tools = tools })
                (D.field "model" D.string)
                (D.oneOf [ D.field "tools" D.bool, D.succeed False ])

        "tool_call" ->
            D.map3 (\id toolName arguments -> ToolCall { id = id, name = toolName, arguments = arguments })
                (D.field "id" D.string)
                (D.field "name" D.string)
                (D.oneOf
                    [ D.field "arguments" (D.value |> D.map (E.encode 0))
                    , D.succeed "{}"
                    ]
                )

        "tool_result" ->
            D.map5 (\id toolName ok bytes truncated -> ToolResult { id = id, name = toolName, ok = ok, bytes = bytes, truncated = truncated })
                (D.field "id" D.string)
                (D.field "name" D.string)
                (D.field "ok" D.bool)
                (D.oneOf [ D.field "bytes" D.int, D.succeed 0 ])
                (D.oneOf [ D.field "truncated" D.bool, D.succeed False ])

        "proposed_action" ->
            D.map ProposedAction
                (D.field "proposed_action"
                    (D.map4 Proposed
                        (D.field "action" D.string)
                        (optional "run" D.string)
                        (optional "step" D.string)
                        (optional "note" D.string)
                    )
                )

        "delta" ->
            D.map Delta (D.field "text" D.string)

        "citation" ->
            D.map CitationEvent
                (D.map3 Citation
                    (D.field "kind" D.string)
                    (D.field "key" D.string)
                    (D.field "href" D.string)
                )

        "usage" ->
            D.map UsageEvent
                (D.map6 Usage
                    (optional "prompt_tokens" D.int)
                    (optional "completion_tokens" D.int)
                    (optional "total_tokens" D.int)
                    (optional "cost" D.float)
                    (optional "model_calls" D.int)
                    (optional "tool_calls" D.int)
                )

        "error" ->
            D.map2 (\code message -> StreamError { code = code, message = message })
                (D.field "code" D.string)
                (D.field "message" D.string)

        "done" ->
            D.succeed Done

        other ->
            D.fail ("unknown event " ++ other)


{-| What `chat-stream.js` sends through the `chatEvents` port, with its turn.
-}
type StreamMessage
    = Frame { event : String, data : String }
    | Refused { status : Int, message : String }
    | Failed String
    | Ended


streamMessageDecoder : Decoder ( Int, StreamMessage )
streamMessageDecoder =
    D.field "turn" D.int
        |> D.andThen
            (\turn ->
                D.field "kind" D.string
                    |> D.andThen
                        (\kind ->
                            case kind of
                                "frame" ->
                                    D.map2 (\event data -> ( turn, Frame { event = event, data = data } ))
                                        (D.field "event" D.string)
                                        (D.field "data" D.string)

                                "refused" ->
                                    D.map2 (\status message -> ( turn, Refused { status = status, message = message } ))
                                        (D.field "status" D.int)
                                        (D.field "message" D.string)

                                "failed" ->
                                    D.map (\message -> ( turn, Failed message ))
                                        (D.field "message" D.string)

                                "end" ->
                                    D.succeed ( turn, Ended )

                                other ->
                                    D.fail ("unknown message " ++ other)
                        )
            )



-- THE REQUEST


{-| One message of the conversation sent to the console.
-}
type Turn
    = User String
    | Assistant String


{-| The body of `POST /api/chat`: the model and the messages, the last one a
`user` message. The newest `maxMessages` messages are kept and each is cut to
`maxMessageChars`, so the console does not refuse a long conversation.
-}
requestBody : String -> List Turn -> E.Value
requestBody model turns =
    E.object
        [ ( "model", E.string model )
        , ( "messages"
          , E.list encodeTurn (List.drop (List.length turns - maxMessages) turns)
          )
        ]


encodeTurn : Turn -> E.Value
encodeTurn turn =
    case turn of
        User content ->
            E.object [ ( "role", E.string "user" ), ( "content", E.string (String.left maxMessageChars content) ) ]

        Assistant content ->
            E.object [ ( "role", E.string "assistant" ), ( "content", E.string (String.left maxMessageChars content) ) ]
