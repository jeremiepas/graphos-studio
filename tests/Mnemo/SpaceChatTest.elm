module Mnemo.SpaceChatTest exposing (suite)

{-| The chat of a space (`mnemo-space-chat`): the decoders against the pinned
poc-graphos `console-chat` files, the request the page posts, the way a stream
builds an answer, and the views (citations, proposals that never run, errors).
No test reaches a console or a model.
-}

import Expect
import Html.Attributes as A
import Json.Decode as D
import Json.Encode as E
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.Decode as Decode exposing (Session)
import Mnemo.Fixtures as Fixtures
import Mnemo.RunControl as RunControl
import Mnemo.SpaceChat as SpaceChat exposing (Entry(..), Msg(..), Status(..))
import Mnemo.SpaceChatData as Data exposing (Event(..), Proposed, StreamMessage(..))
import Mnemo.State as State
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector as Selector


session : Session
session =
    { space = "poc", spaces = [ "poc" ], poll = 2, csrf = "csrf-poc", apiVersion = Nothing }


models : Data.ModelList
models =
    case D.decodeString Data.modelListDecoder Fixtures.chatModelsJson of
        Ok list ->
            list

        Err _ ->
            { models = [], default = "", space = "", limits = { maxTokens = Nothing, maxToolCalls = Nothing, maxToolBytes = Nothing } }


context : SpaceChat.Context
context =
    { csrf = Just "csrf-poc", space = Just "poc" }


{-| The chat as it is once the console listed the models of the space.
-}
ready : SpaceChat.Model
ready =
    SpaceChat.empty
        |> (\m -> { m | open = True, models = SpaceChat.Ready models })


{-| The frames of the pinned stream, cut as an SSE reader cuts them.
-}
frames : List ( String, String )
frames =
    Fixtures.chatStreamText
        |> String.split "\n\n"
        |> List.filter (\block -> String.trim block /= "")
        |> List.filterMap
            (\block ->
                case String.lines block of
                    eventLine :: dataLine :: _ ->
                        Just ( String.dropLeft 7 eventLine, String.dropLeft 6 dataLine )

                    _ ->
                        Nothing
            )


frameValue : Int -> String -> String -> E.Value
frameValue turn event data =
    E.object
        [ ( "turn", E.int turn )
        , ( "kind", E.string "frame" )
        , ( "event", E.string event )
        , ( "data", E.string data )
        ]


kindValue : Int -> String -> List ( String, E.Value ) -> E.Value
kindValue turn kind extra =
    E.object (( "turn", E.int turn ) :: ( "kind", E.string kind ) :: extra)


step : SpaceChat.Msg -> SpaceChat.Model -> SpaceChat.Model
step msg model =
    SpaceChat.update context msg model |> Tuple.first


typed : String -> SpaceChat.Model -> SpaceChat.Model
typed question =
    step (SetDraft question)


asked : String -> SpaceChat.Model
asked question =
    ready |> typed question |> step Send


{-| The model after `asked`, fed the given frames of turn 1.
-}
streamed : List ( String, String ) -> SpaceChat.Model
streamed list =
    List.foldl (\( event, data ) model -> step (GotStream (frameValue 1 event data)) model) (asked "What is running?") list


answerOf : SpaceChat.Model -> Maybe SpaceChat.Answer
answerOf model =
    SpaceChat.conversation "poc" model
        |> List.reverse
        |> List.filterMap
            (\entry ->
                case entry of
                    Answered answer ->
                        Just answer

                    Said _ ->
                        Nothing
            )
        |> List.head


statusOf : SpaceChat.Model -> Maybe Status
statusOf =
    answerOf >> Maybe.map .status


viewOf : SpaceChat.Model -> Query.Single SpaceChat.Msg
viewOf model =
    SpaceChat.view { space = Just "poc", signedIn = True } model
        |> Query.fromHtml


proposal : Proposed
proposal =
    { action = "retry", run = Just "run|poc|r1", step = Just "code", note = Just "use the fallback model" }


suite : Test
suite =
    describe "Mnemo.SpaceChat (mnemo-space-chat)"
        [ describe "the model list of GET /api/chat/models"
            [ test "decodes the pinned answer: space, default, limits and three models" <|
                \_ ->
                    Expect.equal
                        ( models.space, models.default, List.map .id models.models )
                        ( "poc", "claude-sonnet", [ "small", "claude-sonnet", "local-no-tools" ] )
            , test "keeps the context size, the tool flag, the source and the price" <|
                \_ ->
                    case models.models of
                        small :: sonnet :: noTools :: [] ->
                            Expect.equal
                                (List.map (\m -> { context = m.context, tools = m.tools, source = m.source, price = m.price }) [ small, sonnet, noTools ])
                                [ { context = 32768, tools = True, source = "profile", price = Nothing }
                                , { context = 200000, tools = True, source = "litellm", price = Just { input = 3, output = 15 } }
                                , { context = 8192, tools = False, source = "litellm", price = Nothing }
                                ]

                        _ ->
                            Expect.fail "expected three models"
            , test "reads the limits" <|
                \_ ->
                    Expect.equal ( models.limits.maxTokens, models.limits.maxToolCalls, models.limits.maxToolBytes )
                        ( Just 5000, Just 3, Just 2000 )
            , test "a model without a price or limits still decodes" <|
                \_ ->
                    D.decodeString Data.modelListDecoder """{"models":[{"id":"a","source":"profile","model":"a","context":10,"tools":true,"price":null}],"default":"a","space":"s"}"""
                        |> Result.map (\list -> List.map .price list.models)
                        |> Expect.equal (Ok [ Nothing ])
            , test "a model with no id is refused" <|
                \_ ->
                    D.decodeString Data.modelListDecoder """{"models":[{"source":"profile"}],"default":"a","space":"s"}"""
                        |> Result.map (always ())
                        |> Expect.err
            ]
        , describe "the events of POST /api/chat"
            [ test "the pinned stream is seven events in the order the console sends them" <|
                \_ ->
                    Expect.equal (List.map Tuple.first frames)
                        [ "start", "tool_call", "tool_result", "delta", "citation", "usage", "done" ]
            , test "each of them decodes" <|
                \_ ->
                    frames
                        |> List.map (\( event, data ) -> Data.eventDecoder event data)
                        |> Expect.equal
                            [ Ok (Start { model = "claude-sonnet", tools = True })
                            , Ok (ToolCall { id = "call-1", name = "get_run", arguments = """{"run":"run|poc|r1"}""" })
                            , Ok (ToolResult { id = "call-1", name = "get_run", ok = True, bytes = 479, truncated = False })
                            , Ok (Delta "The run run|poc|r1 is the one to look at.")
                            , Ok (CitationEvent { kind = "run", key = "run|poc|r1", href = "/runs/run%7Cpoc%7Cr1" })
                            , Ok
                                (UsageEvent
                                    { promptTokens = Just 1100
                                    , completionTokens = Just 70
                                    , totalTokens = Just 1170
                                    , cost = Just 0.00435
                                    , modelCalls = Just 2
                                    , toolCalls = Just 1
                                    }
                                )
                            , Ok Done
                            ]
            , test "a proposed action carries its optional fields as data" <|
                \_ ->
                    Expect.equal
                        (Data.eventDecoder "proposed_action" """{"proposed_action":{"action":"retry","run":"run|poc|r1","step":"code","note":"why"}}""")
                        (Ok (ProposedAction { action = "retry", run = Just "run|poc|r1", step = Just "code", note = Just "why" }))
            , test "a proposed action may name only its action" <|
                \_ ->
                    Expect.equal
                        (Data.eventDecoder "proposed_action" """{"proposed_action":{"action":"approve"}}""")
                        (Ok (ProposedAction { action = "approve", run = Nothing, step = Nothing, note = Nothing }))
            , test "an error event carries its code and message" <|
                \_ ->
                    Expect.equal (Data.eventDecoder "error" """{"code":"budget_exceeded","message":"too many tokens"}""")
                        (Ok (StreamError { code = "budget_exceeded", message = "too many tokens" }))
            , test "a usage with no cost or tokens is still a usage" <|
                \_ ->
                    Expect.equal (Data.eventDecoder "usage" """{"cost":null}""")
                        (Ok (UsageEvent { promptTokens = Nothing, completionTokens = Nothing, totalTokens = Nothing, cost = Nothing, modelCalls = Nothing, toolCalls = Nothing }))
            , test "an unknown event or a broken payload is an error, not a crash" <|
                \_ ->
                    Expect.equal
                        [ Data.eventDecoder "mystery" "{}" |> Result.map (always ()) |> isErr
                        , Data.eventDecoder "delta" "{" |> Result.map (always ()) |> isErr
                        , Data.eventDecoder "delta" "{}" |> Result.map (always ()) |> isErr
                        ]
                        [ True, True, True ]
            ]
        , describe "what chat-stream.js sends to the page"
            [ test "a frame, a refusal, a failure and the end decode with their turn" <|
                \_ ->
                    Expect.equal
                        (List.map (D.decodeValue Data.streamMessageDecoder)
                            [ frameValue 4 "delta" "{}"
                            , kindValue 4 "refused" [ ( "status", E.int 400 ), ( "message", E.string "unknown model x" ) ]
                            , kindValue 4 "failed" [ ( "message", E.string "Failed to fetch" ) ]
                            , kindValue 4 "end" []
                            ]
                        )
                        [ Ok ( 4, Frame { event = "delta", data = "{}" } )
                        , Ok ( 4, Refused { status = 400, message = "unknown model x" } )
                        , Ok ( 4, Failed "Failed to fetch" )
                        , Ok ( 4, Ended )
                        ]
            ]
        , describe "the request the page posts"
            [ test "the body is the model and the messages, the last one a user message" <|
                \_ ->
                    Data.requestBody "claude-sonnet" [ Data.User "hi", Data.Assistant "hello", Data.User "and?" ]
                        |> E.encode 0
                        |> Expect.equal """{"model":"claude-sonnet","messages":[{"role":"user","content":"hi"},{"role":"assistant","content":"hello"},{"role":"user","content":"and?"}]}"""
            , test "a long conversation keeps its newest forty messages, still ending on the question" <|
                \_ ->
                    let
                        turns =
                            List.concatMap (\n -> [ Data.User ("q" ++ String.fromInt n), Data.Assistant ("a" ++ String.fromInt n) ]) (List.range 1 30)
                                ++ [ Data.User "last" ]

                        sent =
                            Data.requestBody "m" turns
                                |> D.decodeValue (D.field "messages" (D.list (D.field "content" D.string)))
                                |> Result.withDefault []
                    in
                    Expect.equal ( List.length sent, List.reverse sent |> List.head ) ( 40, Just "last" )
            , test "a message over the console's size limit is cut to it" <|
                \_ ->
                    Data.requestBody "m" [ Data.User (String.repeat 25000 "x") ]
                        |> D.decodeValue (D.field "messages" (D.list (D.field "content" D.string)))
                        |> Result.map (List.map String.length)
                        |> Expect.equal (Ok [ Data.maxMessageChars ])
            , test "only finished answers go back to the model" <|
                \_ ->
                    let
                        done text =
                            Answered { model = "m", tools = True, calls = [], text = text, citations = [], proposals = [], usage = Nothing, status = Complete }

                        cut =
                            Answered { model = "m", tools = True, calls = [], text = "half", citations = [], proposals = [], usage = Nothing, status = Stopped }
                    in
                    SpaceChat.requestTurns [ Said "one", done "first", Said "two", cut ] "three"
                        |> Expect.equal [ Data.User "one", Data.Assistant "first", Data.User "two", Data.User "three" ]
            ]
        , describe "sending"
            [ test "a question starts a turn: the conversation has the question and a waiting answer" <|
                \_ ->
                    let
                        model =
                            asked "What is running?"
                    in
                    Expect.equal
                        { running = model.running, draft = model.draft, entries = List.length (SpaceChat.conversation "poc" model), status = statusOf model }
                        { running = Just { turn = 1, space = "poc" }, draft = "", entries = 2, status = Just Waiting }
            , test "the answer is labelled with the console's default model until the stream says more" <|
                \_ ->
                    Expect.equal (asked "q" |> answerOf |> Maybe.map .model) (Just "claude-sonnet")
            , test "the person's pick is remembered for the space and used for the next question" <|
                \_ ->
                    ready
                        |> step (PickModel "small")
                        |> typed "q"
                        |> step Send
                        |> answerOf
                        |> Maybe.map .model
                        |> Expect.equal (Just "small")
            , test "nothing is sent without a session token, a draft, or while an answer is coming" <|
                \_ ->
                    let
                        noToken =
                            ready |> typed "q" |> SpaceChat.update { context | csrf = Nothing } Send |> Tuple.first

                        blank =
                            ready |> typed "   " |> step Send

                        twice =
                            asked "q" |> typed "again" |> step Send
                    in
                    Expect.equal
                        ( noToken.running, SpaceChat.conversation "poc" blank, List.length (SpaceChat.conversation "poc" twice) )
                        ( Nothing, [], 2 )
            , test "nothing is sent before the models are listed" <|
                \_ ->
                    SpaceChat.empty |> typed "q" |> step Send |> .running |> Expect.equal Nothing
            , test "the conversation is kept per space" <|
                \_ ->
                    Expect.equal (SpaceChat.conversation "other" (asked "q")) []
            ]
        , describe "building an answer from the stream"
            [ test "the pinned stream makes a finished answer with its call, citation and usage" <|
                \_ ->
                    case streamed frames |> answerOf of
                        Just answer ->
                            Expect.equal
                                { text = answer.text
                                , status = answer.status
                                , calls = List.map (\call -> ( call.name, call.result )) answer.calls
                                , cited = List.map .key answer.citations
                                , cost = Maybe.andThen .cost answer.usage
                                }
                                { text = "The run run|poc|r1 is the one to look at."
                                , status = Complete
                                , calls = [ ( "get_run", Just { ok = True, bytes = 479, truncated = False } ) ]
                                , cited = [ "run|poc|r1" ]
                                , cost = Just 0.00435
                                }

                        Nothing ->
                            Expect.fail "no answer"
            , test "done ends the turn, so the next question can go" <|
                \_ ->
                    Expect.equal (streamed frames).running Nothing
            , test "an error event shows inline, keeps the text, and the turn is over with no done" <|
                \_ ->
                    let
                        model =
                            streamed
                                [ ( "start", """{"model":"claude-sonnet","tools":true}""" )
                                , ( "delta", """{"text":"part"}""" )
                                , ( "error", """{"code":"tool_calls_exceeded","message":"8 tool calls"}""" )
                                ]
                    in
                    Expect.equal
                        ( statusOf model, Maybe.map .text (answerOf model), model.running )
                        ( Just (Broken { code = "tool_calls_exceeded", message = "8 tool calls" }), Just "part", Nothing )
            , test "a stream that ends without done is reported as interrupted" <|
                \_ ->
                    let
                        model =
                            streamed [ ( "start", """{"model":"claude-sonnet","tools":true}""" ) ]
                                |> step (GotStream (kindValue 1 "end" []))
                    in
                    Expect.equal ( statusOf model, model.running )
                        ( Just (Broken { code = "interrupted", message = "The stream ended before the answer was complete." }), Nothing )
            , test "the end after done changes nothing" <|
                \_ ->
                    Expect.equal (streamed frames |> step (GotStream (kindValue 1 "end" [])) |> statusOf) (Just Complete)
            , test "a refusal of a missing endpoint says the console has no model endpoint" <|
                \_ ->
                    asked "q"
                        |> step (GotStream (kindValue 1 "refused" [ ( "status", E.int 404 ), ( "message", E.string "not found" ) ]))
                        |> statusOf
                        |> Expect.equal (Just (Broken { code = "404", message = "This console has no model endpoint." }))
            , test "a refused request without the token tells the person to reload" <|
                \_ ->
                    case
                        asked "q"
                            |> step (GotStream (kindValue 1 "refused" [ ( "status", E.int 403 ), ( "message", E.string "csrf" ) ]))
                            |> statusOf
                    of
                        Just (Broken failure) ->
                            Expect.equal (String.contains "Reload the page" failure.message) True

                        _ ->
                            Expect.fail "expected a refusal"
            , test "a lost connection is shown and ends the turn" <|
                \_ ->
                    let
                        model =
                            asked "q" |> step (GotStream (kindValue 1 "failed" [ ( "message", E.string "Failed to fetch" ) ]))
                    in
                    Expect.equal ( model.running, statusOf model )
                        ( Nothing, Just (Broken { code = "connection", message = "The connection to the console failed: Failed to fetch" }) )
            , test "a frame the page cannot read ends the turn with an error" <|
                \_ ->
                    let
                        model =
                            asked "q" |> step (GotStream (frameValue 1 "delta" "{"))
                    in
                    Expect.equal ( model.running, Maybe.map (\s -> s /= Waiting) (statusOf model) ) ( Nothing, Just True )
            , test "a message of another turn is ignored" <|
                \_ ->
                    Expect.equal (asked "q" |> step (GotStream (frameValue 9 "delta" """{"text":"x"}""")) |> answerOf |> Maybe.map .text) (Just "")
            , test "Stop ends the turn and marks the answer stopped" <|
                \_ ->
                    let
                        model =
                            streamed [ ( "delta", """{"text":"par"}""" ) ] |> step Stop
                    in
                    Expect.equal ( model.running, statusOf model, Maybe.map .text (answerOf model) ) ( Nothing, Just Stopped, Just "par" )
            , test "a new conversation drops the space's messages" <|
                \_ ->
                    Expect.equal (streamed frames |> step NewConversation |> SpaceChat.conversation "poc") []
            , test "a citation is listed once" <|
                \_ ->
                    let
                        citation =
                            ( "citation", """{"kind":"run","key":"run|poc|r1","href":"/runs/x"}""" )
                    in
                    Expect.equal (streamed [ citation, citation ] |> answerOf |> Maybe.map (.citations >> List.length)) (Just 1)
            ]
        , describe "the models of the space"
            [ test "opening the chat reads the models of the session's space" <|
                \_ ->
                    SpaceChat.empty |> step Toggle |> .models |> Expect.equal (SpaceChat.Loading "poc")
            , test "a console without a model endpoint (404) says so and offers no input" <|
                \_ ->
                    let
                        model =
                            { ready | models = SpaceChat.Loading "poc" } |> step (GotModels "poc" (Err Api.NotFound))
                    in
                    viewOf model
                        |> Expect.all
                            [ Query.has [ Selector.text "This console has no model endpoint." ]
                            , Query.hasNot [ Selector.tag "textarea" ]
                            ]
            , test "an answer for another space is dropped" <|
                \_ ->
                    ({ ready | models = SpaceChat.Loading "poc" } |> step (GotModels "other" (Ok models))).models
                        |> Expect.equal (SpaceChat.Loading "poc")
            , test "the console's default is the picked model until the person picks" <|
                \_ ->
                    Expect.equal (SpaceChat.pickedModel "poc" ready |> Maybe.map .id) (Just "claude-sonnet")
            , test "a pick the console no longer lists falls back to the default" <|
                \_ ->
                    Expect.equal (SpaceChat.pickedModel "poc" (step (PickModel "gone") ready) |> Maybe.map .id) (Just "claude-sonnet")
            , test "changing space reads the new space's models, and keeps the other conversation" <|
                \_ ->
                    let
                        withChat =
                            asked "q" |> step (GotStream (frameValue 1 "done" "{}"))

                        ( next, _ ) =
                            SpaceChat.spaceChanged { context | space = Just "other" } withChat
                    in
                    Expect.equal ( next.models, List.length (SpaceChat.conversation "poc" next) ) ( SpaceChat.Loading "other", 2 )
            ]
        , describe "the view"
            [ test "the picker shows each model with its context size and marks a model with no tools" <|
                \_ ->
                    viewOf ready
                        |> Expect.all
                            [ Query.has [ Selector.text "claude-sonnet · 200k" ]
                            , Query.has [ Selector.text "small · 32k" ]
                            , Query.has [ Selector.text "local-no-tools · 8k · no tools" ]
                            ]
            , test "the picked model's context and the no-tools badge are shown beside the picker" <|
                \_ ->
                    viewOf (step (PickModel "local-no-tools") ready)
                        |> Expect.all
                            [ Query.has [ Selector.text "8k context" ]
                            , Query.has [ Selector.class "badge-warning", Selector.text "no tools" ]
                            ]
            , test "the answer names its model and shows the usage line with the cost" <|
                \_ ->
                    viewOf (streamed frames)
                        |> Expect.all
                            [ Query.has [ Selector.class "badge", Selector.text "claude-sonnet" ]
                            , Query.has [ Selector.text "1100 prompt tokens" ]
                            , Query.has [ Selector.text "cost $0.00435" ]
                            ]
            , test "the answer is plain text, never markup" <|
                \_ ->
                    viewOf (streamed [ ( "delta", """{"text":"<b>bold</b> <script>x</script>"}""" ) ])
                        |> Expect.all
                            [ Query.has [ Selector.text "<b>bold</b> <script>x</script>" ]
                            , Query.hasNot [ Selector.tag "b" ]
                            , Query.hasNot [ Selector.tag "script" ]
                            ]
            , test "a tool call is a collapsed line with its size, its arguments inside" <|
                \_ ->
                    viewOf (streamed frames)
                        |> Expect.all
                            [ Query.find [ Selector.tag "details" ] >> Query.hasNot [ Selector.attribute (A.attribute "open" "") ]
                            , Query.has [ Selector.text " · ok · 479 bytes" ]
                            , Query.has [ Selector.class "spacechat-args", Selector.text """{"run":"run|poc|r1"}""" ]
                            ]
            , test "a run citation is a link that opens the run in the page" <|
                \_ ->
                    viewOf (streamed frames)
                        |> Query.find [ Selector.class "spacechat-open" ]
                        |> Event.simulate Event.click
                        |> Event.expect (OpenCitation { kind = "run", key = "run|poc|r1", href = "/runs/run%7Cpoc%7Cr1" })
            , test "a pull request citation opens in a new tab without an opener" <|
                \_ ->
                    viewOf (streamed [ ( "citation", """{"kind":"pull_request","key":"acme/repo#87","href":"https://github.com/acme/repo/pull/87"}""" ) ])
                        |> Query.find [ Selector.tag "a" ]
                        |> Expect.all
                            [ Query.has [ Selector.attribute (A.href "https://github.com/acme/repo/pull/87") ]
                            , Query.has [ Selector.attribute (A.target "_blank") ]
                            , Query.has [ Selector.attribute (A.rel "noopener noreferrer") ]
                            ]
            , test "an address that is not http(s) is never made a link" <|
                \_ ->
                    viewOf (streamed [ ( "citation", """{"kind":"pull_request","key":"x","href":"javascript:alert(1)"}""" ) ])
                        |> Query.hasNot [ Selector.tag "a" ]
            , test "a proposed action is a button that only asks the page to open its form" <|
                \_ ->
                    viewOf (streamed [ ( "proposed_action", """{"proposed_action":{"action":"retry","run":"run|poc|r1","step":"code","note":"use the fallback model"}}""" ) ])
                        |> Expect.all
                            [ Query.has [ Selector.text "Proposed: retry step code of run|poc|r1" ]
                            , Query.has [ Selector.text "Note: use the fallback model" ]
                            , Query.has [ Selector.text "Nothing is done until you confirm in the form." ]
                            , Query.find [ Selector.tag "button", Selector.containing [ Selector.text "Open the retry form" ] ]
                                >> Event.simulate Event.click
                                >> Event.expect (OpenProposal proposal)
                            ]
            , test "an error shows inline in the answer, as an alert" <|
                \_ ->
                    viewOf (streamed [ ( "error", """{"code":"context_exceeded","message":"too long"}""" ) ])
                        |> Query.find [ Selector.attribute (A.attribute "role" "alert") ]
                        |> Query.has [ Selector.text "context_exceeded: too long" ]
            , test "Send is disabled with no draft" <|
                \_ ->
                    viewOf ready
                        |> Query.find [ Selector.tag "button", Selector.containing [ Selector.text "Send" ] ]
                        |> Query.has [ Selector.disabled True ]
            , test "Send is enabled with a draft" <|
                \_ ->
                    viewOf (typed "q" ready)
                        |> Query.find [ Selector.tag "button", Selector.containing [ Selector.text "Send" ] ]
                        |> Query.has [ Selector.disabled False ]
            ]
        , describe "where a citation or a proposal leads"
            [ test "a run citation opens that run" <|
                \_ ->
                    Expect.equal (SpaceChat.citationTarget { kind = "run", key = "run|poc|r1", href = "" })
                        (Just { run = "run|poc|r1", step = Nothing })
            , test "a step run citation opens its run and its step" <|
                \_ ->
                    Expect.equal (SpaceChat.citationTarget { kind = "step_run", key = "steprun|poc|r1/code/-/2", href = "" })
                        (Just { run = "run|poc|r1", step = Just "code" })
            , test "a pull request citation leads nowhere in the page" <|
                \_ ->
                    Expect.equal (SpaceChat.citationTarget { kind = "pull_request", key = "x", href = "https://github.com/a/b/pull/1" }) Nothing
            , test "retry opens the run's step with the note, approve opens To approve, start the Backlog" <|
                \_ ->
                    Expect.equal
                        [ SpaceChat.proposalTarget proposal
                        , SpaceChat.proposalTarget { action = "approve", run = Nothing, step = Nothing, note = Nothing }
                        , SpaceChat.proposalTarget { action = "start", run = Nothing, step = Nothing, note = Just "x" }
                        , SpaceChat.proposalTarget { action = "cancel", run = Just "run|poc|r1", step = Nothing, note = Just "x" }
                        ]
                        [ { view = "runs", run = Just "run|poc|r1", step = Just "code", note = Just "use the fallback model" }
                        , { view = "approvals", run = Nothing, step = Nothing, note = Nothing }
                        , { view = "backlog", run = Nothing, step = Nothing, note = Nothing }
                        , { view = "runs", run = Just "run|poc|r1", step = Nothing, note = Nothing }
                        ]
            ]
        , describe "in the page"
            [ test "the drawer is closed by default and the header has a Chat button" <|
                \_ ->
                    App.view (withSession State.initialModel)
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.hasNot [ Selector.class "spacechat" ]
                            , Query.has [ Selector.tag "button", Selector.containing [ Selector.text "Chat" ] ]
                            ]
            , test "the Chat button opens the drawer for the selected space" <|
                \_ ->
                    withSession State.initialModel
                        |> pageUpdate (State.SpaceChatMsg Toggle)
                        |> App.view
                        |> Query.fromHtml
                        |> Query.has [ Selector.class "spacechat", Selector.containing [ Selector.text "Chat · poc" ] ]
            , test "a proposed retry selects the run and waits for its detail; nothing is sent" <|
                \_ ->
                    let
                        opened =
                            withSession State.initialModel
                                |> pageUpdate (State.SpaceChatMsg (OpenProposal proposal))
                    in
                    Expect.equal
                        { run = opened.selectedRun, pending = opened.pendingOpen, view = opened.listView, sending = RunControl.isSending opened.runControl }
                        { run = Just "run|poc|r1", pending = Just { run = "run|poc|r1", step = Just "code", note = Just "use the fallback model" }, view = "runs", sending = False }
            , test "once the run is read the step is open and the note is typed in the retry form, not sent" <|
                \_ ->
                    let
                        opened =
                            withSession State.initialModel
                                |> pageUpdate (State.SpaceChatMsg (OpenProposal { proposal | run = Just "run|console|r1" }))
                                |> pageUpdate (State.GotRun runDetailResult)
                    in
                    Expect.equal
                        { step = opened.selectedStep, note = opened.runControl.note, pending = opened.pendingOpen, sending = RunControl.isSending opened.runControl }
                        { step = Just "code", note = "use the fallback model", pending = Nothing, sending = False }
            , test "a proposed approval opens To approve and a proposed start opens the Backlog" <|
                \_ ->
                    let
                        open action =
                            withSession State.initialModel
                                |> pageUpdate (State.SpaceChatMsg (OpenProposal { action = action, run = Nothing, step = Nothing, note = Nothing }))
                                |> .listView
                    in
                    Expect.equal ( open "approve", open "start" ) ( "approvals", "backlog" )
            , test "a run citation opens the run in the Runs view" <|
                \_ ->
                    let
                        opened =
                            withSession State.initialModel
                                |> pageUpdate (State.SpaceChatMsg (OpenCitation { kind = "run", key = "run|poc|r1", href = "" }))
                    in
                    Expect.equal ( opened.listView, opened.selectedRun ) ( "runs", Just "run|poc|r1" )
            ]
        ]



-- HELPERS


withSession : State.Model -> State.Model
withSession model =
    { model | session = Just session }


pageUpdate : State.Msg -> State.Model -> State.Model
pageUpdate msg model =
    State.update msg model |> Tuple.first


runDetailResult : Result Api.Error Decode.RunDetail
runDetailResult =
    D.decodeString Decode.runDetailDecoder Fixtures.runJson
        |> Result.mapError (\err -> Api.BadBody (D.errorToString err))


isErr : Result e a -> Bool
isErr result =
    case result of
        Err _ ->
            True

        Ok _ ->
            False
