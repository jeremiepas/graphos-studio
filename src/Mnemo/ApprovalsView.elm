module Mnemo.ApprovalsView exposing (navLabel, view)

{-| The To approve page (`mnemo-to-approve`): every approval that waits for a
person, in every served space, one card each. A card says what approving does,
links the pull requests and the plan files, lists the evidence and the open
points, and holds the Approve control. What the console did not read is shown
muted with its reason, never as "none". There is no refuse control: the console
has no refuse route, and says so per item.
-}

import Dict
import Html exposing (Html, a, div, li, span, text, ul)
import Html.Attributes as A
import Mnemo.ApprovalData as Data exposing (Approval, Evidence, Kind(..), PlanFile, PullRequest)
import Mnemo.Approvals as Approvals
import Mnemo.Format as Format
import Mnemo.IssueProposalsView as IssueProposalsView
import Mnemo.LibraryProposalsView as LibraryProposalsView
import Mnemo.State exposing (Model, Msg(..))
import Studio.DesignSystem.Components as UI


{-| The nav label: the count appears as soon as a read answered.
-}
navLabel : Model -> String
navLabel model =
    case Approvals.count model.approvals of
        Just n ->
            "To approve (" ++ String.fromInt n ++ ")"

        Nothing ->
            "To approve"


view : Model -> Html Msg
view model =
    div [ A.class "mnemo-detail", A.id "approvals-page" ]
        [ case model.session of
            Nothing ->
                UI.emptyState "No session."

            Just _ ->
                viewLoaded model
        ]


viewLoaded : Model -> Html Msg
viewLoaded model =
    case model.approvals.list of
        Approvals.Loading ->
            UI.emptyState "Loading the approvals…"

        Approvals.NotServed ->
            div [ A.id "approvals-not-served", A.class "mnemo-notice" ]
                [ span [] [ text "This console does not offer approvals yet: it answered 404 to GET /api/approvals." ]
                , UI.btn { label = "Retry", enabled = True, onPress = Retry }
                ]

        Approvals.Stale stale ->
            div [ A.class "mnemo-approvals" ]
                (div [ A.class "mnemo-notice mnemo-notice-error", A.id "approvals-stale" ]
                    [ span [] [ text stale.notice ]
                    , UI.btn { label = "Retry", enabled = True, onPress = Retry }
                    ]
                    :: (case stale.data of
                            Just answer ->
                                viewAnswer model answer

                            Nothing ->
                                []
                       )
                )

        Approvals.Loaded loaded ->
            div [ A.class "mnemo-approvals" ] (viewAnswer model loaded.data)


viewAnswer : Model -> Data.Approvals -> List (Html Msg)
viewAnswer model answer =
    [ div [ A.class "mnemo-approvals-head" ]
        [ span [ A.class "mnemo-title" ] [ text "To approve" ]
        , UI.badge
            (if List.isEmpty answer.items then
                "muted"

             else
                "accent"
            )
            (String.fromInt (List.length answer.items))
        , span [ A.class "muted" ] [ text "oldest first, every served space" ]
        ]
    , UI.field "Your name"
        (UI.textInput
            { value = model.proposal.by
            , placeholder = "ana"
            , onInput = SetBy
            }
        )
    ]
        ++ List.map viewSpaceError (List.filter (\read -> read.error /= Nothing) answer.spaces)
        ++ (if List.isEmpty answer.items then
                [ UI.emptyState "Nothing waits for your approval." ]

            else
                List.map (viewCard model) answer.items
           )
        ++ [ Html.map IssueMsg (IssueProposalsView.approvalsSection model.issues answer.issueProposals)
           , Html.map LibraryMsg (LibraryProposalsView.approvalsSection model.libraries answer.libraryProposals)
           ]


viewSpaceError : Data.SpaceRead -> Html Msg
viewSpaceError read =
    div [ A.class "mnemo-notice mnemo-notice-error mnemo-approvals-space-error" ]
        [ span []
            [ text
                ("The space "
                    ++ read.space
                    ++ " could not be read: "
                    ++ Maybe.withDefault "" read.error
                    ++ " Its approvals are not listed."
                )
            ]
        ]


kindLabel : Kind -> String
kindLabel kind =
    case kind of
        RunStep ->
            "run step"

        DeliveryGate ->
            "delivery gate"


viewCard : Model -> Approval -> Html Msg
viewCard model item =
    div [ A.class "mnemo-approval-card", A.attribute "data-approval" item.id ]
        [ div [ A.class "mnemo-approval-title" ]
            [ span [ A.class "mnemo-run-title" ] [ text item.title ]
            , UI.badge "muted" (kindLabel item.kind)
            , UI.badge "accent" item.space
            ]
        , div [ A.class "muted mnemo-approval-since" ]
            [ text
                (case item.since of
                    Just since ->
                        "Waiting since " ++ Format.relative model.now since

                    Nothing ->
                        "Waiting since: not available" ++ reasonSuffix "since" item
                )
            ]
        , section "What approving does"
            [ div [] [ text item.effect.text ]
            , if List.isEmpty item.effect.unblocks then
                text ""

              else
                div [ A.class "muted" ] [ text ("Lets go: " ++ String.join ", " item.effect.unblocks) ]
            ]
        , section "Pull requests" (viewPullRequests item)
        , section "Plan files" (viewPlanFiles item)
        , section "Evidence" (viewEvidence item)
        , section "Open points" (viewOpenPoints item)
        , viewLinks item
        , section "Summary"
            (case item.summary of
                Just summary ->
                    [ div [ A.class "mnemo-approval-generated" ]
                        [ UI.badge "warning" "generated"
                        , span [] [ text summary ]
                        ]
                    ]

                Nothing ->
                    [ unavailable "not available" "summary" item ]
            )
        , viewRefuse item
        , viewControl model item
        ]


section : String -> List (Html Msg) -> Html Msg
section title body =
    div [ A.class "mnemo-approval-section" ]
        (div [ A.class "mnemo-summary-label" ] [ text title ] :: body)


reasonSuffix : String -> Approval -> String
reasonSuffix field item =
    case Data.unavailableReason field item of
        Just reason ->
            " (" ++ reason ++ ")"

        Nothing ->
            ""


unavailable : String -> String -> Approval -> Html Msg
unavailable what field item =
    div [ A.class "muted mnemo-unavailable" ]
        [ text (String.trim (what ++ reasonSuffix field item)) ]


externalLink : Maybe String -> String -> Html Msg
externalLink url label =
    case Data.httpUrl url of
        Just href ->
            a
                [ A.class "mnemo-pr-link"
                , A.href href
                , A.target "_blank"
                , A.rel "noopener noreferrer"
                , A.title (label ++ " (opens in a new tab)")
                ]
                [ text label ]

        Nothing ->
            text label


viewPullRequests : Approval -> List (Html Msg)
viewPullRequests item =
    case item.pullRequests of
        Nothing ->
            [ unavailable "not available" "pull_requests" item ]

        Just [] ->
            [ div [ A.class "muted" ] [ text "none" ] ]

        Just prs ->
            [ ul [ A.class "mnemo-approval-list" ] (List.map viewPullRequest prs) ]


viewPullRequest : PullRequest -> Html Msg
viewPullRequest pr =
    li [ A.class "mnemo-approval-pr" ]
        [ externalLink pr.url (pr.repo ++ "#" ++ String.fromInt pr.number)
        , text
            (" "
                ++ (if pr.merged then
                        "merged"

                    else
                        String.toLower pr.state
                   )
                ++ " · CI "
                ++ Maybe.withDefault "unknown" pr.ci
                ++ " · "
                ++ (case pr.mergeable of
                        Just True ->
                            "mergeable"

                        Just False ->
                            "not mergeable"

                        Nothing ->
                            "mergeability unknown"
                   )
                ++ (if String.isEmpty pr.title then
                        ""

                    else
                        " · " ++ pr.title
                   )
            )
        ]


viewPlanFiles : Approval -> List (Html Msg)
viewPlanFiles item =
    case item.planFiles of
        Nothing ->
            [ unavailable "not available" "plan_files" item ]

        Just plan ->
            if List.isEmpty plan.files then
                [ div [ A.class "muted" ] [ text ("The change " ++ plan.change ++ " has no plan file.") ] ]

            else
                [ div [ A.class "muted" ]
                    [ text
                        ("Change "
                            ++ plan.change
                            ++ (case plan.head of
                                    Just head ->
                                        " at " ++ String.left 7 head

                                    Nothing ->
                                        ", no pull request head: paths only"
                               )
                        )
                    ]
                , ul [ A.class "mnemo-approval-list" ] (List.map viewPlanFile plan.files)
                ]


viewPlanFile : PlanFile -> Html Msg
viewPlanFile file =
    li [ A.class "mnemo-approval-plan-file" ]
        [ externalLink file.url file.name
        , span [ A.class "muted" ] [ text (" " ++ file.path) ]
        ]


viewEvidence : Approval -> List (Html Msg)
viewEvidence item =
    case item.evidence of
        Nothing ->
            [ unavailable "not available" "evidence" item ]

        Just [] ->
            [ div [ A.class "muted" ] [ text "none recorded" ] ]

        Just rows ->
            [ ul [ A.class "mnemo-approval-list" ] (List.map (viewEvidenceRow item) rows) ]


viewEvidenceRow : Approval -> Evidence -> Html Msg
viewEvidenceRow _ row =
    li [ A.class "mnemo-approval-evidence" ]
        [ externalLink row.url row.name
        , text
            (" · "
                ++ row.status
                ++ (case row.by of
                        Just by ->
                            " · " ++ by

                        Nothing ->
                            ""
                   )
                ++ (case row.at of
                        Just at ->
                            " · " ++ at

                        Nothing ->
                            ""
                   )
            )
        , case row.detail of
            Just detail ->
                div [ A.class "muted" ] [ text detail ]

            Nothing ->
                text ""
        ]


viewOpenPoints : Approval -> List (Html Msg)
viewOpenPoints item =
    [ points "Tasks" "open_points.tasks" item.openPoints.tasks item
    , points "Tasks left to a person" "open_points.person_tasks" item.openPoints.personTasks item
    , points "Checks" "open_points.checks" item.openPoints.checks item
    ]


points : String -> String -> Maybe (List String) -> Approval -> Html Msg
points label field value item =
    case value of
        Nothing ->
            unavailable (label ++ ": not available") field item

        Just [] ->
            div [ A.class "muted" ] [ text (label ++ ": none open") ]

        Just rows ->
            div []
                [ div [] [ text (label ++ ":") ]
                , ul [ A.class "mnemo-approval-list mnemo-approval-open" ]
                    (List.map (\row -> li [] [ text row ]) rows)
                ]


viewLinks : Approval -> Html Msg
viewLinks item =
    let
        own ( _, path ) =
            String.startsWith "/" path && not (String.startsWith "//" path)

        links =
            Dict.toList item.links |> List.filter own
    in
    if List.isEmpty links then
        text ""

    else
        section "On this console"
            [ div []
                (List.intersperse (text " · ")
                    (List.map
                        (\( name, path ) ->
                            a
                                [ A.class "mnemo-pr-link"
                                , A.href path
                                , A.target "_blank"
                                , A.rel "noopener noreferrer"
                                ]
                                [ text (String.replace "_" " " name) ]
                        )
                        links
                    )
                )
            ]


viewRefuse : Approval -> Html Msg
viewRefuse item =
    case item.refuse of
        Just _ ->
            text ""

        Nothing ->
            unavailable "Refusing is not available" "refuse" item


viewControl : Model -> Approval -> Html Msg
viewControl model item =
    let
        blocked =
            Approvals.blockedReason model.proposal.by item model.approvals

        control =
            Approvals.controlFor item.id model.approvals

        label =
            case control of
                Approvals.SelectingSpace ->
                    "Selecting the space…"

                Approvals.Sending ->
                    "Approving…"

                Approvals.Sent ->
                    "Approved, reading again…"

                Approvals.GivenElsewhere ->
                    "Already given"

                Approvals.Waiting ->
                    "Approve"
    in
    div [ A.class "mnemo-approval-control" ]
        [ UI.btnPrimary { label = label, enabled = blocked == Nothing, onPress = ApproveItem item.id }
        , case ( blocked, control ) of
            ( Just reason, Approvals.Waiting ) ->
                div [ A.class "muted mnemo-approval-blocked" ] [ text reason ]

            _ ->
                text ""
        , case Approvals.noticeFor item.id model.approvals of
            Just notice ->
                div [ A.class "mnemo-notice mnemo-approval-notice" ] [ span [] [ text notice ] ]

            Nothing ->
                text ""
        ]
