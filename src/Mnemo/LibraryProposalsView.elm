module Mnemo.LibraryProposalsView exposing (approvalsSection, backlogSection)

{-| The views of the library refactor proposals (`mnemo-library-proposals`): a
block of the To approve page that lists the proposals still waiting in every
served space, and a block of the Backlog that lists the watched libraries of the
selected space and its proposals.

A card names the library, the release (linked to its GitHub release page), the
dependent, the candidates (file, symbols, what replaces them, risk, covering
tests), and the generated OpenSpec change, dev workflow, branch and draft pull
request. **Approve…** asks for a name and starts the dev workflow; **Refuse…**
asks for a name and a reason. This module renders and never sends.

-}

import Html exposing (Html, a, div, li, span, table, tbody, td, text, th, thead, tr, ul)
import Html.Attributes as A
import Mnemo.LibraryData as LibraryData exposing (Candidate, Proposal, Status(..))
import Mnemo.LibraryProposals as Libraries exposing (Form, Listing(..), Mode(..), Model, Msg(..))
import Studio.DesignSystem.Components as UI


{-| The block of the To approve page: the proposals the console listed as
waiting (`proposed`, or approved with a start that failed) that no decision of
this page has settled, in the console's order. Nothing is rendered when none
waits.
-}
approvalsSection : Model -> List Proposal -> Html Msg
approvalsSection model listed =
    let
        shown =
            List.map (Libraries.current model) listed
                |> List.filter LibraryData.waiting
    in
    if List.isEmpty shown then
        text ""

    else
        div [ A.class "mnemo-approvals-libraries", A.id "approvals-library-proposals" ]
            (div [ A.class "mnemo-approvals-head" ]
                [ span [ A.class "mnemo-title" ] [ text "Library refactorings" ]
                , UI.badge "accent" (String.fromInt (List.length shown))
                , span [ A.class "muted" ] [ text "a watched library released code a dependent duplicates; nothing starts until you press Approve" ]
                ]
                :: List.map (viewCard model) shown
            )


{-| The block of the Backlog: the libraries the selected space watches, then
its proposals, the waiting ones first. A console that does not serve the route
shows nothing; a failed read says so in one muted line.
-}
backlogSection : Model -> Html Msg
backlogSection model =
    case model.listing of
        ListingNotAsked ->
            text ""

        ListingLoading ->
            text ""

        ListingNotServed ->
            text ""

        ListingFailed reason ->
            wrapBacklog [ div [ A.class "muted" ] [ text ("The library proposals could not be read: " ++ reason) ] ]

        ListingLoaded listing ->
            if List.isEmpty listing.watched && List.isEmpty listing.proposals then
                text ""

            else
                let
                    proposals =
                        List.map (Libraries.current model) listing.proposals

                    ( open, settled ) =
                        List.partition LibraryData.waiting proposals
                in
                wrapBacklog
                    (viewWatched listing
                        ++ (if List.isEmpty proposals then
                                [ div [ A.class "muted" ] [ text "No release of a watched library was proposed yet." ] ]

                            else
                                List.map (viewCard model) (open ++ settled)
                           )
                    )


wrapBacklog : List (Html Msg) -> Html Msg
wrapBacklog body =
    div [ A.class "mnemo-backlog-libraries", A.id "backlog-library-proposals" ]
        (div [ A.class "mnemo-approvals-head" ]
            [ span [ A.class "mnemo-title" ] [ text "Library refactorings" ]
            , span [ A.class "muted" ] [ text "proposed when a watched library publishes a release" ]
            ]
            :: body
        )


viewWatched : LibraryData.Listing -> List (Html Msg)
viewWatched listing =
    if List.isEmpty listing.watched then
        []

    else
        [ div [ A.class "mnemo-run-meta", A.attribute "data-watched" "libraries" ]
            [ span [ A.class "muted" ] [ text "watched: " ]
            , ul []
                (List.map
                    (\library ->
                        li []
                            [ text
                                (library.name
                                    ++ (case library.repo of
                                            Just repo ->
                                                " (" ++ repo ++ ")"

                                            Nothing ->
                                                ""
                                       )
                                    ++ (if List.isEmpty library.dependents then
                                            ""

                                        else
                                            " → " ++ String.join ", " (List.map .name library.dependents)
                                       )
                                )
                            ]
                    )
                    listing.watched
                )
            , span [ A.class "muted" ]
                [ text
                    (listing.counts
                        |> List.filter (\( _, n ) -> n > 0)
                        |> List.map (\( status, n ) -> status ++ " " ++ String.fromInt n)
                        |> String.join " · "
                    )
                ]
            ]
        ]


viewCard : Model -> Proposal -> Html Msg
viewCard model listed =
    let
        proposal =
            Libraries.current model listed
    in
    div [ A.class "mnemo-approval-card mnemo-library-proposal", A.attribute "data-library-proposal" proposal.id ]
        ([ div [ A.class "mnemo-approval-title" ]
            [ span [ A.class "mnemo-run-title" ] [ text (proposal.library ++ " " ++ releaseName proposal ++ " → " ++ proposal.dependent) ]
            , UI.badge (statusVariant proposal) (statusText proposal)
            , case proposal.space of
                Just space ->
                    UI.badge "accent" space

                Nothing ->
                    text ""
            ]
         , viewRelease proposal
         ]
            ++ viewSummary proposal
            ++ [ section "Candidates" (viewCandidates proposal.candidates)
               , section "Generated" (viewGenerated proposal)
               ]
            ++ viewOutcome proposal
            ++ (if LibraryData.waiting proposal then
                    [ viewControls (Libraries.formFor proposal.id model) proposal ]

                else
                    []
               )
        )


section : String -> List (Html Msg) -> Html Msg
section title body =
    div [ A.class "mnemo-approval-section" ]
        (div [ A.class "mnemo-summary-label" ] [ text title ] :: body)


releaseName : Proposal -> String
releaseName proposal =
    case proposal.release.version of
        Just version ->
            version

        Nothing ->
            proposal.release.tag


statusText : Proposal -> String
statusText proposal =
    if LibraryData.startFailed proposal then
        "approved, not started"

    else
        LibraryData.statusLabel proposal.status


statusVariant : Proposal -> String
statusVariant proposal =
    if LibraryData.startFailed proposal then
        "warning"

    else
        case proposal.status of
            Proposed ->
                "accent"

            Failed ->
                "warning"

            _ ->
                "muted"


link : Maybe String -> String -> Html Msg
link url label =
    case url of
        Just href ->
            a [ A.href href, A.target "_blank", A.rel "noopener noreferrer", A.class "mnemo-pr-link", A.title (label ++ " (opens in a new tab)") ] [ text label ]

        Nothing ->
            span [] [ text label ]


viewRelease : Proposal -> Html Msg
viewRelease proposal =
    div [ A.class "mnemo-run-meta" ]
        [ span [ A.class "muted" ] [ text "release " ]
        , link (LibraryData.releaseUrl proposal)
            ((case proposal.libraryRepo of
                Just repo ->
                    repo ++ " "

                Nothing ->
                    ""
             )
                ++ proposal.release.tag
            )
        , text
            ((case proposal.release.commit of
                Just commit ->
                    " at " ++ String.left 7 commit

                Nothing ->
                    ""
             )
                ++ " · dependent "
                ++ proposal.dependent
                ++ (case proposal.dependentRepo of
                        Just repo ->
                            " (" ++ repo ++ ")"

                        Nothing ->
                            ""
                   )
                ++ (case proposal.checkedAt of
                        Just at ->
                            " · checked " ++ at

                        Nothing ->
                            ""
                   )
            )
        ]


viewSummary : Proposal -> List (Html Msg)
viewSummary proposal =
    case proposal.summary of
        Just summary ->
            if String.isEmpty (String.trim summary) then
                []

            else
                [ div [ A.class "mnemo-approval-generated" ]
                    [ UI.badge "warning" "generated"
                    , span [] [ text summary ]
                    ]
                ]

        Nothing ->
            []


viewCandidates : List Candidate -> List (Html Msg)
viewCandidates candidates =
    if List.isEmpty candidates then
        [ div [ A.class "muted" ] [ text "none listed" ] ]

    else
        [ div [ A.class "mnemo-library-candidates-scroll" ]
            [ table [ A.class "mnemo-library-candidates" ]
                [ thead []
                    [ tr []
                        (List.map (\h -> th [] [ text h ]) [ "file", "replaced by", "risk", "tests" ])
                    ]
                , tbody [] (List.map viewCandidate candidates)
                ]
            ]
        ]


viewCandidate : Candidate -> Html Msg
viewCandidate candidate =
    tr [ A.attribute "data-candidate" candidate.file ]
        [ td []
            [ Html.code [] [ text candidate.file ]
            , if List.isEmpty candidate.symbols then
                text ""

              else
                div [ A.class "muted" ] [ text (String.join ", " candidate.symbols) ]
            ]
        , td []
            [ Html.code [] [ text candidate.replacement ]
            , case candidate.differences of
                Just differences ->
                    div [ A.class "muted" ] [ text ("differences: " ++ differences) ]

                Nothing ->
                    text ""
            ]
        , td [] [ text (Maybe.withDefault "not given" candidate.risk) ]
        , td []
            [ text
                (if List.isEmpty candidate.tests then
                    "none named"

                 else
                    String.join ", " candidate.tests
                )
            ]
        ]


viewGenerated : Proposal -> List (Html Msg)
viewGenerated proposal =
    let
        row label value =
            case value of
                Just v ->
                    [ li [] [ span [ A.class "muted" ] [ text (label ++ " ") ], Html.code [] [ text v ] ] ]

                Nothing ->
                    []

        pullRequest =
            case proposal.pullRequest of
                Just url ->
                    [ li [] [ span [ A.class "muted" ] [ text "draft pull request " ], link (LibraryData.pullRequestUrl proposal) url ] ]

                Nothing ->
                    []

        rows =
            row "OpenSpec change" proposal.change
                ++ row "dev workflow" proposal.workflow
                ++ row "slices" proposal.slices
                ++ row "branch" proposal.branch
                ++ pullRequest
    in
    if List.isEmpty rows then
        [ div [ A.class "muted" ] [ text "nothing generated" ] ]

    else
        [ ul [ A.class "mnemo-approval-list" ] rows ]


{-| What was decided or what went wrong: who approved and the start, who
refused and why, or the failure of the check.
-}
viewOutcome : Proposal -> List (Html Msg)
viewOutcome proposal =
    let
        by =
            case proposal.decidedBy of
                Just name ->
                    " by " ++ name

                Nothing ->
                    ""

        line content =
            [ div [ A.class "mnemo-run-meta", A.attribute "data-outcome" (LibraryData.statusLabel proposal.status) ] content ]
    in
    case proposal.status of
        Approved ->
            case proposal.startedAt of
                Just at ->
                    line
                        [ text
                            ("approved"
                                ++ by
                                ++ ", dev workflow started "
                                ++ at
                                ++ (case proposal.startOutput of
                                        Just output ->
                                            ": " ++ output

                                        Nothing ->
                                            ""
                                   )
                            )
                        ]

                Nothing ->
                    [ div [ A.class "mnemo-notice mnemo-notice-error", A.attribute "data-outcome" "start-failed" ]
                        [ text
                            ("approved"
                                ++ by
                                ++ ", but the dev workflow did not start"
                                ++ (case proposal.startError of
                                        Just err ->
                                            ": " ++ err

                                        Nothing ->
                                            ""
                                   )
                                ++ ". Approving again retries only the start."
                            )
                        ]
                    ]

        Refused ->
            line
                [ text
                    ("refused"
                        ++ by
                        ++ (case proposal.reason of
                                Just reason ->
                                    ": " ++ reason

                                Nothing ->
                                    ""
                           )
                    )
                ]

        Failed ->
            line [ text ("the check failed" ++ (proposal.failure |> Maybe.map (\f -> ": " ++ f) |> Maybe.withDefault "")) ]

        NoCandidate ->
            line [ text "the analysis found no candidate: nothing was generated" ]

        _ ->
            []


viewControls : Form -> Proposal -> Html Msg
viewControls form proposal =
    case form.mode of
        Idle ->
            div [ A.class "mnemo-config-actions" ]
                [ UI.btnPrimary
                    { label =
                        if LibraryData.startFailed proposal then
                            "Retry the start…"

                        else
                            "Approve…"
                    , enabled = True
                    , onPress = OpenApprove proposal.id
                    }
                , if proposal.status == Proposed then
                    UI.btn { label = "Refuse…", enabled = True, onPress = OpenRefuse proposal.id }

                  else
                    text ""
                ]

        Approving ->
            div [ A.class "mnemo-issue-form", A.attribute "data-library-form" "approve" ]
                ([ div [ A.class "muted" ]
                    [ text
                        ("Approving starts "
                            ++ Maybe.withDefault "the generated dev workflow" proposal.workflow
                            ++ " on the console, which works on the draft pull request."
                        )
                    ]
                 , UI.field "Your name" (UI.textInput { value = form.by, placeholder = "ana", onInput = SetBy proposal.id })
                 ]
                    ++ viewError form
                    ++ [ div [ A.class "mnemo-config-actions" ]
                            [ UI.btnPrimary
                                { label =
                                    if form.sending then
                                        "Approving…"

                                    else
                                        "Approve and start"
                                , enabled = Libraries.canApprove form
                                , onPress = SubmitApprove proposal.id
                                }
                            , UI.btn { label = "Cancel", enabled = not form.sending, onPress = Close proposal.id }
                            ]
                       ]
                )

        Refusing ->
            div [ A.class "mnemo-issue-form", A.attribute "data-library-form" "refuse" ]
                ([ div [ A.class "muted" ] [ text "Refusing records who and why; this version is never proposed again, a newer release is." ]
                 , UI.field "Your name" (UI.textInput { value = form.by, placeholder = "ana", onInput = SetBy proposal.id })
                 , UI.field "Reason" (UI.textInput { value = form.reason, placeholder = "the differences matter", onInput = SetReason proposal.id })
                 ]
                    ++ viewError form
                    ++ [ div [ A.class "mnemo-config-actions" ]
                            [ UI.btnDanger
                                { label =
                                    if form.sending then
                                        "Refusing…"

                                    else
                                        "Refuse"
                                , enabled = Libraries.canRefuse form
                                , onPress = SubmitRefuse proposal.id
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
