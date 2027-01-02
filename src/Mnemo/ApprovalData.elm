module Mnemo.ApprovalData exposing
    ( Approval
    , Approvals
    , Effect
    , Evidence
    , Kind(..)
    , OpenPoints
    , PlanFile
    , PlanFiles
    , PullRequest
    , Request
    , RequestBody(..)
    , Requests
    , Route
    , SelectSpace
    , SpaceRead
    , approvalsDecoder
    , httpUrl
    , requestsFor
    , unavailableReason
    )

{-| The shapes of `GET /api/approvals` (poc-graphos `console-approvals`) and the
requests the page sends to approve an item (`mnemo-to-approve`).

A fact the console did not read is `Nothing` here and its reason is under
`unavailable`; the page shows the reason and never turns a missing fact into
"none". The page never builds a route: the `approve` descriptor of an item is the
write it sends, with the session's own CSRF token and the person's `by`.

-}

import Dict exposing (Dict)
import Json.Decode as D exposing (Decoder)
import Json.Encode as E
import Mnemo.IssueData as IssueData
import Mnemo.LibraryData as LibraryData
import Url


type Kind
    = RunStep
    | DeliveryGate


type alias Approvals =
    { count : Int
    , digest : Maybe String
    , items : List Approval
    , spaces : List SpaceRead
    , issueProposals : List IssueData.Proposal
    , libraryProposals : List LibraryData.Proposal
    }


{-| One served space: its count, and the error that kept it from being read.
-}
type alias SpaceRead =
    { space : String
    , count : Int
    , error : Maybe String
    }


type alias Approval =
    { id : String
    , kind : Kind
    , space : String
    , title : String
    , since : Maybe String
    , effect : Effect
    , links : Dict String String
    , pullRequests : Maybe (List PullRequest)
    , planFiles : Maybe PlanFiles
    , evidence : Maybe (List Evidence)
    , openPoints : OpenPoints
    , summary : Maybe String
    , refuse : Maybe String
    , approve : Route
    , unavailable : Dict String String
    }


type alias Effect =
    { text : String
    , unblocks : List String
    }


type alias PullRequest =
    { repo : String
    , number : Int
    , title : String
    , url : Maybe String
    , state : String
    , merged : Bool
    , ci : Maybe String
    , mergeable : Maybe Bool
    , head : Maybe String
    }


type alias PlanFile =
    { name : String
    , path : String
    , url : Maybe String
    }


type alias PlanFiles =
    { change : String
    , head : Maybe String
    , files : List PlanFile
    }


type alias Evidence =
    { name : String
    , source : String
    , status : String
    , by : Maybe String
    , at : Maybe String
    , detail : Maybe String
    , url : Maybe String
    }


{-| The open points: each list is `Nothing` when the console could not read it.
-}
type alias OpenPoints =
    { tasks : Maybe (List String)
    , personTasks : Maybe (List String)
    , checks : Maybe (List String)
    }


{-| The write that selects a space first, when the gate is in another space.
-}
type alias SelectSpace =
    { method : String
    , path : String
    , body : E.Value
    }


type alias Route =
    { method : String
    , path : String
    , bodyKind : String
    , selectSpace : Maybe SelectSpace
    , available : Bool
    , reason : Maybe String
    }



-- DECODERS


approvalsDecoder : Decoder Approvals
approvalsDecoder =
    D.map6 Approvals
        (D.field "count" D.int)
        (D.maybe (D.field "digest" D.string))
        (D.field "approvals" (D.list approvalDecoder))
        (D.field "spaces" (D.list spaceReadDecoder))
        (D.oneOf [ D.field "issue_proposals" IssueData.lenientProposals, D.succeed [] ])
        (D.oneOf [ D.field "library_proposals" LibraryData.lenientProposals, D.succeed [] ])


spaceReadDecoder : Decoder SpaceRead
spaceReadDecoder =
    D.map3 SpaceRead
        (D.field "space" D.string)
        (D.field "count" D.int)
        (nullable "error" D.string)


kindDecoder : Decoder Kind
kindDecoder =
    D.string
        |> D.andThen
            (\text ->
                case text of
                    "run_step" ->
                        D.succeed RunStep

                    "delivery_gate" ->
                        D.succeed DeliveryGate

                    other ->
                        D.fail ("unknown approval kind " ++ other)
            )


{-| A field that is absent or `null` is `Nothing`; a field of the wrong type is an error.
-}
nullable : String -> Decoder a -> Decoder (Maybe a)
nullable name decoder =
    D.oneOf
        [ D.field name (D.nullable decoder)
        , D.succeed Nothing
        ]


andMap : Decoder a -> Decoder (a -> b) -> Decoder b
andMap =
    D.map2 (|>)


approvalDecoder : Decoder Approval
approvalDecoder =
    D.succeed Approval
        |> andMap (D.field "id" D.string)
        |> andMap (D.field "kind" kindDecoder)
        |> andMap (D.field "space" D.string)
        |> andMap (D.field "title" D.string)
        |> andMap (nullable "since" D.string)
        |> andMap (D.field "effect" effectDecoder)
        |> andMap (D.oneOf [ D.field "links" (D.dict D.string), D.succeed Dict.empty ])
        |> andMap (nullable "pull_requests" (D.list pullRequestDecoder))
        |> andMap (nullable "plan_files" planFilesDecoder)
        |> andMap (nullable "evidence" (D.list evidenceDecoder))
        |> andMap (D.oneOf [ D.field "open_points" openPointsDecoder, D.succeed (OpenPoints Nothing Nothing Nothing) ])
        |> andMap (nullable "summary" D.string)
        |> andMap (nullable "refuse" D.string)
        |> andMap (D.field "approve" routeDecoder)
        |> andMap (D.oneOf [ D.field "unavailable" (D.dict D.string), D.succeed Dict.empty ])


effectDecoder : Decoder Effect
effectDecoder =
    D.map2 Effect
        (D.field "text" D.string)
        (D.oneOf [ D.field "unblocks" (D.list D.string), D.succeed [] ])


pullRequestDecoder : Decoder PullRequest
pullRequestDecoder =
    D.succeed PullRequest
        |> andMap (D.field "repo" D.string)
        |> andMap (D.field "number" D.int)
        |> andMap (D.oneOf [ D.field "title" D.string, D.succeed "" ])
        |> andMap (nullable "url" D.string)
        |> andMap (D.field "state" D.string)
        |> andMap (D.oneOf [ D.field "merged" D.bool, D.succeed False ])
        |> andMap (nullable "ci" D.string)
        |> andMap (nullable "mergeable" D.bool)
        |> andMap (nullable "head" D.string)


planFilesDecoder : Decoder PlanFiles
planFilesDecoder =
    D.map3 PlanFiles
        (D.field "change" D.string)
        (nullable "head" D.string)
        (D.field "files" (D.list planFileDecoder))


planFileDecoder : Decoder PlanFile
planFileDecoder =
    D.map3 PlanFile
        (D.field "name" D.string)
        (D.field "path" D.string)
        (nullable "url" D.string)


evidenceDecoder : Decoder Evidence
evidenceDecoder =
    D.succeed Evidence
        |> andMap (D.field "name" D.string)
        |> andMap (D.oneOf [ D.field "source" D.string, D.succeed "" ])
        |> andMap (D.oneOf [ D.field "status" D.string, D.succeed "" ])
        |> andMap (nullable "by" D.string)
        |> andMap (nullable "at" D.string)
        |> andMap (nullable "detail" D.string)
        |> andMap (nullable "url" D.string)


openPointsDecoder : Decoder OpenPoints
openPointsDecoder =
    D.map3 OpenPoints
        (nullable "tasks" (D.list D.string))
        (nullable "person_tasks" (D.list D.string))
        (nullable "checks" (D.list D.string))


routeDecoder : Decoder Route
routeDecoder =
    D.map6 Route
        (D.field "method" D.string)
        (D.field "path" D.string)
        (D.field "body_kind" D.string)
        (nullable "select_space" selectSpaceDecoder)
        (D.field "available" D.bool)
        (nullable "reason" D.string)


selectSpaceDecoder : Decoder SelectSpace
selectSpaceDecoder =
    D.map3 SelectSpace
        (D.field "method" D.string)
        (D.field "path" D.string)
        (D.field "body" D.value)


{-| Why the console left a field out, from `unavailable.<field>`.
-}
unavailableReason : String -> Approval -> Maybe String
unavailableReason field approval =
    Dict.get field approval.unavailable



-- REQUESTS


type RequestBody
    = FormBody String
    | JsonBody E.Value


{-| One request, as values a test can read.
-}
type alias Request =
    { method : String
    , url : String
    , headers : List ( String, String )
    , body : RequestBody
    }


{-| The requests that approve an item: the write that selects the space first,
when the console said so, and the approval itself.
-}
type alias Requests =
    { select : Maybe Request
    , approve : Request
    }


{-| An `http` or `https` URL only: the page links nothing else.
-}
httpUrl : Maybe String -> Maybe String
httpUrl url =
    case url of
        Just value ->
            if String.startsWith "https://" value || String.startsWith "http://" value then
                url

            else
                Nothing

        Nothing ->
            Nothing


{-| A path of this console: one slash, then something that is not another slash
or a backslash, so the session's CSRF token never goes to another host.
-}
ownPath : String -> Bool
ownPath path =
    String.startsWith "/" path
        && not (String.startsWith "//" path)
        && not (String.startsWith "/\\" path)
        && not (String.contains "://" path)


{-| The exact requests of the `approve` descriptor: its method and path, its body
kind (`form`: `by=<name>`, `json`: `{"by": <name>}`), `Accept: application/json`
and the session's `X-CSRF-Token` (the descriptor only names it). `Nothing` when
the descriptor is not available, names a method other than `POST`, or a path
that is not one of this console.
-}
requestsFor : { csrf : String, by : String } -> Route -> Maybe Requests
requestsFor config route =
    let
        headers =
            [ ( "X-CSRF-Token", config.csrf ), ( "Accept", "application/json" ) ]

        body =
            case route.bodyKind of
                "form" ->
                    Just (FormBody ("by=" ++ Url.percentEncode config.by))

                "json" ->
                    Just (JsonBody (E.object [ ( "by", E.string config.by ) ]))

                _ ->
                    Nothing

        selectOf select =
            if select.method == "POST" && ownPath select.path then
                Just (Just { method = "POST", url = select.path, headers = headers, body = JsonBody select.body })

            else
                Nothing

        selected =
            case route.selectSpace of
                Nothing ->
                    Just Nothing

                Just select ->
                    selectOf select
    in
    if route.available && route.method == "POST" && ownPath route.path then
        Maybe.map2
            (\requestBody select ->
                { select = select
                , approve = { method = "POST", url = route.path, headers = headers, body = requestBody }
                }
            )
            body
            selected

    else
        Nothing
