module Mnemo.ChatTest exposing (suite)

{-| The chat of the selected node (`mnemo-node-chat`, groups 1 to 3): the turn
decoder, the pure `merge` and `group`, the state and polling rules, and the
view. The transcripts are the real poc-graphos files (`step-run-transcript` and
`step-run-transcript-live`); only the `source: none` answer is hand-made.
-}

import Expect
import Html.Attributes as A
import Json.Decode as D
import Mnemo.Api as Api
import Mnemo.App as App
import Mnemo.Chat as Chat
import Mnemo.Decode as Decode exposing (TurnKind(..))
import Mnemo.Fixtures as Fixtures
import Mnemo.State as State
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time


page : String -> Decode.Transcript
page json =
    case D.decodeString Decode.transcriptDecoder json of
        Ok p ->
            p

        Err err ->
            -- an impossible page makes the test that uses it fail on its content
            { key = D.errorToString err, status = "", live = False, source = "decode-failed", turns = [], next = -1, truncated = False, unavailable = Nothing }


turn : Int -> TurnKind -> Decode.Turn
turn index kind =
    { index = index, kind = kind }


call : Int -> String -> Decode.Turn
call index id =
    turn index (ToolCallTurn { id = id, name = "read", arguments = "{}" })


result : Int -> String -> String -> Decode.Turn
result index id output =
    turn index (ToolResultTurn { id = id, output = output, error = False })


pageOf : Bool -> Int -> List Decode.Turn -> Decode.Transcript
pageOf live next turns =
    { key = "k", status = "running", live = live, source = "delegate", turns = turns, next = next, truncated = False, unavailable = Nothing }


runKey : String
runKey =
    "run|poc|w-ins"


stepRunKey : String -> String
stepRunKey step =
    "steprun|poc|w-ins/" ++ step ++ "/-/1"


stepOf : String -> String -> Decode.Step
stepOf id status =
    { id = id
    , status = status
    , reason = Nothing
    , stepRuns =
        [ { key = stepRunKey id
          , item = Nothing
          , attempt = 1
          , status = status
          , reason = Nothing
          , started = "2026-12-01T10:00:00Z"
          , ended = Nothing
          }
        ]
    , gate = Nothing
    }


detail : String -> String -> Maybe Decode.StepRunLog -> Decode.StepRunDetail
detail step status log =
    { key = stepRunKey step
    , status = status
    , attempt = 1
    , reason = Nothing
    , started = Just "2026-12-01T10:00:00Z"
    , ended = Nothing
    , cardTokens = 0
    , promptTokens = 0
    , output = Nothing
    , outputText = Nothing
    , page = Nothing
    , trace = Nothing
    , log = log
    , traceId = Nothing
    , spanId = Nothing
    , grafanaUrl = Nothing
    , logPruned = False
    , evidenceChecks = []
    , changes = Nothing
    , grants = []
    }


{-| Steps s4 (passed), s5 (running) and `gate` (a human step).
-}
base : State.Model
base =
    let
        initial =
            State.initialModel
    in
    { initial
        | selectedRun = Just runKey
        , runDetail =
            Just
                { run =
                    { key = runKey
                    , workflow = "w"
                    , status = "running"
                    , started = "2026-12-01T10:00:00Z"
                    , ended = Nothing
                    , stepRuns = 3
                    , waiting = 0
                    , tokens = Nothing
                    , params = Nothing
                    , stoppedBy = Nothing
                    , held = False
                    }
                , steps = [ stepOf "s4" "passed", stepOf "s5" "running", stepOf "gate" "waiting" ]
                }
        , graph =
            Just
                { run = runKey
                , workflow = "w"
                , nodes =
                    [ { id = "s4", executor = "delegate", layer = 0, foreach = False }
                    , { id = "s5", executor = "delegate", layer = 1, foreach = False }
                    , { id = "gate", executor = "human", layer = 2, foreach = False }
                    ]
                , edges = []
                }
    }


open : String -> State.Model -> State.Model
open step model =
    State.update (State.SelectNode step) model |> Tuple.first


answer : String -> String -> State.Model -> State.Model
answer step json model =
    State.update (State.GotTranscript (stepRunKey step) (Ok (page json))) model |> Tuple.first


withDetail : String -> String -> Maybe Decode.StepRunLog -> State.Model -> State.Model
withDetail step status log model =
    State.update (State.GotStepRun (Ok (detail step status log))) model |> Tuple.first


html : State.Model -> Query.Single State.Msg
html model =
    App.view model |> Query.fromHtml


chatOf : State.Model -> Maybe Chat.Chat
chatOf model =
    model.chat


suite : Test
suite =
    describe "mnemo-node-chat"
        [ decoding
        , merging
        , grouping
        , state
        , views
        ]


decoding : Test
decoding =
    describe "Decode.transcriptDecoder"
        [ test "the real finished fixture: every turn, in order, with its fields" <|
            \_ ->
                Expect.equal
                    (List.map .kind (page Fixtures.transcriptJson).turns)
                    [ StepTurn { phase = "start", tokens = Nothing, cost = Nothing }
                    , ToolCallTurn { id = "yXTvo2mogrvdIbolfRrQjazq9USKvtv9", name = "read", arguments = "{\"path\":\"README.md\"}" }
                    , ToolResultTurn { id = "yXTvo2mogrvdIbolfRrQjazq9USKvtv9", output = "Read file README.md, lines 1-3\n1: # Sample Project\n2: \n3: A tiny readme.", error = False }
                    , StepTurn { phase = "finish", tokens = Just 15115, cost = Just 0 }
                    , StepTurn { phase = "start", tokens = Nothing, cost = Nothing }
                    , AssistantTurn "The first line of `README.md` is:\n\n```\n# Sample Project\n```"
                    ]
        , test "tokens as an object are summed, a number and null are read as before" <|
            \_ ->
                let
                    json =
                        """{"key":"k","next":3,"turns":[{"index":0,"kind":"step","phase":"finish","tokens":{"input":10,"output":2,"reasoning":1,"cache":{"read":5,"write":0}}},
                                                       {"index":1,"kind":"step","phase":"finish","tokens":7},
                                                       {"index":2,"kind":"step","phase":"finish","tokens":null}]}"""
                in
                Expect.equal (List.map .kind (page json).turns)
                    [ StepTurn { phase = "finish", tokens = Just 13, cost = Nothing }
                    , StepTurn { phase = "finish", tokens = Just 7, cost = Nothing }
                    , StepTurn { phase = "finish", tokens = Nothing, cost = Nothing }
                    ]
        , test "the answer's own fields" <|
            \_ ->
                let
                    p =
                        page Fixtures.transcriptLiveJson
                in
                Expect.equal { a = ( p.live, p.next ), b = ( p.source, p.status ) } { a = ( True, 4 ), b = ( "delegate", "running" ) }
        , test "a source none answer carries its reason and no turn" <|
            \_ ->
                let
                    p =
                        page Fixtures.transcriptNoneJson
                in
                Expect.equal ( p.source, p.turns, p.unavailable ) ( "none", [], Just "this step run started before transcripts existed" )
        , test "unknown fields are ignored, an error result and a truncated turn decode" <|
            \_ ->
                let
                    json =
                        """{"key":"k","status":"passed","live":false,"source":"delegate","next":2,"future":1,
                           "turns":[{"index":0,"kind":"tool_result","id":"c","output":{"a":1},"error":true,"extra":[]},
                                    {"index":1,"kind":"truncated"}]}"""
                in
                Expect.equal (List.map .kind (page json).turns)
                    [ ToolResultTurn { id = "c", output = "{\"a\":1}", error = True }, TruncatedTurn ]
        , test "an unknown kind is a generic text turn" <|
            \_ ->
                let
                    json =
                        """{"key":"k","next":1,"turns":[{"index":0,"kind":"hologram","text":"hello"}]}"""
                in
                Expect.equal (List.map .kind (page json).turns) [ Generic "hologram" "hello" ]
        , test "the step-run log decodes with its truncation flags" <|
            \_ ->
                case D.decodeString Decode.stepRunDetailDecoder """{"key":"k","status":"passed","attempt":1,"log":{"bytes":5,"stdout":"out","stderr":"err","truncated":{"stdout":true,"stderr":false}}}""" of
                    Ok d ->
                        Expect.equal d.log (Just { stdout = "out", stderr = "err", stdoutTruncated = True, stderrTruncated = False })

                    Err err ->
                        Expect.fail (D.errorToString err)
        , test "the transcript url carries the key encoded and after" <|
            \_ ->
                Expect.equal (Api.transcriptUrl "steprun|p/s/-/1" 12) "/api/step-runs/steprun%7Cp%2Fs%2F-%2F1/transcript?after=12"
        ]


merging : Test
merging =
    describe "Chat.merge"
        [ test "appends only the turns it did not have" <|
            \_ ->
                let
                    first =
                        Chat.merge (pageOf True 2 [ turn 0 (UserTurn "a"), turn 1 (AssistantTurn "b") ]) (Chat.empty "k")

                    second =
                        Chat.merge (pageOf True 3 [ turn 1 (AssistantTurn "b"), turn 2 (AssistantTurn "c") ]) first
                in
                Expect.equal (List.map .index second.turns) [ 0, 1, 2 ]
        , test "an answer repeated adds nothing" <|
            \_ ->
                let
                    p =
                        pageOf True 2 [ turn 0 (UserTurn "a"), turn 1 (AssistantTurn "b") ]

                    once =
                        Chat.merge p (Chat.empty "k")
                in
                Expect.equal (Chat.merge p once) once
        , test "sets next and live, and next never goes back" <|
            \_ ->
                let
                    live =
                        Chat.merge (pageOf True 5 [ turn 4 (UserTurn "a") ]) (Chat.empty "k")

                    done =
                        Chat.merge (pageOf False 2 []) live
                in
                Expect.equal { a = ( live.live, live.next ), b = ( done.live, done.next ) } { a = ( True, 5 ), b = ( False, 5 ) }
        ]


grouping : Test
grouping =
    describe "Chat.group"
        [ test "a result goes into the card of its call, which comes first" <|
            \_ ->
                case Chat.group [ call 0 "c", result 1 "c" "out" ] of
                    [ Chat.Card card ] ->
                        Expect.equal card.result (Just { output = "out", error = False })

                    other ->
                        Expect.fail (Debug.toString (List.length other))
        , test "a result that arrives in a later page still goes into its call" <|
            \_ ->
                let
                    chat =
                        Chat.empty "k"
                            |> Chat.merge (pageOf True 1 [ call 0 "c" ])
                            |> Chat.merge (pageOf True 3 [ turn 1 (AssistantTurn "x"), result 2 "c" "late" ])
                in
                case Chat.group chat.turns of
                    [ Chat.Card card, Chat.Bubble _ _ _ ] ->
                        Expect.equal (Maybe.map .output card.result) (Just "late")

                    _ ->
                        Expect.fail "expected a card and a bubble"
        , test "a call with no result yet has none" <|
            \_ ->
                case Chat.group [ call 0 "c" ] of
                    [ Chat.Card card ] ->
                        Expect.equal card.result Nothing

                    _ ->
                        Expect.fail "expected one card"
        , test "consecutive output turns make one block, split by another turn" <|
            \_ ->
                case
                    Chat.group
                        [ turn 0 (OutputTurn "a"), turn 1 (OutputTurn "b"), turn 2 (AssistantTurn "m"), turn 3 (OutputTurn "c") ]
                of
                    [ Chat.OutputBlock _ first, Chat.Bubble _ _ _, Chat.OutputBlock _ second ] ->
                        Expect.equal ( first, second ) ( [ "a", "b" ], [ "c" ] )

                    _ ->
                        Expect.fail "expected block, bubble, block"
        , test "an orphan result is kept as its own item" <|
            \_ ->
                case Chat.group [ result 0 "nobody" "x" ] of
                    [ Chat.OrphanResult r ] ->
                        Expect.equal r.id "nobody"

                    _ ->
                        Expect.fail "expected one orphan"
        , test "pretty-printing: JSON objects get two spaces, other text is untouched" <|
            \_ ->
                Expect.equal
                    ( Chat.prettyJson "{\"a\":1}", Chat.prettyJson "plain text", Chat.prettyJson "{not json" )
                    ( "{\n  \"a\": 1\n}", "plain text", "{not json" )
        , test "stripAnsi removes the colour codes of opencode's output" <|
            \_ ->
                Expect.equal (Chat.stripAnsi "\u{001B}[0m→ \u{001B}[0mRead src/Mnemo") "→ Read src/Mnemo"
        , test "stripAnsi removes CSI with parameters and intermediate bytes, and cursor codes" <|
            \_ ->
                Expect.equal (Chat.stripAnsi "\u{001B}[1;31mred\u{001B}[0m \u{001B}[2K\u{001B}[10;5Hend \u{001B}[?25l.") "red end ."
        , test "stripAnsi removes OSC ended by BEL or by ESC backslash" <|
            \_ ->
                Expect.equal (Chat.stripAnsi "a\u{001B}]0;title\u{0007}b\u{001B}]8;;http://x\u{001B}\\c") "abc"
        , test "stripAnsi removes other lone escape sequences, and a trailing ESC" <|
            \_ ->
                Expect.equal (Chat.stripAnsi "a\u{001B}7b\u{001B}=c\u{001B}") "abc"
        , test "stripAnsi leaves plain text, newlines and unicode unchanged" <|
            \_ ->
                Expect.equal (Chat.stripAnsi "line one\n\ttab → café [0m") "line one\n\ttab → café [0m"
        ]


state : Test
state =
    describe "state and polling"
        [ test "OpenStepRun starts a chat that has read nothing yet (after=0)" <|
            \_ ->
                case chatOf (open "s4" base) of
                    Just chat ->
                        Expect.equal { key = chat.key, next = chat.next, loading = chat.loading, live = chat.live, turns = chat.turns } { key = stepRunKey "s4", next = 0, loading = True, live = False, turns = [] }

                    Nothing ->
                        Expect.fail "no chat"
        , test "a live answer turns polling on, live false turns it off" <|
            \_ ->
                let
                    opened =
                        open "s5" base

                    live =
                        answer "s5" Fixtures.transcriptLiveJson opened

                    done =
                        answer "s5" """{"key":"steprun|poc|w-ins/s5/-/1","status":"passed","live":false,"source":"delegate","turns":[],"next":2}""" (State.update State.ChatToEnd live |> Tuple.first)
                in
                Expect.equal ( State.chatPolling opened, State.chatPolling live, State.chatPolling done ) ( False, True, False )
        , test "the next poll asks with the last next and holds polling while in flight" <|
            \_ ->
                let
                    live =
                        open "s5" base |> answer "s5" Fixtures.transcriptLiveJson

                    ( polling, _ ) =
                        State.update (State.PollChat (Time.millisToPosix 0)) live
                in
                Expect.equal ( State.chatPolling polling, Maybe.map .next polling.chat ) ( False, Just 4 )
        , test "the finished page after the live one appends only the turns it did not have" <|
            \_ ->
                let
                    model =
                        open "s5" base
                            |> answer "s5" Fixtures.transcriptLiveJson
                            |> answer "s5" Fixtures.transcriptJson
                in
                Expect.equal (Maybe.map (\c -> ( List.map .index c.turns, c.next, c.live )) model.chat) (Just ( [ 2, 3, 4, 5 ], 6, False ))
        , test "CloseInspector, CloseRun and another node stop polling" <|
            \_ ->
                let
                    live =
                        open "s5" base |> answer "s5" Fixtures.transcriptLiveJson

                    closedInspector =
                        State.update State.CloseInspector live |> Tuple.first

                    closedRun =
                        State.update State.CloseRun live |> Tuple.first

                    other =
                        open "s4" live
                in
                Expect.equal
                    ( State.chatPolling closedInspector, State.chatPolling closedRun, State.chatPolling other )
                    ( False, False, False )
        , test "closing drops the chat, and a late answer for it is dropped" <|
            \_ ->
                let
                    closed =
                        open "s5" base |> State.update State.CloseInspector |> Tuple.first

                    late =
                        answer "s5" Fixtures.transcriptLiveJson closed
                in
                Expect.equal ( closed.chat, late.chat ) ( Nothing, Nothing )
        , test "an answer for the first node, after the second was opened, is dropped" <|
            \_ ->
                let
                    model =
                        open "s5" base
                            |> open "s4"
                            |> answer "s5" Fixtures.transcriptLiveJson
                in
                Expect.equal (Maybe.map (\c -> ( c.key, c.turns )) model.chat) (Just ( stepRunKey "s4", [] ))
        , test "a failed read shows a notice, stops polling, and Retry asks again" <|
            \_ ->
                let
                    live =
                        open "s5" base |> answer "s5" Fixtures.transcriptLiveJson

                    failed =
                        State.update (State.GotTranscript (stepRunKey "s5") (Err Api.Network)) live |> Tuple.first

                    retried =
                        State.update State.RetryChat failed |> Tuple.first
                in
                Expect.equal
                    ( State.chatPolling failed
                    , Maybe.map (\c -> c.error /= Nothing) failed.chat
                    , Maybe.map (\c -> ( c.error, c.loading, List.length c.turns )) retried.chat
                    )
                    ( False, Just True, Just ( Nothing, True, 2 ) )
        , test "scrolled up, 3 new turns are counted unseen; ChatToEnd clears them" <|
            \_ ->
                let
                    model =
                        open "s5" base
                            |> answer "s5" Fixtures.transcriptLiveJson
                            |> (\m -> State.update (State.ChatScrolled False) m |> Tuple.first)
                            |> answer "s5" """{"key":"steprun|poc|w-ins/s5/-/1","status":"running","live":true,"source":"delegate","next":7,"turns":[{"index":4,"kind":"output","text":"a"},{"index":5,"kind":"output","text":"b"},{"index":6,"kind":"output","text":"c"}]}"""

                    cleared =
                        State.update State.ChatToEnd model |> Tuple.first
                in
                Expect.equal ( Maybe.map .unseen model.chat, Maybe.map .unseen cleared.chat ) ( Just 3, Just 0 )
        , test "at the end, arriving turns leave nothing unseen" <|
            \_ ->
                let
                    model =
                        open "s5" base
                            |> answer "s5" Fixtures.transcriptLiveJson
                            |> answer "s5" Fixtures.transcriptJson
                in
                Expect.equal (Maybe.map .unseen model.chat) (Just 0)
        ]


views : Test
views =
    describe "the chat section"
        [ test "no node open, no chat section" <|
            \_ ->
                html base |> Query.hasNot [ Selector.class "mnemo-chat" ]
        , test "a finished agent: a read card with its result folded, the answer, the step markers, in order" <|
            \_ ->
                let
                    model =
                        open "s4" base |> withDetail "s4" "passed" Nothing |> answer "s4" Fixtures.transcriptJson
                in
                Expect.all
                    [ \m -> html m |> Query.find [ Selector.class "mnemo-chat" ] |> Query.has [ Selector.text "The first line of", Selector.text "6 turns", Selector.text "15115 tokens" ]
                    , \m -> html m |> Query.findAll [ Selector.class "mnemo-chat-card" ] |> Query.count (Expect.equal 1)
                    , \m ->
                        html m
                            |> Query.find [ Selector.class "mnemo-chat-card" ]
                            |> Query.has [ Selector.text "read", Selector.text "\"path\": \"README.md\"", Selector.tag "details", Selector.text "# Sample Project" ]
                    , \m -> html m |> Query.findAll [ Selector.class "mnemo-chat-bubble" ] |> Query.count (Expect.equal 1)
                    , \m -> html m |> Query.find [ Selector.class "mnemo-chat" ] |> Query.hasNot [ Selector.class "mnemo-chat-live" ]
                    ]
                    model
        , test "a hand-made answer with a user message and reasoning shows them" <|
            \_ ->
                let
                    model =
                        open "s4" base
                            |> answer "s4" """{"key":"steprun|poc|w-ins/s4/-/1","status":"passed","live":false,"source":"delegate","next":2,"turns":[{"index":0,"kind":"user","text":"Read a.md."},{"index":1,"kind":"reasoning","text":"I should read the file first."}]}"""
                in
                html model
                    |> Query.find [ Selector.class "mnemo-chat" ]
                    |> Query.has [ Selector.text "Read a.md.", Selector.text "Thinking", Selector.text "I should read the file first." ]
        , test "markup in a result is shown as text, no element is made from it" <|
            \_ ->
                let
                    model =
                        open "s4" base
                            |> answer "s4" """{"key":"steprun|poc|w-ins/s4/-/1","status":"passed","live":false,"source":"delegate","next":2,"turns":[{"index":0,"kind":"tool_call","id":"c","name":"fetch","arguments":"{}"},{"index":1,"kind":"tool_result","id":"c","output":"<img src=x onerror=alert(1)>","error":false}]}"""
                in
                Expect.all
                    [ \m -> html m |> Query.find [ Selector.class "mnemo-chat" ] |> Query.has [ Selector.text "<img src=x onerror=alert(1)>" ]
                    , \m -> html m |> Query.find [ Selector.class "mnemo-chat" ] |> Query.hasNot [ Selector.tag "img" ]
                    ]
                    model
        , test "an error result is marked" <|
            \_ ->
                let
                    model =
                        open "s4" base
                            |> answer "s4" """{"key":"steprun|poc|w-ins/s4/-/1","status":"passed","live":false,"source":"delegate","next":2,"turns":[{"index":0,"kind":"tool_call","id":"c","name":"bash","arguments":{}},{"index":1,"kind":"tool_result","id":"c","output":"boom","error":true}]}"""
                in
                html model |> Query.has [ Selector.class "mnemo-chat-result-error", Selector.text "Result (error)" ]
        , test "the live badge shows while the answer is live" <|
            \_ ->
                let
                    model =
                        open "s5" base |> answer "s5" Fixtures.transcriptLiveJson
                in
                html model |> Query.find [ Selector.class "mnemo-chat-live" ] |> Query.has [ Selector.text "live" ]
        , test "scrolled up with 3 unseen turns: the 3 new turns control, which sends ChatToEnd" <|
            \_ ->
                let
                    model =
                        open "s5" base
                            |> answer "s5" Fixtures.transcriptLiveJson
                            |> (\m -> State.update (State.ChatScrolled False) m |> Tuple.first)
                            |> answer "s5" """{"key":"steprun|poc|w-ins/s5/-/1","status":"running","live":true,"source":"delegate","next":7,"turns":[{"index":4,"kind":"output","text":"a"},{"index":5,"kind":"output","text":"b"},{"index":6,"kind":"output","text":"c"}]}"""
                in
                html model
                    |> Query.find [ Selector.class "mnemo-chat-new" ]
                    |> Expect.all
                        [ Query.has [ Selector.text "3 new turns" ]
                        , Event.simulate Event.click >> Event.expect State.ChatToEnd
                        ]
        , test "at the end there is no new turns control" <|
            \_ ->
                let
                    model =
                        open "s5" base |> answer "s5" Fixtures.transcriptLiveJson
                in
                html model |> Query.hasNot [ Selector.class "mnemo-chat-new" ]
        , test "the chat is a scrolling region with the id Browser.Dom measures" <|
            \_ ->
                let
                    model =
                        open "s5" base |> answer "s5" Fixtures.transcriptLiveJson
                in
                html model |> Query.has [ Selector.id "mnemo-chat" ]
        , test "source none: the reason, the note on what a chat needs, and the log under its note" <|
            \_ ->
                let
                    log =
                        Just { stdout = "built 3 files\n", stderr = "warning: skipped\n", stdoutTruncated = False, stderrTruncated = False }

                    model =
                        open "s4" base |> withDetail "s4" "passed" log |> answer "s4" Fixtures.transcriptNoneJson
                in
                html model
                    |> Query.find [ Selector.class "mnemo-chat" ]
                    |> Query.has
                        [ Selector.text "this step run started before transcripts existed"
                        , Selector.text "recorded before transcripts"
                        , Selector.text "trace.mode: content"
                        , Selector.text "built 3 files"
                        , Selector.text "warning: skipped"
                        ]
        , test "the raw log is shown without colour codes, and its copy button copies the cleaned text" <|
            \_ ->
                let
                    log =
                        Just { stdout = "\u{001B}[0m→ \u{001B}[0mRead src/Mnemo\n", stderr = "", stdoutTruncated = False, stderrTruncated = False }

                    model =
                        open "s4" base |> withDetail "s4" "passed" log |> answer "s4" Fixtures.transcriptNoneJson
                in
                html model
                    |> Query.find [ Selector.class "mnemo-chat-log" ]
                    |> Expect.all
                        [ Query.has [ Selector.text "→ Read src/Mnemo" ]
                        , Query.hasNot [ Selector.text "\u{001B}" ]
                        , Query.find [ Selector.attribute (A.attribute "aria-label" "Copy the standard output") ] >> Event.simulate Event.click >> Event.expect (State.CopyDetail "→ Read src/Mnemo\n")
                        ]
        , test "source none with no log shows the reason alone" <|
            \_ ->
                let
                    model =
                        open "s4" base |> withDetail "s4" "passed" Nothing |> answer "s4" Fixtures.transcriptNoneJson
                in
                html model
                    |> Query.find [ Selector.class "mnemo-chat" ]
                    |> Expect.all
                        [ Query.has [ Selector.text "before transcripts existed" ]
                        , Query.hasNot [ Selector.class "mnemo-chat-log" ]
                        ]
        , test "a human gate says it has no agent and shows no turns" <|
            \_ ->
                let
                    model =
                        open "gate" base
                            |> withDetail "gate" "waiting" Nothing
                            |> answer "gate" """{"key":"steprun|poc|w-ins/gate/-/1","status":"waiting","live":false,"source":"none","turns":[],"next":0,"unavailable":"a human step"}"""
                in
                html model
                    |> Query.find [ Selector.class "mnemo-chat" ]
                    |> Expect.all
                        [ Query.has [ Selector.text "No agent runs this step: a person decides it" ]
                        , Query.hasNot [ Selector.class "mnemo-chat-bubble" ]
                        ]
        , test "a human gate with a pending question shows the question in the chat" <|
            \_ ->
                let
                    asked =
                        D.decodeString Decode.inboxDecoder Fixtures.inboxJson
                            |> Result.withDefault []
                            |> List.take 1
                            |> List.map (\item -> { item | step = "gate", stepRun = stepRunKey "gate", prompt = "Ship it?" })

                    opened =
                        open "gate" base
                            |> withDetail "gate" "waiting" Nothing

                    thread =
                        opened.thread

                    model =
                        { opened | thread = { thread | inbox = asked } }
                in
                html model
                    |> Query.find [ Selector.class "mnemo-chat" ]
                    |> Expect.all
                        [ Query.has [ Selector.text "No agent runs this step: a person decides it" ]
                        , Query.has [ Selector.text "Asked: Ship it?" ]
                        ]
        , test "a failed read shows a notice with Retry" <|
            \_ ->
                let
                    model =
                        open "s5" base
                            |> (\m -> State.update (State.GotTranscript (stepRunKey "s5") (Err Api.Network)) m |> Tuple.first)
                in
                html model
                    |> Query.find [ Selector.class "mnemo-chat-notice" ]
                    |> Expect.all
                        [ Query.has [ Selector.text "unreachable" ]
                        , Query.find [ Selector.tag "button" ] >> Event.simulate Event.click >> Event.expect State.RetryChat
                        ]
        , test "a 404 from the route is like source none: note, raw log, no Retry, no polling" <|
            \_ ->
                let
                    log =
                        Just { stdout = "short out", stderr = "long err", stdoutTruncated = False, stderrTruncated = True }

                    model =
                        open "s4" base
                            |> withDetail "s4" "failed" log
                            |> (\m -> State.update (State.GotTranscript (stepRunKey "s4") (Err Api.NotFound)) m |> Tuple.first)
                in
                Expect.all
                    [ \m -> html m |> Query.find [ Selector.class "mnemo-chat" ] |> Query.has [ Selector.text "This console serves no transcript yet; showing the step run's raw output", Selector.text "short out", Selector.text "long err" ]
                    , \m -> html m |> Query.hasNot [ Selector.class "mnemo-chat-notice" ]
                    , \m -> Expect.equal (State.chatPolling m) False
                    ]
                    model
        , test "a truncated answer says the transcript was cut" <|
            \_ ->
                let
                    model =
                        open "s4" base
                            |> answer "s4" """{"key":"steprun|poc|w-ins/s4/-/1","status":"passed","live":false,"source":"delegate","next":1,"truncated":true,"turns":[{"index":0,"kind":"user","text":"x"}]}"""
                in
                html model |> Query.has [ Selector.text "The transcript was cut" ]
        ]
