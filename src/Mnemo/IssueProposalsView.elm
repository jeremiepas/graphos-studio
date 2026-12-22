module Mnemo.IssueProposalsView exposing (approvalsSection, stepRunSection)

{-| The views of the issue proposals (`mnemo-issue-proposals`): a "Proposed
issues" section for the shown step run, and the block of the To approve page
that lists the proposals still waiting in every served space.

A card names the repository and the title, folds the body under a toggle, and
lists the labels, the evidence and the status. A created proposal links its
issue in a new tab, only when the address is `https://github.com/...`. The
controls only send a request when the person presses their button; this module
renders and never sends.

-}

import Html exposing (Html, a, details, div, li, span, summary, text, ul)
import Html.Attributes as A
import Mnemo.IssueData as IssueData exposing (Proposal, Similar, Status(..))
import Mnemo.IssueProposals as Issues exposing (Form, Mode(..), Model, Msg(..), SimilarState(..), StepRunProposals(..))
import Studio.DesignSystem.Components as UI


{-| The "Proposed issues" section of a step run, `key` being the shown step
run: nothing while the console answered none, a muted line when the read failed.
-}
stepRunSection : String -> Model -> Html Msg
stepRunSection key model =
    case Issues.stepRunProposals key model of
        NotAsked ->
            text ""

        Loading _ ->
            text ""

        Failed _ reason ->
            section [ div [ A.class "muted" ] [ text ("The proposed issues could not be read: " ++ reason) ] ]

        Loaded _ [] ->
            text ""

        Loaded _ proposals ->
            section (List.map (viewCard model) proposals)


section : List (Html Msg) -> Html Msg
section body =
    Html.section [ A.class "mnemo-step-section mnemo-inspector-section", A.attribute "aria-label" "Proposed issues" ]
        (Html.h3 [ A.class "mnemo-inspector-title" ] [ text "Proposed issues" ] :: body)


{-| The block of the To approve page: the proposals the console listed as
`proposed` that no decision of this page has settled, oldest first as the
console sent them. Nothing is rendered when none waits.
-}
approvalsSection : Model -> List Proposal -> Html Msg
approvalsSection model listed =
    let
        waiting =
            List.map (Issues.current model) listed
                |> List.filter (\proposal -> proposal.status == Proposed)
    in
    if List.isEmpty waiting then
        text ""

    else
        div [ A.class "mnemo-approvals-issues", A.id "approvals-issue-proposals" ]
            (div [ A.class "mnemo-approvals-head" ]
                [ span [ A.class "mnemo-title" ] [ text "Proposed issues" ]
                , UI.badge "accent" (String.fromInt (List.length waiting))
                , span [ A.class "muted" ] [ text "agents propose, nothing is created until you press Create" ]
                ]
                :: List.map (viewCard model) waiting
            )


viewCard : Model -> Proposal -> Html Msg
viewCard model listed =
    let
        proposal =
            Issues.current model listed
    in
    div [ A.class "mnemo-approval-card mnemo-issue-proposal", A.attribute "data-issue-proposal" proposal.id ]
        ([ div [ A.class "mnemo-approval-title" ]
            [ span [ A.class "mnemo-run-title" ] [ text proposal.title ]
            , UI.badge "muted" proposal.repo
            , UI.badge (statusVariant proposal.status) (statusLabel proposal.status)
            , case proposal.space of
                Just space ->
                    UI.badge "accent" space

                Nothing ->
                    text ""
            ]
         , details [ A.class "mnemo-issue-body" ]
            [ summary [] [ text "Body" ]
            , Html.pre [ A.class "mnemo-run-meta" ] [ text proposal.body ]
            ]
         ]
            ++ viewLabels proposal
            ++ viewEvidence proposal
            ++ viewOutcome proposal
            ++ (case proposal.status of
                    Proposed ->
                        [ viewControls (Issues.formFor proposal.id model) proposal ]

                    _ ->
                        []
               )
        )


statusLabel : Status -> String
statusLabel status =
    case status of
        Proposed ->
            "proposed"

        Created ->
            "created"

        Discarded ->
            "discarded"

        OtherStatus other ->
            other


statusVariant : Status -> String
statusVariant status =
    case status of
        Proposed ->
            "accent"

        _ ->
            "muted"


viewLabels : Proposal -> List (Html Msg)
viewLabels proposal =
    if List.isEmpty proposal.labels then
        []

    else
        [ div [ A.class "mnemo-run-meta" ]
            (span [ A.class "muted" ] [ text "labels " ]
                :: List.map (\label -> UI.badge "muted" label) proposal.labels
            )
        ]


viewEvidence : Proposal -> List (Html Msg)
viewEvidence proposal =
    if List.isEmpty proposal.evidence then
        []

    else
        [ div [ A.class "mnemo-run-meta" ]
            [ span [ A.class "muted" ] [ text "evidence" ]
            , ul [] (List.map (\line -> li [] [ text line ]) proposal.evidence)
            ]
        ]


{-| What was decided: the link to the created issue, or the discard reason.
-}
viewOutcome : Proposal -> List (Html Msg)
viewOutcome proposal =
    case proposal.status of
        Created ->
            [ div [ A.class "mnemo-run-meta" ]
                [ text ("created" ++ byText proposal ++ ": ")
                , issueLink proposal
                ]
            ]

        Discarded ->
            [ div [ A.class "mnemo-run-meta" ]
                [ text
                    ("discarded"
                        ++ byText proposal
                        ++ (case proposal.reason of
                                Just reason ->
                                    ": " ++ reason

                                Nothing ->
                                    ""
                           )
                    )
                ]
            ]

        _ ->
            []


byText : Proposal -> String
byText proposal =
    case proposal.decidedBy of
        Just by ->
            " by " ++ by

        Nothing ->
            ""


issueLink : Proposal -> Html Msg
issueLink proposal =
    let
        label =
            case proposal.issueNumber of
                Just number ->
                    proposal.repo ++ "#" ++ String.fromInt number

                Nothing ->
                    Maybe.withDefault "the issue" proposal.issueUrl
    in
    case Maybe.andThen IssueData.githubIssueUrl proposal.issueUrl of
        Just url ->
            a [ A.href url, A.target "_blank", A.rel "noopener noreferrer", A.class "mnemo-issue-link" ] [ text label ]

        Nothing ->
            span [] [ text label ]


viewControls : Form -> Proposal -> Html Msg
viewControls form proposal =
    case form.mode of
        Idle ->
            div [ A.class "mnemo-config-actions" ]
                [ UI.btnPrimary { label = "Create…", enabled = True, onPress = OpenCreate proposal.id }
                , UI.btn { label = "Discard…", enabled = True, onPress = OpenDiscard proposal.id }
                ]

        Creating ->
            viewCreate form proposal

        Discarding ->
            viewDiscard form proposal


viewCreate : Form -> Proposal -> Html Msg
viewCreate form proposal =
    let
        ready =
            Issues.canCreate form

        anyway =
            Issues.acknowledging form.similar
    in
    div [ A.class "mnemo-issue-form", A.attribute "data-issue-form" "create" ]
        ([ viewSimilar form.similar
         , UI.field "Your name" (UI.textInput { value = form.by, placeholder = "ana", onInput = SetBy proposal.id })
         ]
            ++ viewError form
            ++ [ div [ A.class "mnemo-config-actions" ]
                    [ UI.btnPrimary
                        { label =
                            if form.sending then
                                "Creating…"

                            else if anyway then
                                "Create anyway"

                            else
                                "Create issue"
                        , enabled = ready
                        , onPress = SubmitCreate proposal.id
                        }
                    , UI.btn { label = "Cancel", enabled = not form.sending, onPress = Close proposal.id }
                    ]
               ]
        )


viewSimilar : SimilarState -> Html Msg
viewSimilar similar =
    case similar of
        SimilarLoading ->
            div [ A.class "muted" ] [ text "Looking for similar open issues…" ]

        SimilarFailed reason ->
            div [ A.class "mnemo-notice mnemo-notice-error", A.attribute "data-similar" "failed" ]
                [ text ("The similar open issues could not be read (" ++ reason ++ "). Create it anyway only if you checked the repository yourself.") ]

        SimilarLoaded [] ->
            div [ A.class "muted", A.attribute "data-similar" "none" ] [ text "No similar open issue found." ]

        SimilarLoaded found ->
            div [ A.class "mnemo-notice", A.attribute "data-similar" "found" ]
                [ text "Open issues that look like this one. Read them before creating another:"
                , ul [] (List.map viewSimilarItem found)
                ]


viewSimilarItem : Similar -> Html Msg
viewSimilarItem similar =
    let
        label =
            (case similar.number of
                Just number ->
                    "#" ++ String.fromInt number ++ " "

                Nothing ->
                    ""
            )
                ++ similar.title
    in
    li []
        [ case Maybe.andThen IssueData.githubIssueUrl similar.url of
            Just url ->
                a [ A.href url, A.target "_blank", A.rel "noopener noreferrer" ] [ text label ]

            Nothing ->
                text label
        ]


viewDiscard : Form -> Proposal -> Html Msg
viewDiscard form proposal =
    let
        ready =
            Issues.canDiscard form
    in
    div [ A.class "mnemo-issue-form", A.attribute "data-issue-form" "discard" ]
        ([ UI.field "Your name" (UI.textInput { value = form.by, placeholder = "ana", onInput = SetBy proposal.id })
         , UI.field "Reason" (UI.textInput { value = form.reason, placeholder = "known problem", onInput = SetReason proposal.id })
         ]
            ++ viewError form
            ++ [ div [ A.class "mnemo-config-actions" ]
                    [ UI.btnDanger
                        { label =
                            if form.sending then
                                "Discarding…"

                            else
                                "Discard"
                        , enabled = ready
                        , onPress = SubmitDiscard proposal.id
                        }
                    , UI.btn { label = "Cancel", enabled = not form.sending, onPress = Close proposal.id }
                    ]
               ]
        )


viewError : Form -> List (Html Msg)
viewError form =
    case form.error of
        Just message ->
            [ div [ A.class "mnemo-notice mnemo-notice-error", A.attribute "role" "alert" ] [ text message ] ]

        Nothing ->
            []
