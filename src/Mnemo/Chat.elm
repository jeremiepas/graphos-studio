module Mnemo.Chat exposing
    ( Chat
    , Config
    , Context
    , Item(..)
    , Role(..)
    , chatId
    , empty
    , group
    , merge
    , prettyJson
    , stripAnsi
    , view
    )

{-| The chat of the node open in the inspector (`mnemo-node-chat`): what the
step run's agent said, thought and called, read from the transcript route a
page at a time.

The pure part is `merge` (a page of turns into the chat, appending only the
turns it did not have) and `group` (the turns as the items the view draws: a
tool result inside the card of its call, consecutive output lines in one
block). The view renders every text as a text node, never as HTML or Markdown,
and takes its messages in a `Config`, so this module does not import
`Mnemo.State`.

-}

import Html exposing (Html, button, details, div, h3, pre, section, span, summary, text)
import Html.Attributes as A
import Html.Events as Ev
import Json.Decode as D
import Json.Encode as E
import Mnemo.Decode as Decode exposing (Transcript, Turn, TurnKind(..))
import Mnemo.Status as Status
import Studio.DesignSystem.Components as UI


{-| What the page keeps of one step run's transcript. `source` is empty until
the first answer. `atEnd` and `unseen` are the reader's scroll state: whether
the chat is scrolled to its end, and how many turns arrived while it was not.
`error` is the text of a failed read, which also stops the polling.
-}
type alias Chat =
    { key : String
    , status : String
    , live : Bool
    , source : String
    , turns : List Turn
    , next : Int
    , truncated : Bool
    , unavailable : Maybe String
    , loading : Bool
    , atEnd : Bool
    , unseen : Int
    , error : Maybe String
    , unserved : Bool
    }


{-| The chat of a step run before its first answer: a read is in flight.
-}
empty : String -> Chat
empty key =
    { key = key
    , status = ""
    , live = False
    , source = ""
    , turns = []
    , next = 0
    , truncated = False
    , unavailable = Nothing
    , loading = True
    , atEnd = True
    , unseen = 0
    , error = Nothing
    , unserved = False
    }


{-| Put an answer into the chat. Only the turns whose index is at least the
chat's `next` are appended, so an answer that comes twice (a retried request)
adds nothing the second time; `next` never moves back, and `live`, `status`,
`source` and the reason follow the answer.
-}
merge : Transcript -> Chat -> Chat
merge page chat =
    { chat
        | status = page.status
        , live = page.live
        , source = page.source
        , turns = chat.turns ++ List.filter (\turn -> turn.index >= chat.next) page.turns
        , next = max chat.next page.next
        , truncated = chat.truncated || page.truncated
        , unavailable = page.unavailable
    }


type Role
    = User
    | Assistant


{-| What the view draws, in order.
-}
type Item
    = Bubble Role Int String
    | Thinking Int String
    | Card
        { index : Int
        , id : String
        , name : String
        , arguments : String
        , result : Maybe { output : String, error : Bool }
        }
    | OrphanResult { index : Int, id : String, output : String, error : Bool }
    | Marker { index : Int, phase : String, tokens : Maybe Int, cost : Maybe Float }
    | OutputBlock Int (List String)
    | Cut Int
    | Other Int String String


{-| The turns as items. A `tool_result` goes into the card of the `tool_call`
with the same id wherever it is in the list (it may have come in a later page);
a result whose call is not in the list stays its own item. Consecutive `output`
turns make one block.
-}
group : List Turn -> List Item
group turns =
    let
        callIds =
            List.filterMap
                (\turn ->
                    case turn.kind of
                        ToolCallTurn call ->
                            Just call.id

                        _ ->
                            Nothing
                )
                turns

        results =
            List.foldl
                (\turn acc ->
                    case turn.kind of
                        ToolResultTurn result ->
                            if List.member result.id callIds && not (List.any (\( id, _ ) -> id == result.id) acc) then
                                ( result.id, { index = turn.index, output = result.output, error = result.error } ) :: acc

                            else
                                acc

                        _ ->
                            acc
                )
                []
                turns

        step turn items =
            case ( turn.kind, items ) of
                ( UserTurn body, _ ) ->
                    Bubble User turn.index body :: items

                ( AssistantTurn body, _ ) ->
                    Bubble Assistant turn.index body :: items

                ( ReasoningTurn body, _ ) ->
                    Thinking turn.index body :: items

                ( ToolCallTurn call, _ ) ->
                    Card
                        { index = turn.index
                        , id = call.id
                        , name = call.name
                        , arguments = call.arguments
                        , result = Maybe.map (\r -> { output = r.output, error = r.error }) (lookup call.id results)
                        }
                        :: items

                ( ToolResultTurn result, _ ) ->
                    -- the first result of an id sits in its card; any other is kept
                    if Maybe.map .index (lookup result.id results) == Just turn.index then
                        items

                    else
                        OrphanResult { index = turn.index, id = result.id, output = result.output, error = result.error } :: items

                ( StepTurn marker, _ ) ->
                    Marker { index = turn.index, phase = marker.phase, tokens = marker.tokens, cost = marker.cost } :: items

                ( OutputTurn line, (OutputBlock first lines) :: rest ) ->
                    OutputBlock first (lines ++ [ line ]) :: rest

                ( OutputTurn line, _ ) ->
                    OutputBlock turn.index [ line ] :: items

                ( TruncatedTurn, _ ) ->
                    Cut turn.index :: items

                ( Generic kind body, _ ) ->
                    Other turn.index kind body :: items
    in
    List.foldl step [] turns |> List.reverse


lookup : String -> List ( String, a ) -> Maybe a
lookup id pairs =
    pairs
        |> List.filter (\( key, _ ) -> key == id)
        |> List.head
        |> Maybe.map Tuple.second


{-| JSON text pretty-printed with two spaces when it is an object or an array;
any other text is returned as it is.
-}
prettyJson : String -> String
prettyJson raw =
    let
        trimmed =
            String.trim raw
    in
    if String.startsWith "{" trimmed || String.startsWith "[" trimmed then
        case D.decodeString D.value trimmed of
            Ok value ->
                E.encode 2 value

            Err _ ->
                raw

    else
        raw


{-| Text without terminal escape sequences, for the raw log of an agent that
colours its output. Removed: CSI (`ESC [`, parameters, a final byte from `@`
to `~`), OSC (`ESC ]` up to BEL or `ESC \`) and any other `ESC` with the one
character after it. An unterminated CSI or OSC drops the rest of the text;
plain text is returned as it is.
-}
stripAnsi : String -> String
stripAnsi raw =
    if String.contains "\u{001B}" raw then
        String.fromList (stripChars (String.toList raw))

    else
        raw


stripChars : List Char -> List Char
stripChars chars =
    case chars of
        [] ->
            []

        '\u{001B}' :: '[' :: rest ->
            stripChars (dropWhileNotFinal rest)

        '\u{001B}' :: ']' :: rest ->
            stripChars (dropOsc rest)

        '\u{001B}' :: _ :: rest ->
            stripChars rest

        '\u{001B}' :: [] ->
            []

        c :: rest ->
            c :: stripChars rest


{-| What follows a CSI: parameter and intermediate bytes, then the final byte.
-}
dropWhileNotFinal : List Char -> List Char
dropWhileNotFinal chars =
    case chars of
        [] ->
            []

        c :: rest ->
            if Char.toCode c >= 0x40 && Char.toCode c <= 0x7E then
                rest

            else
                dropWhileNotFinal rest


{-| What follows an OSC: up to and including BEL or `ESC \`.
-}
dropOsc : List Char -> List Char
dropOsc chars =
    case chars of
        [] ->
            []

        '\u{0007}' :: rest ->
            rest

        '\u{001B}' :: '\\' :: rest ->
            rest

        _ :: rest ->
            dropOsc rest



-- VIEW


{-| The id of the scrolling element of the chat, for `Browser.Dom`.
-}
chatId : String
chatId =
    "mnemo-chat"


type alias Config msg =
    { copy : String -> msg
    , scrolled : Bool -> msg
    , toEnd : msg
    , retry : msg
    }


{-| What the chat needs from the open step run: its name, whether the graph
says it is a `human` step, and the raw log the step run recorded.
-}
type alias Context =
    { step : String
    , human : Bool
    , decision : Maybe String
    , status : String
    , log : Maybe Decode.StepRunLog
    , logPruned : Bool
    }


view : Config msg -> Context -> Maybe Chat -> Html msg
view config context maybeChat =
    section
        [ A.class "mnemo-chat panel"
        , A.attribute "aria-label" "Chat of the node"
        ]
        (viewHeader context maybeChat
            :: viewBody config context maybeChat
        )


viewHeader : Context -> Maybe Chat -> Html msg
viewHeader context maybeChat =
    let
        status =
            case maybeChat of
                Just chat ->
                    if chat.status == "" then
                        context.status

                    else
                        chat.status

                Nothing ->
                    context.status
    in
    div [ A.class "mnemo-chat-head" ]
        [ h3 [ A.class "mnemo-inspector-title mnemo-chat-title" ] [ text ("Chat · " ++ context.step) ]
        , UI.badge (Status.toneKey (Status.tone status)) (Status.label status)
        , case maybeChat of
            Just chat ->
                if chat.live then
                    span [ A.class "mnemo-chat-live" ] [ UI.badge "accent" "live" ]

                else
                    text ""

            Nothing ->
                text ""
        , case maybeChat of
            Just chat ->
                span [ A.class "muted mnemo-chat-count" ] [ text (plural (List.length chat.turns) "turn") ]

            Nothing ->
                text ""
        ]


viewBody : Config msg -> Context -> Maybe Chat -> List (Html msg)
viewBody config context maybeChat =
    if context.human then
        div [ A.class "muted mnemo-chat-note" ] [ text "No agent runs this step: a person decides it. There is no chat." ]
            :: (case context.decision of
                    Just prompt ->
                        [ div [ A.class "mnemo-chat-note mnemo-chat-decision" ] [ text ("Asked: " ++ prompt) ] ]

                    Nothing ->
                        []
               )

    else
        case maybeChat of
            Nothing ->
                [ div [ A.class "muted mnemo-chat-note" ] [ text "Loading the chat…" ] ]

            Just chat ->
                case chat.error of
                    Just error ->
                        [ div [ A.class "error mnemo-chat-notice", A.attribute "role" "alert" ]
                            [ span [] [ text error ]
                            , UI.btn { label = "Retry", enabled = True, onPress = config.retry }
                            ]
                        , if List.isEmpty chat.turns then
                            text ""

                          else
                            viewTurns config chat
                        ]

                    Nothing ->
                        if chat.source == "" then
                            [ div [ A.class "muted mnemo-chat-note" ] [ text "Loading the chat…" ] ]

                        else if chat.source == "none" then
                            viewNone config context chat

                        else
                            [ viewTurns config chat ]


{-| `source: none`: the reason the route gives, then the step run's raw log
when it has one, with what a structured chat needs.
-}
viewNone : Config msg -> Context -> Chat -> List (Html msg)
viewNone config context chat =
    (if chat.unserved then
        [ div [ A.class "mnemo-chat-note", A.attribute "role" "status" ]
            [ text "This console serves no transcript yet; showing the step run's raw output" ]
        ]

     else
        [ div [ A.class "mnemo-chat-note", A.attribute "role" "status" ]
            [ text ("No transcript: " ++ Maybe.withDefault "the console gave no reason." chat.unavailable) ]
        , div [ A.class "muted mnemo-chat-note" ]
            [ text "A structured chat needs trace.mode: content and an agent that prints JSON events." ]
        ]
    )
        ++ (case context.log of
                Just log ->
                    [ div [ A.class "mnemo-chat-note" ]
                        [ text "Raw output of a step run recorded before transcripts, from its log:" ]
                    , logBlock config "standard output" log.stdout log.stdoutTruncated
                    , logBlock config "standard error" log.stderr log.stderrTruncated
                    ]

                Nothing ->
                    if context.logPruned then
                        [ div [ A.class "muted mnemo-chat-note" ] [ text "The log was pruned." ] ]

                    else
                        []
           )


logBlock : Config msg -> String -> String -> Bool -> Html msg
logBlock config name raw cut =
    let
        body =
            stripAnsi raw
    in
    if body == "" then
        text ""

    else
        div [ A.class "mnemo-chat-log" ]
            [ div [ A.class "mnemo-step-output-head" ]
                [ span [ A.class "muted" ]
                    [ text
                        (name
                            ++ (if cut then
                                    " (cut)"

                                else
                                    ""
                               )
                        )
                    ]
                , copy config ("Copy the " ++ name) body
                ]
            , pre [ A.class "mnemo-chat-pre", A.tabindex 0 ] [ text body ]
            ]


viewTurns : Config msg -> Chat -> Html msg
viewTurns config chat =
    let
        items =
            group chat.turns
    in
    div [ A.class "mnemo-chat-wrap" ]
        [ div
            [ A.id chatId
            , A.class "mnemo-chat-scroll"
            , A.tabindex 0
            , A.attribute "role" "log"
            , A.attribute "aria-label" "Turns of the agent"
            , Ev.on "scroll" (scrollDecoder config.scrolled)
            ]
            ((if List.isEmpty items then
                [ div [ A.class "muted mnemo-chat-note" ]
                    [ text
                        (if chat.live then
                            "Waiting for the agent's first turn…"

                         else
                            "The transcript holds no turn."
                        )
                    ]
                ]

              else
                List.map (viewItem config) items
             )
                ++ (if chat.truncated && not (List.any isCut items) then
                        [ cutNote ]

                    else
                        []
                   )
            )
        , if chat.unseen > 0 && not chat.atEnd then
            button
                [ A.class "btn mnemo-chat-new"
                , A.type_ "button"
                , Ev.onClick config.toEnd
                ]
                [ text (String.fromInt chat.unseen ++ " new " ++ pluralWord chat.unseen "turn" ++ " ↓") ]

          else
            text ""
        ]


isCut : Item -> Bool
isCut item =
    case item of
        Cut _ ->
            True

        _ ->
            False


cutNote : Html msg
cutNote =
    div [ A.class "muted mnemo-chat-cut" ] [ text "The transcript was cut: it reached its size limit." ]


scrollDecoder : (Bool -> msg) -> D.Decoder msg
scrollDecoder toMsg =
    D.map3
        (\top height client -> toMsg (height - top - client <= 24))
        (D.at [ "target", "scrollTop" ] D.float)
        (D.at [ "target", "scrollHeight" ] D.float)
        (D.at [ "target", "clientHeight" ] D.float)


viewItem : Config msg -> Item -> Html msg
viewItem config item =
    case item of
        Bubble role _ body ->
            div
                [ A.class
                    ("mnemo-chat-bubble "
                        ++ (case role of
                                User ->
                                    "mnemo-chat-user"

                                Assistant ->
                                    "mnemo-chat-assistant"
                           )
                    )
                ]
                [ div [ A.class "mnemo-chat-who muted" ]
                    [ text
                        (case role of
                            User ->
                                "user"

                            Assistant ->
                                "assistant"
                        )
                    , copy config "Copy the message" body
                    ]
                , div [ A.class "mnemo-chat-text" ] [ text body ]
                ]

        Thinking _ body ->
            details [ A.class "mnemo-chat-thinking" ]
                [ summary [] [ text "Thinking" ]
                , div [ A.class "mnemo-chat-text" ] [ text body ]
                ]

        Card card ->
            div [ A.class "mnemo-chat-card" ]
                [ div [ A.class "mnemo-chat-who" ]
                    [ span [ A.class "mnemo-chat-tool" ] [ text card.name ]
                    , copy config "Copy the arguments" (prettyJson card.arguments)
                    ]
                , if String.trim card.arguments == "" then
                    text ""

                  else
                    pre [ A.class "mnemo-chat-pre", A.tabindex 0 ] [ text (prettyJson card.arguments) ]
                , case card.result of
                    Just result ->
                        resultView config result

                    Nothing ->
                        div [ A.class "muted mnemo-chat-pending" ] [ text "no result yet" ]
                ]

        OrphanResult result ->
            div [ A.class "mnemo-chat-card" ]
                [ div [ A.class "mnemo-chat-who muted" ] [ text ("result without its call (" ++ result.id ++ ")") ]
                , resultView config { output = result.output, error = result.error }
                ]

        Marker marker ->
            div [ A.class "mnemo-chat-marker muted" ]
                [ text
                    (String.join " · "
                        (marker.phase
                            :: List.filterMap identity
                                [ Maybe.map (\tokens -> String.fromInt tokens ++ " tokens") marker.tokens
                                , Maybe.map (\cost -> "$" ++ String.fromFloat cost) marker.cost
                                ]
                        )
                    )
                ]

        OutputBlock _ lines ->
            let
                body =
                    stripAnsi (String.join "\n" lines)
            in
            div [ A.class "mnemo-chat-log" ]
                [ div [ A.class "mnemo-step-output-head" ] [ copy config "Copy the output" body ]
                , pre [ A.class "mnemo-chat-pre", A.tabindex 0 ] [ text body ]
                ]

        Cut _ ->
            cutNote

        Other _ kind body ->
            div [ A.class "muted mnemo-chat-marker" ]
                [ text
                    (kind
                        ++ (if body == "" then
                                ""

                            else
                                ": " ++ body
                           )
                    )
                ]


resultView : Config msg -> { output : String, error : Bool } -> Html msg
resultView config result =
    let
        body =
            prettyJson result.output
    in
    details
        [ A.class
            (if result.error then
                "mnemo-chat-result mnemo-chat-result-error"

             else
                "mnemo-chat-result"
            )
        ]
        [ summary []
            [ text
                (if result.error then
                    "Result (error)"

                 else
                    "Result"
                )
            ]
        , div [ A.class "mnemo-step-output-head" ] [ copy config "Copy the result" body ]
        , pre [ A.class "mnemo-chat-pre", A.tabindex 0 ] [ text body ]
        ]


copy : Config msg -> String -> String -> Html msg
copy config label value =
    UI.copyButton { value = value, label = label, onPress = config.copy value }


plural : Int -> String -> String
plural count noun =
    String.fromInt count ++ " " ++ pluralWord count noun


pluralWord : Int -> String -> String
pluralWord count noun =
    if count == 1 then
        noun

    else
        noun ++ "s"
