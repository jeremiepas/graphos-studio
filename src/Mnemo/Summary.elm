module Mnemo.Summary exposing
    ( GateSummary
    , deliveryApprovalSummary
    , gateSummary
    , pullRequestLink
    , recentLimit
    , relevantEvents
    , viewPullRequests
    , viewPullRequestsLine
    , viewSummary
    )

{-| The pull requests of a delivery as links (graphos-studio #22) and the
summary of what a person approves (#23), for a delivery's approval and for a
gate in the run thread.

The page never builds a pull request URL: it links the `url` the console
serves, and only when it is an `http(s)` URL; a pull request without one is
text. A summary says "not available" for what the console did not give, and is
read-only: it holds no control. The Approve control is drawn by its caller
after the summary, never without it.

-}

import Html exposing (Html, a, div, span, text)
import Html.Attributes as A
import Mnemo.Decode as Decode exposing (Board, DeclaredApproval, Delivery, DeliveryEvent, PullRequest)


{-| The link of a pull request: the console's `url` when it is an `http` or
`https` URL, otherwise none. The page never guesses a repository.
-}
pullRequestLink : PullRequest -> Maybe String
pullRequestLink pr =
    case pr.url of
        Just url ->
            if String.startsWith "https://" url || String.startsWith "http://" url then
                Just url

            else
                Nothing

        Nothing ->
            Nothing


pullRequestName : PullRequest -> String
pullRequestName pr =
    pr.repo ++ "#" ++ String.fromInt pr.number


{-| The pull requests of a delivery, inline: each one linked to its page in a
new tab (`rel="noopener noreferrer"`) with its state, or as text when the
console gave no link. A console that serves no `pull_requests` leaves the
`prs` text as it was; no pull request at all says "none".
-}
viewPullRequests : List PullRequest -> List String -> List (Html msg)
viewPullRequests pullRequests prs =
    case ( pullRequests, prs ) of
        ( [], [] ) ->
            [ text "none" ]

        ( [], _ ) ->
            [ text (String.join ", " prs) ]

        _ ->
            List.intersperse (text ", ") (List.map viewPullRequest pullRequests)


{-| The same, after a label, as one text when nothing is linked.
-}
viewPullRequestsLine : String -> List PullRequest -> List String -> List (Html msg)
viewPullRequestsLine label pullRequests prs =
    if List.isEmpty pullRequests then
        [ text
            (label
                ++ (if List.isEmpty prs then
                        "none"

                    else
                        String.join ", " prs
                   )
            )
        ]

    else
        text label :: viewPullRequests pullRequests prs


viewPullRequest : PullRequest -> Html msg
viewPullRequest pr =
    let
        name =
            pullRequestName pr

        stateText =
            " " ++ pr.state
    in
    case pullRequestLink pr of
        Just url ->
            span [ A.class "mnemo-pr" ]
                [ a
                    [ A.class "mnemo-pr-link"
                    , A.href url
                    , A.target "_blank"
                    , A.rel "noopener noreferrer"
                    , A.title
                        (if String.isEmpty pr.title then
                            name ++ " (opens in a new tab)"

                         else
                            pr.title ++ " (opens in a new tab)"
                        )
                    ]
                    [ text name ]
                , text stateText
                ]

        Nothing ->
            span [ A.class "mnemo-pr" ] [ text (name ++ stateText) ]


{-| A summary: its title and its lines, each a label and what the page knows.
The events are newest first; the first `recentLimit` are shown and the others
are behind a "more" disclosure.
-}
type alias GateSummary msg =
    { title : String
    , lines : List ( String, List (Html msg) )
    , eventsLabel : String
    , events : List String
    , emptyEvents : String
    }


{-| How many recent events a summary shows before "more".
-}
recentLimit : Int
recentLimit =
    3


notAvailable : List (Html msg)
notAvailable =
    [ span [ A.class "muted" ] [ text "not available" ] ]


{-| The events of a delivery that concern an approval, newest first: those
stored under the gated step, and those whose summary names the approval.
-}
relevantEvents : DeclaredApproval -> List DeliveryEvent -> List DeliveryEvent
relevantEvents approval events =
    List.filter (\event -> event.step == approval.gates || event.summary == approval.id) events


eventLine : DeliveryEvent -> String
eventLine event =
    event.at
        ++ " · "
        ++ event.kind
        ++ " · "
        ++ event.step
        ++ " · "
        ++ event.summary
        ++ " · by "
        ++ Maybe.withDefault "—" event.by
        ++ (case event.pr of
                Just pr ->
                    " · PR #" ++ String.fromInt pr

                Nothing ->
                    ""
           )
        ++ (if List.isEmpty event.evidence then
                ""

            else
                " · evidence: " ++ String.join "; " event.evidence
           )


{-| The summary of a delivery's approval, from its board and its row of the
list: the delivery and the exact approval, the gated step with its title and
state, the delivery's current step and count, its blockers, its pull requests
as links, the OpenSpec changes it names, and the recent events of the gate.
-}
deliveryApprovalSummary : Board -> Maybe Delivery -> DeclaredApproval -> GateSummary msg
deliveryApprovalSummary board row approval =
    let
        gated =
            List.filter (\step -> step.id == approval.gates) board.steps
                |> List.head

        count =
            case ( board.done, board.total ) of
                ( Just done, Just total ) ->
                    Just ( done, total )

                _ ->
                    Maybe.map (\delivery -> ( delivery.done, delivery.total )) row

        pullRequests =
            if List.isEmpty board.pullRequests then
                Maybe.map .pullRequests row |> Maybe.withDefault []

            else
                board.pullRequests

        prs =
            Maybe.map .prs row |> Maybe.withDefault []
    in
    { title = "What you approve: " ++ approval.id ++ " on " ++ board.workflow
    , lines =
        [ ( "Delivery", [ text board.workflow ] )
        , ( "Approval", [ text (approval.id ++ " · " ++ approval.label) ] )
        , ( "Gated step"
          , case gated of
                Just step ->
                    [ text (step.id ++ " · " ++ step.title ++ " · " ++ step.state) ]

                Nothing ->
                    text (approval.gates ++ " · ") :: notAvailable
          )
        , ( "Current position"
          , [ text
                ("step "
                    ++ Maybe.withDefault "done" board.current
                    ++ " · "
                    ++ (case count of
                            Just ( done, total ) ->
                                String.fromInt done ++ " of " ++ String.fromInt total ++ " done"

                            Nothing ->
                                "count not available"
                       )
                )
            ]
          )
        , ( "Blockers"
          , if List.isEmpty board.blockers then
                [ text "none" ]

            else
                [ text (String.join "; " board.blockers) ]
          )
        , ( "Pull requests", viewPullRequests pullRequests prs )
        , ( "Plan or change"
          , if List.isEmpty board.changes then
                notAvailable

            else
                [ text (String.join ", " board.changes) ]
          )
        ]
    , eventsLabel = "Recent events of this gate"
    , events = List.map eventLine (relevantEvents approval board.events)
    , emptyEvents = "No event of this gate is available."
    }


{-| The summary of a gate a run waits on, in the run thread: the run and the
exact step run, the gated step and its state, the run's position, what blocks
it, and the recent step runs of the run, newest first. A run carries no pull
request and no step title, so the summary says they are not available; the
change of a loaded proposal is named.
-}
gateSummary : Decode.Decision -> Maybe Decode.RunDetail -> Maybe Decode.Proposal -> GateSummary msg
gateSummary decision detail proposal =
    let
        steps =
            Maybe.map .steps detail |> Maybe.withDefault []

        gated =
            List.filter (\step -> step.id == decision.step) steps |> List.head

        passed =
            List.length (List.filter (\step -> step.status == "passed") steps)

        blockers =
            List.filter
                (\step -> step.id /= decision.step && List.member step.status [ "failed", "waiting" ])
                steps

        recent =
            steps
                |> List.concatMap
                    (\step ->
                        List.filterMap
                            (\stepRun ->
                                if step.id == decision.step then
                                    Nothing

                                else
                                    Just
                                        ( Maybe.withDefault stepRun.started stepRun.ended
                                        , Maybe.withDefault stepRun.started stepRun.ended
                                            ++ " · "
                                            ++ step.id
                                            ++ " · "
                                            ++ stepRun.status
                                            ++ (case stepRun.reason of
                                                    Just reason ->
                                                        " · " ++ reason

                                                    Nothing ->
                                                        ""
                                               )
                                        )
                            )
                            step.stepRuns
                    )
                |> List.sortBy Tuple.first
                |> List.reverse
                |> List.map Tuple.second
    in
    { title = "What you approve: " ++ decision.step ++ " of " ++ decision.run
    , lines =
        [ ( "Run"
          , [ text
                (decision.run
                    ++ (case detail of
                            Just d ->
                                " · " ++ d.run.workflow ++ " · " ++ d.run.status

                            Nothing ->
                                ""
                       )
                )
            ]
          )
        , ( "Approval", [ text decision.stepRun ] )
        , ( "Gated step"
          , text (decision.step ++ " · title ")
                :: notAvailable
                ++ [ text
                        (" · "
                            ++ (case gated of
                                    Just step ->
                                        step.status

                                    Nothing ->
                                        "state not available"
                               )
                        )
                   ]
          )
        , ( "Asks", [ text decision.prompt ] )
        , ( "Current position"
          , case detail of
                Just _ ->
                    [ text (String.fromInt passed ++ " of " ++ String.fromInt (List.length steps) ++ " steps passed") ]

                Nothing ->
                    notAvailable
          )
        , ( "Blockers"
          , case detail of
                Nothing ->
                    notAvailable

                Just _ ->
                    if List.isEmpty blockers then
                        [ text "none" ]

                    else
                        [ text (String.join "; " (List.map (\step -> step.id ++ " " ++ step.status) blockers)) ]
          )
        , ( "Pull requests", notAvailable )
        , ( "Plan or change"
          , case proposal of
                Just found ->
                    [ text (found.sourcePath ++ " · " ++ found.summary) ]

                Nothing ->
                    notAvailable
          )
        ]
    , eventsLabel = "Recent step runs of this run"
    , events = recent
    , emptyEvents = "No other step run of this run is available."
    }


{-| A summary, read-only: its title, its lines, and the recent events, the
first `recentLimit` shown and the rest behind a "more" disclosure.
-}
viewSummary : GateSummary msg -> Html msg
viewSummary summary =
    let
        shown =
            List.take recentLimit summary.events

        hidden =
            List.drop recentLimit summary.events
    in
    div [ A.class "mnemo-approval-summary", A.attribute "role" "group", A.attribute "aria-label" summary.title ]
        (div [ A.class "mnemo-run-title" ] [ text summary.title ]
            :: List.map
                (\( label, content ) ->
                    div [ A.class "mnemo-summary-line" ]
                        (span [ A.class "mnemo-summary-label" ] [ text (label ++ ": ") ] :: content)
                )
                summary.lines
            ++ [ div [ A.class "mnemo-summary-label" ] [ text summary.eventsLabel ] ]
            ++ (if List.isEmpty summary.events then
                    [ div [ A.class "mnemo-summary-event muted" ] [ text summary.emptyEvents ] ]

                else
                    List.map (\line -> div [ A.class "mnemo-summary-event" ] [ text line ]) shown
                        ++ (if List.isEmpty hidden then
                                []

                            else
                                [ Html.node "details"
                                    [ A.class "mnemo-summary-more" ]
                                    (Html.node "summary" [] [ text ("more (" ++ String.fromInt (List.length hidden) ++ ")") ]
                                        :: List.map (\line -> div [ A.class "mnemo-summary-event" ] [ text line ]) hidden
                                    )
                                ]
                           )
               )
        )
