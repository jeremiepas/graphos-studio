port module Main exposing (main)

{-| Graphos Studio (`studio-app-shell`): one Model, one Msg, one update.
Effects live at the edges — HTTP (Studio.Api), files (elm/file), the renderer
and persistence ports. Navigation implements the `viewer-navigation` semantics
(Studio.Navigation, invariants verified by that change's Lean model).

Connected-mode edits are optimistic: applied locally at accept time, reverted
(inverse intent + pre-action stack snapshot) when the server rejects.

-}

import Browser
import Browser.Events
import Browser.Navigation as Nav
import Dict exposing (Dict)
import File exposing (File)
import File.Download
import File.Select
import Html exposing (Html, div, h1, h2, input, p, span, text)
import Html.Attributes as A
import Html.Events as Ev
import Json.Decode as D
import Json.Encode as E
import Process
import Set
import Studio.Api as Api
import Studio.Data.Connection as Connection exposing (OverviewFetch(..))
import Studio.Data.Graph as Graph exposing (Graph)
import Studio.Data.Payload as Payload exposing (Payload(..))
import Studio.Data.Residency as Residency
import Studio.Data.Slice as Slice
import Studio.Data.Source as Source
import Studio.DesignSystem.Components as UI
import Studio.DesignSystem.Tokens as Tokens exposing (Theme(..))
import Studio.DialogFocus as DF
import Studio.Edit as Edit
import Studio.Groups as Groups
import Studio.Navigation as Navi exposing (Position(..))
import Studio.Persist as Persist
import Studio.Scope as Scope
import Studio.Tuning as Tuning
import Task
import Time
import Url exposing (Url)



-- PORTS


port toRenderer : E.Value -> Cmd msg


port fromRenderer : (D.Value -> msg) -> Sub msg


port persist : E.Value -> Cmd msg


{-| What storage holds for a key after another tab changed it, or after a
write of this tab failed (`failed: true`); `value` is null for a removed key.
-}
port storageChanged : (D.Value -> msg) -> Sub msg



-- ── Dialog focus ports (browser glue moves focus, Elm decides where) ───────


port openDialog : { stops : List String, index : Int } -> Cmd msg


port moveFocus : String -> Cmd msg


port restoreFocus : E.Value -> Cmd msg



-- CONSTANTS


{-| File-mode size guard lives in `Studio.Data.Source` (`studio-data-sources`):
refuse files above this rather than freezing the tab, and recommend connected
mode. Referenced here via `Source.sizeThresholdBytes`.
-}



-- MODEL


type Source
    = NoGraph
    | FileMode String
    | Connected { origin : String, caps : Api.Capabilities }
    | Disconnected { origin : String }


type Dialog
    = ConfirmIntent Edit.EditIntent
    | OfferReplay (List Edit.EditIntent)
    | ExportScopeDialog { title : String, bake : Bool }
    | GalleryDemo { message : String }
    | AdoptState { source : String, identity : String, candidates : List Persist.Candidate, choice : Maybe String }


{-| Where a slice request was sent and under which graph hash: an answer to a
request issued before the caches were dropped is ignored, never merged.
-}
type alias SliceTicket =
    { origin : String
    , issuedFor : String
    , token : Int
    , request : Payload.Request
    }


{-| Where an edit was sent: the lineage source and the identity it was made
against, so a late answer records the Studio's own edit for that version only.
-}
type alias EditBase =
    { source : Maybe String
    , base : Maybe String
    }


{-| A group request: the graph hash it was issued under and the group's
membership key (`Groups.memberKey`).
-}
type alias GroupTicket =
    { issuedFor : String
    , key : String
    }


{-| A toast; `retry` re-issues the slice request that failed.
-}
type alias Toast =
    { id : Int, level : String, message : String, retry : Maybe Payload.Request }


type alias Model =
    { key : Nav.Key
    , theme : Theme
    , stored : Dict String D.Value
    , now : Int
    , source : Source
    , graph : Graph
    , identity : Maybe String
    , caps : Api.Capabilities
    , probed : Int
    , overview : Maybe Api.Overview
    , probedOverview : Maybe Api.Overview
    , payload : Payload
    , pinned : Set.Set String
    , liveTuning : Tuning.Tuning
    , appliedTuning : Tuning.Tuning
    , tuningSeq : Int
    , nav : Navi.ViewState
    , pendingHash : Maybe String
    , suppressUrlMsg : Bool
    , groups : List Groups.Group
    , serverCounts : Dict Int Int
    , groupEval : Dict String Groups.Evaluation
    , groupCounts : Maybe { keys : List String, resolution : Groups.Resolution }
    , groupMembers : Dict String (Set.Set String)
    , groupPending : Groups.Pending
    , carryGroups : Bool
    , serverGroups : Maybe (List Groups.Group)
    , apiToken : String
    , editingGroup : Maybe Int
    , stack : Edit.UndoStack
    , log : List Edit.EditIntent
    , scope : Scope.Scope
    , scopeBoundary : Bool
    , scopePreview : Bool
    , dialog : Maybe Dialog
    , dialogStops : List String
    , focusIndex : Int
    , toasts : List Toast
    , toastSeq : Int
    , originInput : String
    , connecting : Bool
    , connectingOrigin : Maybe String
    , overviewFetch : OverviewFetch
    , groupForm : { name : String, query : String, color : String }
    , editLabel : String
    , editKind : String
    , edgeTarget : String
    , edgeRelation : String
    , newNodeId : String
    , newNodeLabel : String
    , dropActive : Bool
    , helpOpen : Bool
    , galleryOpen : Bool
    , galleryTitle : String
    , gallerySelect : String
    , gallerySlider : Int
    }



-- INIT


type alias Flags =
    { stored : Dict String D.Value
    , osDark : Bool
    , now : Int
    }


flagsDecoder : D.Decoder Flags
flagsDecoder =
    D.map3 Flags
        (D.field "stored" (D.dict D.value))
        (D.field "osDark" D.bool)
        (D.oneOf [ D.field "now" D.int, D.succeed 0 ])


init : D.Value -> Url -> Nav.Key -> ( Model, Cmd Msg )
init flagsValue url key =
    let
        flags =
            D.decodeValue flagsDecoder flagsValue
                |> Result.withDefault { stored = Dict.empty, osDark = False, now = 0 }

        theme =
            case Dict.get "graphos-studio:theme" flags.stored of
                Just v ->
                    D.decodeValue D.string v
                        |> Result.map Tokens.themeFromString
                        |> Result.withDefault (defaultTheme flags.osDark)

                Nothing ->
                    defaultTheme flags.osDark
    in
    ( { key = key
      , theme = theme
      , stored = flags.stored
      , now = flags.now
      , source = NoGraph
      , graph = Graph.empty
      , identity = Nothing
      , caps = Api.noCapabilities
      , probed = 0
      , overview = Nothing
      , probedOverview = Nothing
      , payload = Embedded
      , pinned = Set.empty
      , liveTuning = Tuning.defaults
      , appliedTuning = Tuning.defaults
      , tuningSeq = 0
      , nav = Navi.initialState
      , pendingHash = url.fragment
      , suppressUrlMsg = False
      , groups = []
      , serverCounts = Dict.empty
      , groupEval = Dict.empty
      , groupCounts = Nothing
      , groupMembers = Dict.empty
      , groupPending = Groups.noPending
      , carryGroups = False
      , serverGroups = Nothing
      , apiToken = ""
      , editingGroup = Nothing
      , stack = Edit.emptyStack
      , log = []
      , scope = Scope.empty
      , scopeBoundary = False
      , scopePreview = False
      , dialog = Nothing
      , dialogStops = []
      , focusIndex = 0
      , toasts = []
      , toastSeq = 0
      , originInput = "http://localhost:8080"
      , connecting = False
      , connectingOrigin = Nothing
      , overviewFetch = Idle
      , groupForm = { name = "", query = "", color = Tokens.defaultGroupColor }
      , editLabel = ""
      , editKind = ""
      , edgeTarget = ""
      , edgeRelation = "references"
      , newNodeId = ""
      , newNodeLabel = ""
      , dropActive = False
      , helpOpen = False
      , galleryOpen = False
      , galleryTitle = ""
      , gallerySelect = "doc"
      , gallerySlider = 50
      }
    , Cmd.none
    )


defaultTheme : Bool -> Theme
defaultTheme osDark =
    if osDark then
        Dark

    else
        Light



-- MESSAGES


type Msg
    = UrlRequested Browser.UrlRequest
    | UrlChanged Url
    | NavigateTo Position
    | SetHops Int
    | ToggleFacet String
    | KeyPressed { key : String, ctrl : Bool, shift : Bool, typing : Bool }
    | ToggleTheme
    | ToggleHelp
    | ToggleGallery
      -- gallery
    | GalleryInput String
    | GallerySelect String
    | GallerySlider Int
    | GalleryToast
    | GalleryNoop
    | OpenGalleryDemo
    | GalleryConfirmDialog
      -- source
    | PickFile
    | GotFile File
    | GotFileContent String String
    | DragEnter
    | DragLeave
    | GotDropFile File
    | OriginInput String
    | Connect
    | ProbedQuery Bool
    | ProbedSlices (Maybe Api.Overview)
    | GotRemoteGraph ( String, Result String String )
    | GotOverview String (Result Slice.Error Api.Overview)
    | GotCommunityPage SliceTicket (Result Slice.Error Slice.CommunityPage)
    | GotNeighborhood SliceTicket (Result Slice.Error Slice.Neighborhood)
    | LoadNextPage Int
    | RetrySlice Payload.Request
    | TogglePin String
    | SetTuning Tuning.Param Int
    | ToggleTuning Tuning.Flag
    | ResetTuning
    | TuningSettled Int
    | ReloadOverview
    | ConnectionLost
    | Retry
    | Discard
    | Disconnect
      -- groups
    | GroupFormName String
    | GroupFormQuery String
    | GroupFormColor String
    | AddGroup
    | DeleteGroup Int
    | MoveGroupUp Int
    | ToggleGroupHidden Int
    | ToggleGroupIsolated Int
    | GotServerCount Int (Result String Int)
    | GotGroupEval GroupTicket (Result Slice.Error Groups.Evaluation)
    | GotGroupCounts GroupTicket (List String) (Result Slice.Error Groups.Resolution)
    | GotGroupMembers GroupTicket (Result Slice.Error Groups.Resolution)
    | EditGroup Int
    | CancelEditGroup
    | ApiTokenInput String
    | LoadServerGroups
    | GotServerGroups (Result Slice.Error (List Groups.Group))
    | SaveServerGroups
    | GotSaveGroups (Result Slice.Error Int)
    | ExportGroups
    | ImportGroups
    | GotGroupsFile File
    | GotGroupsContent String
      -- editing
    | EditLabelInput String
    | EditKindInput String
    | SubmitRelabel
    | SubmitRetype
    | EdgeTargetInput String
    | EdgeRelationInput String
    | SubmitCreateEdge
    | NewNodeIdInput String
    | NewNodeLabelInput String
    | SubmitCreateNode
    | RequestDeleteNode
    | RequestDeleteEdge String
    | ConfirmDialog
    | CancelDialog
    | AdoptChoice String
    | Tick Time.Posix
    | StorageChanged D.Value
    | DialogTab
    | DialogShiftTab
    | MutateResult EditBase Edit.EditIntent Edit.UndoStack (Result String ())
    | Undo
    | Redo
    | ExportGraph
    | ExportLog
      -- scope
    | ScopeAddCommunity
    | ScopeAddSelection
    | ScopeAddNeighborhood
    | ScopeAddGroup Int
    | ScopeClear
    | ScopeToggleBoundary
    | ScopeTogglePreview
    | OpenExportScope
    | ExportScopeTitle String
    | ExportScopeBake Bool
      -- misc
    | RendererEvent D.Value
    | DismissToast Int
    | NoOp



-- UPDATE


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        NoOp ->
            ( model, Cmd.none )

        UrlRequested req ->
            case req of
                Browser.Internal url ->
                    ( model, Nav.pushUrl model.key (Url.toString url) )

                Browser.External href ->
                    ( model, Nav.load href )

        UrlChanged url ->
            if model.suppressUrlMsg then
                ( { model | suppressUrlMsg = False }, Cmd.none )

            else
                -- External position change (browser Back/Forward, hand-edited
                -- hash): same restore path as deep links.
                case url.fragment |> Maybe.andThen Navi.decodeHash of
                    Just state ->
                        let
                            m2 =
                                syncEditForms
                                    { model | nav = Navi.sanitize (validPosFor model.payload model.graph) state }
                        in
                        withNeededSlices ( m2, renderCmd m2 )

                    Nothing ->
                        ( model, Cmd.none )

        NavigateTo pos ->
            changeNav { pos = pos, tuning = model.nav.tuning } model

        SetHops h ->
            changeNav { pos = model.nav.pos, tuning = withHops h model.nav.tuning } model

        ToggleFacet facet ->
            let
                tuning =
                    model.nav.tuning

                facets =
                    if List.member facet tuning.facets then
                        List.filter ((/=) facet) tuning.facets

                    else
                        facet :: tuning.facets
            in
            changeNav { pos = model.nav.pos, tuning = { tuning | facets = facets } } model

        KeyPressed k ->
            handleKey k model

        ToggleTheme ->
            let
                theme =
                    case model.theme of
                        Light ->
                            Dark

                        Dark ->
                            Light

                m2 =
                    { model | theme = theme }
            in
            ( m2
            , Cmd.batch
                [ persistValue "graphos-studio:theme" (E.string (Tokens.themeToString theme))
                , renderCmd m2
                ]
            )

        ToggleHelp ->
            ( { model | helpOpen = not model.helpOpen }, Cmd.none )

        ToggleGallery ->
            ( { model | galleryOpen = not model.galleryOpen }, Cmd.none )

        GalleryInput s ->
            ( { model | galleryTitle = s }, Cmd.none )

        GallerySelect s ->
            ( { model | gallerySelect = s }, Cmd.none )

        GallerySlider n ->
            ( { model | gallerySlider = n }, Cmd.none )

        GalleryToast ->
            addToast "success" "Gallery toast — this is a live, theme-styled toast." model

        OpenGalleryDemo ->
            armDialog (GalleryDemo { message = "This modal is keyboard-complete: Tab is trapped, Enter confirms, Escape cancels, and focus returns here on close." }) model

        GalleryConfirmDialog ->
            closeDialog model

        GalleryNoop ->
            ( model, Cmd.none )

        -- ── Source: file mode ──────────────────────────────────────────
        PickFile ->
            ( model, File.Select.file [ "application/json" ] GotFile )

        GotFile file ->
            loadFile file model

        DragEnter ->
            ( { model | dropActive = True }, Cmd.none )

        DragLeave ->
            ( { model | dropActive = False }, Cmd.none )

        GotDropFile file ->
            loadFile file { model | dropActive = False }

        GotFileContent name content ->
            graphLoaded (FileMode name) (Graph.fingerprint content) content model

        -- ── Source: connected mode ─────────────────────────────────────
        OriginInput s ->
            ( { model | originInput = s }, Cmd.none )

        Connect ->
            ( { model
                | connecting = True
                , probed = 0
                , overview = Nothing
                , probedOverview = Nothing
                , overviewFetch = Idle
                , carryGroups = False
                , connectingOrigin = Just model.originInput
              }
            , Cmd.batch
                [ Api.probeQuery model.originInput ProbedQuery
                , Api.probeSlices model.originInput ProbedSlices
                ]
            )

        ProbedQuery ok ->
            -- a probe answering after the user disconnected or dropped a file
            -- changes nothing
            if not model.connecting then
                ( model, Cmd.none )

            else
                updateCaps (\c -> { c | query = ok }) model |> afterProbe

        ProbedSlices probe ->
            if not model.connecting then
                ( model, Cmd.none )

            else
                updateCaps (\c -> { c | slices = probe /= Nothing }) { model | probedOverview = probe }
                    |> afterProbe

        GotOverview origin result ->
            if not (Connection.acceptsOverview model.overviewFetch origin) then
                -- answered after a disconnect, a file drop or another connect
                ( model, Cmd.none )

            else
                case result of
                    Ok ov ->
                        overviewLoaded origin ov { model | connecting = False, overviewFetch = Idle }

                    Err err ->
                        addToast "error"
                            ("Overview: " ++ Slice.errorMessage err)
                            { model | connecting = False, overviewFetch = FetchFailed origin }

        ReloadOverview ->
            case Connection.failedOrigin model.overviewFetch of
                Just origin ->
                    ( { model | overviewFetch = Fetching origin }, Api.fetchOverview origin (GotOverview origin) )

                Nothing ->
                    ( model, Cmd.none )

        GotCommunityPage ticket result ->
            gotCommunityPage ticket result model

        GotNeighborhood ticket result ->
            gotNeighborhood ticket result model

        LoadNextPage cid ->
            case Payload.nextPage model.payload cid of
                Just req ->
                    issueRequests [ req ] model

                Nothing ->
                    ( model, Cmd.none )

        RetrySlice req ->
            -- a toast can outlive what it retries: re-issue only a request the
            -- current walk still needs
            if Payload.stillNeeded model.payload req then
                issueRequests [ req ] model

            else
                ( model, Cmd.none )

        SetTuning param v ->
            -- the panel follows the slider at once; the canvas, eviction and
            -- storage follow once the slider rests (trailing edge, 150 ms)
            ( { model | liveTuning = Tuning.set param v model.liveTuning, tuningSeq = model.tuningSeq + 1 }
            , Task.perform (\_ -> TuningSettled (model.tuningSeq + 1)) (Process.sleep 150)
            )

        TuningSettled seq ->
            if seq == model.tuningSeq then
                applyTuning model

            else
                ( model, Cmd.none )

        ToggleTuning flag ->
            applyTuning { model | liveTuning = Tuning.toggle flag model.liveTuning, tuningSeq = model.tuningSeq + 1 }

        ResetTuning ->
            applyTuning { model | liveTuning = Tuning.defaults, tuningSeq = model.tuningSeq + 1 }

        TogglePin nid ->
            let
                pinned =
                    if Set.member nid model.pinned then
                        Set.remove nid model.pinned

                    else
                        Set.insert nid model.pinned
            in
            ( { model | pinned = pinned }, Cmd.none )

        GotRemoteGraph ( origin, Err err ) ->
            addToast "error" err { model | connecting = False }

        GotRemoteGraph ( origin, Ok body ) ->
            if String.length body > Source.sizeThresholdBytes then
                addToast "error"
                    ("graph.json exceeds the studio threshold ("
                        ++ String.fromInt (Source.sizeThresholdBytes // (1024 * 1024))
                        ++ " MB) — this server needs the slice API (progressive-graph-interface)"
                    )
                    { model | connecting = False }

            else
                graphLoaded
                    (Connected { origin = origin, caps = model.caps })
                    (Graph.fingerprint body)
                    body
                    { model | connecting = False }

        ConnectionLost ->
            -- The origin just became unreachable mid-session. Preserve local
            -- work (groups/undo/log/scope/nav); a connection loss is not a data
            -- loss, so a Retry can resume from here (studio-data-sources 2.2).
            case model.source of
                Connected k ->
                    ( { model | source = Disconnected { origin = k.origin }, connecting = False, overviewFetch = Idle, carryGroups = False }
                    , Cmd.none
                    )

                _ ->
                    ( model, Cmd.none )

        Retry ->
            case model.source of
                Disconnected k ->
                    ( { model | connecting = True, probed = 0, connectingOrigin = Just k.origin, overviewFetch = Idle, carryGroups = False }
                    , Cmd.batch
                        [ Api.probeQuery k.origin ProbedQuery
                        , Api.probeSlices k.origin ProbedSlices
                        ]
                    )

                _ ->
                    ( model, Cmd.none )

        Discard ->
            -- Explicit discard from the disconnected state: drop local work.
            case model.source of
                Disconnected _ ->
                    ( { model
                        | source = NoGraph
                        , graph = Graph.empty
                        , identity = Nothing
                        , nav = Navi.initialState
                        , suppressUrlMsg = True
                        , groups = []
                        , stack = Edit.emptyStack
                        , log = []
                        , scope = Scope.empty
                        , overview = Nothing
                        , payload = Embedded
                        , pinned = Set.empty
                        , liveTuning = Tuning.defaults
                        , appliedTuning = Tuning.defaults
                        , connecting = False
                        , overviewFetch = Idle
                        , carryGroups = False
                      }
                    , Nav.replaceUrl model.key (Navi.encodeHash Navi.initialState)
                    )

                _ ->
                    ( model, Cmd.none )

        Disconnect ->
            let
                m2 =
                    { model
                        | source = NoGraph
                        , graph = Graph.empty
                        , identity = Nothing
                        , nav = Navi.initialState
                        , suppressUrlMsg = True
                        , groups = []
                        , stack = Edit.emptyStack
                        , log = []
                        , scope = Scope.empty
                        , overview = Nothing
                        , payload = Embedded
                        , pinned = Set.empty
                        , liveTuning = Tuning.defaults
                        , appliedTuning = Tuning.defaults
                        , connecting = False
                        , overviewFetch = Idle
                        , carryGroups = False
                    }
            in
            ( m2, Nav.replaceUrl m2.key (Navi.encodeHash m2.nav) )

        -- ── Groups ─────────────────────────────────────────────────────
        GroupFormName s ->
            ( { model | groupForm = mapGroupForm (\f -> { f | name = s }) model }, Cmd.none )

        GroupFormQuery s ->
            ( { model | groupForm = mapGroupForm (\f -> { f | query = s }) model }, Cmd.none )

        GroupFormColor s ->
            ( { model | groupForm = mapGroupForm (\f -> { f | color = s }) model }, Cmd.none )

        AddGroup ->
            let
                f =
                    model.groupForm

                candidate =
                    case model.editingGroup of
                        Just i ->
                            mapAt i (\g -> { g | name = f.name, query = f.query, color = f.color }) model.groups

                        Nothing ->
                            model.groups ++ [ Groups.newGroup f.name f.query f.color ]
            in
            if String.trim f.name == "" || String.trim f.query == "" then
                addToast "error" "Group needs a name and a query" model

            else
                case checkGroups model candidate of
                    Err reason ->
                        addToast "error" reason model

                    Ok groups ->
                        groupsChanged groups
                            { model
                                | groupForm = { name = "", query = "", color = f.color }
                                , editingGroup = Nothing
                            }

        EditGroup i ->
            case List.head (List.drop i model.groups) of
                Just g ->
                    ( { model
                        | editingGroup = Just i
                        , groupForm = { name = g.name, query = g.query, color = g.color }
                      }
                    , Cmd.none
                    )

                Nothing ->
                    ( model, Cmd.none )

        CancelEditGroup ->
            ( { model | editingGroup = Nothing, groupForm = { name = "", query = "", color = model.groupForm.color } }
            , Cmd.none
            )

        ApiTokenInput s ->
            ( { model | apiToken = s }, Cmd.none )

        GotGroupEval ticket result ->
            let
                settled =
                    settleGroupRequest ticket (\p -> { p | evaluations = Set.remove ticket.key p.evaluations }) model
            in
            withGroupAnswer ticket result settled <|
                \ev -> ( { settled | groupEval = Dict.insert ticket.key ev settled.groupEval }, Cmd.none )

        GotGroupCounts ticket keys result ->
            let
                settled =
                    settleGroupRequest ticket
                        (\p ->
                            if p.counts == Just keys then
                                { p | counts = Nothing }

                            else
                                p
                        )
                        model
            in
            withGroupAnswer ticket result settled <|
                \res -> ( { settled | groupCounts = Just { keys = keys, resolution = res } }, Cmd.none )

        GotGroupMembers ticket result ->
            let
                settled =
                    settleGroupRequest ticket
                        (\p ->
                            { p
                                | members =
                                    Dict.update ticket.key
                                        (Maybe.andThen
                                            (\n ->
                                                if n <= 1 then
                                                    Nothing

                                                else
                                                    Just (n - 1)
                                            )
                                        )
                                        p.members
                            }
                        )
                        model
            in
            withGroupAnswer ticket result settled <|
                \res ->
                    let
                        members =
                            Dict.foldl
                                (\nid assigned acc ->
                                    if assigned == Just 0 then
                                        Set.insert nid acc

                                    else
                                        acc
                                )
                                (Dict.get ticket.key settled.groupMembers |> Maybe.withDefault Set.empty)
                                res.assignments

                        m2 =
                            { settled | groupMembers = Dict.insert ticket.key members settled.groupMembers }
                    in
                    ( m2, renderCmd m2 )

        LoadServerGroups ->
            case model.serverGroups of
                Just groups ->
                    groupsChanged groups (stopEditing model)

                Nothing ->
                    ( model, Cmd.none )

        GotServerGroups result ->
            case result of
                Ok served ->
                    let
                        ( groups, dropped ) =
                            Groups.keepValid served

                        m2 =
                            droppedNotice dropped { model | serverGroups = Just groups }
                    in
                    if List.isEmpty model.groups && not (List.isEmpty groups) then
                        groupsChanged groups (stopEditing m2)

                    else
                        ( m2, Cmd.none )

                Err _ ->
                    -- a server without a group store (501, or an older server)
                    ( { model | serverGroups = Nothing }, Cmd.none )

        SaveServerGroups ->
            case model.source of
                Connected c ->
                    ( model, Api.saveGroupSet c.origin model.apiToken model.groups GotSaveGroups )

                _ ->
                    ( model, Cmd.none )

        GotSaveGroups result ->
            case result of
                Ok n ->
                    addToast "success"
                        ("Saved " ++ String.fromInt n ++ " groups to the server")
                        { model | serverGroups = Just model.groups }

                Err err ->
                    addToast "error" ("Saving the groups: " ++ Slice.errorMessage err) model

        DeleteGroup i ->
            groupsChanged (removeAt i model.groups) (stopEditing model)

        MoveGroupUp i ->
            groupsChanged (moveUp i model.groups) (stopEditing model)

        ToggleGroupHidden i ->
            groupsChanged (mapAt i (\g -> { g | hidden = not g.hidden }) model.groups) model

        ToggleGroupIsolated i ->
            groupsChanged (mapAt i (\g -> { g | isolated = not g.isolated }) model.groups) model

        GotServerCount i result ->
            case result of
                Ok n ->
                    ( { model | serverCounts = Dict.insert i n model.serverCounts }, Cmd.none )

                Err _ ->
                    ( model, Cmd.none )

        ExportGroups ->
            ( model
            , File.Download.string "groups.json" "application/json" (E.encode 2 (Groups.encodeSetFor model.identity model.groups))
            )

        ImportGroups ->
            ( model, File.Select.file [ "application/json" ] GotGroupsFile )

        GotGroupsFile file ->
            ( model, Task.perform GotGroupsContent (File.toString file) )

        GotGroupsContent content ->
            case
                D.decodeString D.value content
                    |> Result.mapError D.errorToString
                    |> Result.andThen (Groups.decodeSet >> Result.mapError D.errorToString)
            of
                Ok groups ->
                    case checkGroups model groups of
                        Ok valid ->
                            groupsChanged valid (stopEditing model)

                        Err reason ->
                            addToast "error" ("Group set refused: " ++ reason) model

                Err _ ->
                    addToast "error" "Not a group-set JSON document" model

        -- ── Editing ────────────────────────────────────────────────────
        EditLabelInput s ->
            ( { model | editLabel = s }, Cmd.none )

        EditKindInput s ->
            ( { model | editKind = s }, Cmd.none )

        SubmitRelabel ->
            withSelectedNode model
                (\node -> acceptIntent (Edit.Relabel node.id node.label model.editLabel) model)

        SubmitRetype ->
            withSelectedNode model
                (\node ->
                    acceptIntent
                        (Edit.Retype node.id
                            node.kind
                            (if String.trim model.editKind == "" then
                                Nothing

                             else
                                Just model.editKind
                            )
                        )
                        model
                )

        EdgeTargetInput s ->
            ( { model | edgeTarget = s }, Cmd.none )

        EdgeRelationInput s ->
            ( { model | edgeRelation = s }, Cmd.none )

        SubmitCreateEdge ->
            withSelectedNode model
                (\node ->
                    acceptIntent
                        (Edit.CreateEdge
                            { id = "studio:" ++ node.id ++ "->" ++ model.edgeTarget ++ ":" ++ model.edgeRelation
                            , source = node.id
                            , target = model.edgeTarget
                            , relation = model.edgeRelation
                            , weight = Nothing
                            , confidence = Nothing
                            , extra = Nothing
                            }
                        )
                        model
                )

        NewNodeIdInput s ->
            ( { model | newNodeId = s }, Cmd.none )

        NewNodeLabelInput s ->
            ( { model | newNodeLabel = s }, Cmd.none )

        SubmitCreateNode ->
            acceptIntent
                (Edit.CreateNode
                    { id = model.newNodeId
                    , label = model.newNodeLabel
                    , fileType = Graph.DocFile
                    , sourceFile = "studio://manual"
                    , lineStart = Nothing
                    , lineEnd = Nothing
                    , signature = Nothing
                    , communityId = currentCommunity model
                    , kind = Just "Manual"
                    , degree = Nothing
                    , isBridge = Nothing
                    , extra = Nothing
                    }
                )
                model

        RequestDeleteNode ->
            withSelectedNode model
                (\node ->
                    armDialog
                        (ConfirmIntent (Edit.DeleteNode node (Graph.incidentEdges model.graph node.id)))
                        model
                )

        RequestDeleteEdge edgeId ->
            case Dict.get edgeId model.graph.edges of
                Just e ->
                    armDialog (ConfirmIntent (Edit.DeleteEdge e)) model

                Nothing ->
                    ( model, Cmd.none )

        ConfirmDialog ->
            confirmDialog model

        CancelDialog ->
            case model.dialog of
                Just (AdoptState d) ->
                    -- Declining is an answer: remembered for this identity,
                    -- and the source's lineage moves on. If another graph
                    -- was loaded meanwhile, only the decline is recorded:
                    -- the source's lineage now belongs to that load.
                    let
                        ( closed, cmd ) =
                            closeDialog model

                        ( settled, settleCmd ) =
                            if closed.identity == Just d.identity then
                                settleMigration d.source d.identity Persist.Declined closed

                            else
                                storeValue (Persist.declinedKey d.identity) (E.bool True) closed
                    in
                    ( settled, Cmd.batch [ cmd, settleCmd ] )

                _ ->
                    closeDialog model

        Tick now ->
            ( { model | now = Time.posixToMillis now }, Cmd.none )

        StorageChanged value ->
            syncStorage value model

        AdoptChoice identity ->
            case model.dialog of
                Just (AdoptState d) ->
                    ( { model | dialog = Just (AdoptState { d | choice = Just identity }) }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        DialogTab ->
            case model.dialog of
                Just _ ->
                    focusDialogAt model (DF.nextIndex model.focusIndex)

                Nothing ->
                    ( model, Cmd.none )

        DialogShiftTab ->
            case model.dialog of
                Just _ ->
                    focusDialogAt model (DF.prevIndex model.focusIndex)

                Nothing ->
                    ( model, Cmd.none )

        MutateResult editBase intent prevStack result ->
            case result of
                Ok () ->
                    -- The server's graph (and so its hash) moved on through
                    -- the Studio's own edit: the next load of this origin
                    -- carries the stored groups and tuning over (#34).
                    let
                        ( recorded, lineageCmd ) =
                            recordOwnEdit editBase model
                    in
                    -- RestoreNode: node create succeeded; re-create its edges
                    -- now that the endpoint node exists server-side.
                    case ( intent, recorded.source ) of
                        ( Edit.RestoreNode _ edges, Connected c ) ->
                            ( recorded
                            , Cmd.batch
                                (lineageCmd
                                    :: List.map
                                        (\e ->
                                            Api.mutate c.origin
                                                (Edit.toCypher (Edit.CreateEdge e))
                                                (MutateResult editBase (Edit.CreateEdge e) recorded.stack)
                                        )
                                        edges
                                )
                            )

                        _ ->
                            ( recorded, lineageCmd )

                Err serverErr ->
                    -- Optimistic apply → revert: inverse locally, restore the
                    -- pre-action stack (spec: "Server rejection reverts").
                    let
                        m2 =
                            { model
                                | graph = Edit.applyIntent (Edit.inverse intent) model.graph
                                , stack = prevStack
                            }
                    in
                    addToastWithCmd "error" ("Server rejected: " ++ serverErr) m2 (renderCmd m2)

        Undo ->
            case Edit.undo model.stack of
                Nothing ->
                    ( model, Cmd.none )

                Just ( inv, stack2 ) ->
                    applyAndSend inv model.stack { model | stack = stack2 }

        Redo ->
            case Edit.redo model.stack of
                Nothing ->
                    ( model, Cmd.none )

                Just ( intent, stack2 ) ->
                    applyAndSend intent model.stack { model | stack = stack2 }

        ExportGraph ->
            ( model
            , File.Download.string "graph.edited.json"
                "application/json"
                (E.encode 2 (Graph.encodeContract model.graph))
            )

        ExportLog ->
            ( model
            , File.Download.string "edit-log.json"
                "application/json"
                (E.encode 2 (Edit.encodeLog (List.reverse model.log)))
            )

        -- ── Scope ──────────────────────────────────────────────────────
        ScopeAddCommunity ->
            case currentCommunity model of
                Just cid ->
                    scopeChanged (Scope.addCommunity model.graph cid model.scope) model

                Nothing ->
                    addToast "error" "Drill into a community first" model

        ScopeAddSelection ->
            case model.nav.pos of
                Node _ nid ->
                    scopeChanged (Scope.addSelection [ nid ] model.scope) model

                _ ->
                    addToast "error" "Select a node first" model

        ScopeAddNeighborhood ->
            case model.nav.pos of
                Node _ nid ->
                    scopeChanged
                        (Scope.addNeighborhood model.graph nid model.nav.tuning.hops model.scope)
                        model

                _ ->
                    addToast "error" "Select a node first" model

        ScopeAddGroup i ->
            case List.head (List.drop i model.groups) of
                Just g ->
                    scopeChanged (Scope.addGroup model.graph g model.scope) model

                Nothing ->
                    ( model, Cmd.none )

        ScopeClear ->
            scopeChanged Scope.empty { model | scopePreview = False }

        ScopeToggleBoundary ->
            let
                m2 =
                    { model | scopeBoundary = not model.scopeBoundary }
            in
            ( m2, renderIfPreview m2 )

        ScopeTogglePreview ->
            let
                m2 =
                    { model | scopePreview = not model.scopePreview }
            in
            ( m2, renderCmd m2 )

        OpenExportScope ->
            if Scope.isEmpty model.scope then
                addToast "error" "Scope is empty — add a community, group or selection" model

            else
                armDialog (ExportScopeDialog { title = "subgraph", bake = False }) model

        ExportScopeTitle s ->
            ( { model | dialog = mapExportDialog (\f -> { f | title = s }) model.dialog }, Cmd.none )

        ExportScopeBake b ->
            ( { model | dialog = mapExportDialog (\f -> { f | bake = b }) model.dialog }, Cmd.none )

        -- ── Renderer events ────────────────────────────────────────────
        RendererEvent value ->
            handleRendererEvent value model

        DismissToast tid ->
            ( { model | toasts = List.filter (\t -> t.id /= tid) model.toasts }, Cmd.none )



-- UPDATE HELPERS


withHops : Int -> Navi.Tuning -> Navi.Tuning
withHops h tuning =
    { tuning | hops = clamp 1 6 h }


{-| The dispatcher's push/replace split (`viewer-navigation` Decision 2):
position changes push history, tuning changes replace.
-}
changeNav : Navi.ViewState -> Model -> ( Model, Cmd Msg )
changeNav newState model =
    let
        url =
            Navi.encodeHash newState

        historyCmd =
            if Navi.isPositionChange model.nav newState then
                Nav.pushUrl model.key url

            else
                Nav.replaceUrl model.key url

        m2 =
            syncEditForms { model | nav = newState, suppressUrlMsg = True }
    in
    withNeededSlices ( m2, Cmd.batch [ historyCmd, renderCmd m2 ] )


{-| Prefill edit forms from the newly selected node.
-}
syncEditForms : Model -> Model
syncEditForms model =
    case selectedNode model of
        Just node ->
            { model | editLabel = node.label, editKind = Maybe.withDefault "" node.kind }

        Nothing ->
            model


validPos : Graph -> Position -> Bool
validPos graph pos =
    case pos of
        Overview ->
            True

        Community cid ->
            List.any (\a -> a.id == cid) graph.aggregates

        Node cid nid ->
            case Dict.get nid graph.nodes of
                Just n ->
                    n.communityId == Just cid

                Nothing ->
                    False


{-| In remote mode a node is not resident before its slice arrives: a position
is kept when its community exists, and the node is checked once its
neighbourhood answers (404 degrades to the community).
-}
validPosFor : Payload -> Graph -> Position -> Bool
validPosFor payload graph pos =
    case ( payload, pos ) of
        ( Remote _, Node cid nid ) ->
            Dict.member nid graph.nodes || validPos graph (Community cid)

        _ ->
            validPos graph pos


currentCommunity : Model -> Maybe Int
currentCommunity model =
    communityOf model.nav.pos


selectedId : Model -> Maybe String
selectedId model =
    case model.nav.pos of
        Node _ nid ->
            Just nid

        _ ->
            Nothing


selectedNode : Model -> Maybe Graph.Node
selectedNode model =
    case model.nav.pos of
        Node _ nid ->
            Dict.get nid model.graph.nodes

        _ ->
            Nothing


withSelectedNode : Model -> (Graph.Node -> ( Model, Cmd Msg )) -> ( Model, Cmd Msg )
withSelectedNode model fn =
    case selectedNode model of
        Just node ->
            fn node

        Nothing ->
            ( model, Cmd.none )


{-| Both probes have returned; route to the resolved implementation. Slices
capability boots from /api/overview (never the full graph.json); otherwise fall
back to the legacy full-fetch path (`studio-data-sources` 2.2).
-}
afterProbe : Model -> ( Model, Cmd Msg )
afterProbe m =
    let
        m2 =
            { m | probed = m.probed + 1 }
    in
    if m2.probed >= 2 then
        resolveFetch m2

    else
        ( m2, Cmd.none )


{-| The single fetch a resolved connection needs.
-}
resolveFetch : Model -> ( Model, Cmd Msg )
resolveFetch model =
    let
        origin =
            Maybe.withDefault model.originInput model.connectingOrigin
    in
    if model.caps.slices then
        case model.probedOverview of
            Just ov ->
                overviewLoaded origin ov { model | connecting = False, probedOverview = Nothing }

            Nothing ->
                ( { model | connecting = False, overviewFetch = Fetching origin }
                , Api.fetchOverview origin (GotOverview origin)
                )

    else
        ( { model | connecting = False }
        , Api.fetchGraphString origin (\r -> GotRemoteGraph ( origin, r ))
        )


{-| Remote-mode boot (`progressive-graph-viewer`, aggregates-first load): the
overview (aggregates + totals + graph hash) is the whole boot payload; no node
or edge is fetched until a position needs one. A deep link restores its
position and fetches only the addressed community (and node neighbourhood).
-}
overviewLoaded : String -> Api.Overview -> Model -> ( Model, Cmd Msg )
overviewLoaded origin ov model =
    let
        payload =
            Remote (Residency.empty ov.graphHash)

        graph =
            Residency.toGraph ov.aggregates (Residency.empty ov.graphHash)

        navState =
            model.pendingHash
                |> Maybe.andThen Navi.decodeHash
                |> Maybe.map (Navi.sanitize (validPosFor payload graph))
                |> Maybe.withDefault Navi.initialState

        m2 =
            { model
                | source = Connected { origin = origin, caps = model.caps }
                , graph = graph
                , identity = Just ov.graphHash
                , overview = Just ov
                , payload = payload
                , nav = navState
                , pendingHash = Nothing
                , suppressUrlMsg = True
                , serverCounts = Dict.empty
                , groups = groups
                , liveTuning = tuningFor model.carryGroups ov.graphHash model
                , appliedTuning = tuningFor model.carryGroups ov.graphHash model
                , groupEval = Dict.empty
                , groupCounts = Nothing
                , groupMembers = Dict.empty
                , groupPending = Groups.noPending
                , carryGroups = False
                , editingGroup =
                    if model.carryGroups then
                        model.editingGroup

                    else
                        Nothing
                , connecting = False
            }

        -- Group definitions survive a replacement of the same server's graph
        -- (memberships are re-evaluated); a new connection or a new graph
        -- reads its own stored set, never the previous graph's panel. Either
        -- way only groups the server accepts are kept.
        ( groups, dropped ) =
            Groups.keepValid
                (Groups.forLoadedGraph
                    { carryOver = model.carryGroups
                    , current = model.groups
                    , stored = storedGroupsFor ov.graphHash model
                    }
                )

        ( m3, groupCmd ) =
            groupData (droppedNotice dropped m2)

        -- A replacement of the same server's graph carries the panel's groups
        -- and tuning; both are stored under the new hash so a reload finds
        -- them. A new connection reads its own stored state, or migrates the
        -- state of a previous version of this source (#34).
        ( m4, storeCmd ) =
            if model.carryGroups then
                storeValues
                    [ ( Persist.groupsKey ov.graphHash, Groups.encodeSet groups )
                    , ( Persist.tuningKey ov.graphHash, Tuning.encode m3.liveTuning )
                    ]
                    m3
                    |> (\( m, c ) ->
                            let
                                ( recorded, lineageCmd ) =
                                    case lineageSource m.source of
                                        Just source ->
                                            settleMigration source ov.graphHash Persist.Settled m

                                        Nothing ->
                                            ( m, Cmd.none )
                            in
                            ( recorded, Cmd.batch [ c, lineageCmd ] )
                       )

            else
                migrateStoredState ( m3, Cmd.none )
    in
    withNeededSlices
        ( m4
        , Cmd.batch
            [ Nav.replaceUrl m4.key (Navi.encodeHash navState)
            , renderCmd m4
            , storeCmd
            , groupCmd
            , Api.fetchGroupSet origin GotServerGroups
            ]
        )


{-| Say which stored or served groups were left out because the server would
refuse them.
-}
droppedNotice : List String -> Model -> Model
droppedNotice dropped model =
    case dropped of
        [] ->
            model

        _ ->
            pushToast
                { id = model.toastSeq
                , level = "error"
                , message = "Groups left out: " ++ String.join "; " dropped
                , retry = Nothing
                }
                model


{-| After any position change: mark the slices of the position as just viewed
(LRU) and request the ones it needs. Embedded mode needs nothing.
-}
withNeededSlices : ( Model, Cmd Msg ) -> ( Model, Cmd Msg )
withNeededSlices ( model, cmd ) =
    let
        touched =
            { model | payload = Payload.mapStore (touchPosition model.nav.pos) model.payload }

        ( m2, fetchCmd ) =
            issueRequests (Payload.requestsFor touched.payload touched.nav.pos) touched
    in
    ( m2, Cmd.batch [ cmd, fetchCmd ] )


touchPosition : Position -> Residency.Store -> Residency.Store
touchPosition pos store =
    case pos of
        Overview ->
            store

        Community cid ->
            Residency.touch (Residency.CommunitySlice cid) store

        Node cid nid ->
            store
                |> Residency.touch (Residency.CommunitySlice cid)
                |> Residency.touch (Residency.NeighborhoodSlice nid)


{-| Send slice requests, each tagged with the graph hash it is issued under,
and mark them in flight so a position never requests a slice twice.
-}
issueRequests : List Payload.Request -> Model -> ( Model, Cmd Msg )
issueRequests requests model =
    case ( model.source, model.payload ) of
        ( Connected c, Remote store ) ->
            let
                marked =
                    List.foldl (Payload.requestKey >> Residency.markInFlight) store requests

                send req =
                    let
                        ticket =
                            { origin = c.origin
                            , issuedFor = store.hash
                            , token = Residency.requestToken (Payload.requestKey req) marked |> Maybe.withDefault 0
                            , request = req
                            }
                    in
                    case req of
                        Payload.FetchCommunity r ->
                            Api.fetchCommunityPage c.origin
                                { community = r.community, size = pageSize model, cursor = r.cursor }
                                (GotCommunityPage ticket)

                        Payload.FetchNeighborhood nid ->
                            Api.fetchNeighborhood c.origin
                                { node = nid, depth = 1, limit = Payload.defaultNeighborhoodLimit }
                                (GotNeighborhood ticket)
            in
            ( { model | payload = Remote marked }, Cmd.batch (List.map send requests) )

        _ ->
            ( model, Cmd.none )


{-| The community page size the next request asks for (the tuning panel's;
the server clamps it to its cap and says so).
-}
pageSize : Model -> Int
pageSize model =
    model.liveTuning.pageSize


{-| The resident-node budget eviction keeps to.
-}
residentBudget : Model -> Int
residentBudget model =
    model.liveTuning.residentBudget


{-| Bring the canvas, the resident slices and storage to the panel's tuning
(`Tuning.effects` of the last applied one):

  - physics and visual parameters: options and an in-place restyle (`tune`),
    re-stabilising when a physics parameter moved;
  - page size: nothing now, the next request uses it;
  - resident budget: eviction runs at once when it is lowered;
  - render cap: a render, since it changes which nodes are drawn.

-}
applyTuning : Model -> ( Model, Cmd Msg )
applyTuning model =
    let
        tuning =
            model.liveTuning

        fx =
            Tuning.effects model.appliedTuning tuning

        applied =
            { model | appliedTuning = tuning }

        m2 =
            case ( fx.evictTo, applied.payload ) of
                ( Just _, Remote store ) ->
                    admit store applied

                _ ->
                    applied

        redraw =
            fx.redraw || Graph.nodeCount m2.graph /= Graph.nodeCount model.graph

        ( m3, persistCmd ) =
            case model.identity of
                Just identity ->
                    storeValue (Persist.tuningKey identity) (Tuning.encode tuning) m2

                Nothing ->
                    ( m2, Cmd.none )
    in
    ( m3
    , Cmd.batch
        [ persistCmd
        , if redraw then
            renderCmd m3

          else
            tuneCmd fx m3
        ]
    )


{-| The tuning of a graph, read before its first render (`Tuning.forLoadedGraph`):
carried over only when the same server's graph was replaced, otherwise the
one stored for that graph, or the defaults.
-}
tuningFor : Bool -> String -> Model -> Tuning.Tuning
tuningFor carryOver identity model =
    Tuning.forLoadedGraph
        { carryOver = carryOver
        , current = model.liveTuning
        , stored =
            Dict.get (Persist.tuningKey identity) model.stored
                |> Maybe.andThen (D.decodeValue Tuning.decoder >> Result.toMaybe)
        }


{-| The live path: network options plus the current nodes restyled in place
(same ids, `DataSet.update`), never a clear or a re-mount.
-}
tuneCmd : Tuning.Effects -> Model -> Cmd Msg
tuneCmd fx model =
    if Dict.isEmpty model.graph.nodes && List.isEmpty model.graph.aggregates then
        Cmd.none

    else
        toRenderer
            (E.object
                [ ( "tag", E.string "tune" )
                , ( "options", Tuning.networkOptions model.liveTuning )
                , ( "livePhysics", E.bool model.liveTuning.livePhysics )
                , ( "restabilize", E.bool fx.restabilize )
                , ( "freeze", E.bool fx.freeze )
                , ( "nodes", E.list identity (renderNodes model) )
                ]
            )


{-| What eviction must keep: the current community and the selected node's
neighbourhood (whole slices), the selection and the pinned nodes.
-}
protection : Model -> Residency.Protection
protection model =
    case model.nav.pos of
        Overview ->
            { keys = [], nodes = model.pinned }

        Community cid ->
            { keys = [ Residency.CommunitySlice cid ], nodes = model.pinned }

        Node cid nid ->
            { keys = [ Residency.CommunitySlice cid, Residency.NeighborhoodSlice nid ]
            , nodes = Set.insert nid model.pinned
            }


{-| Take a store that just received a slice: keep it within the budget and
re-project the resident graph.
-}
admit : Residency.Store -> Model -> Model
admit store model =
    let
        ( trimmed, _ ) =
            Residency.enforceBudget (residentBudget model) (protection model) store
    in
    refreshGraph { model | payload = Remote trimmed }


{-| An answer is merged only when it was issued under the current graph hash
and carries it; an answer from before a cache drop is ignored, and a new hash
in an answer drops the caches.
-}
gotCommunityPage : SliceTicket -> Result Slice.Error Slice.CommunityPage -> Model -> ( Model, Cmd Msg )
gotCommunityPage ticket result model =
    withCurrentStore ticket model <|
        \store ->
            case result of
                Ok page ->
                    case Payload.answerFate store { issuedFor = ticket.issuedFor, answerHash = page.graphHash } of
                        Payload.Merge ->
                            case Residency.addCommunityPageFor (requestedCursor ticket.request) page store of
                                ( stalled, Residency.Stalled ) ->
                                    let
                                        stopped =
                                            admit stalled model
                                    in
                                    addToastWithCmd "error"
                                        (describeRequest ticket.request
                                            ++ ": paging stopped, the server answered the cursor without advancing it"
                                        )
                                        stopped
                                        (renderCmd stopped)

                                ( added, Residency.Merged ) ->
                                    let
                                        merged =
                                            admit added model

                                        ( m2, memberCmd ) =
                                            groupMemberRequests (List.map .id page.nodes) model.groups merged
                                    in
                                    withNeededSlices ( m2, Cmd.batch [ renderCmd m2, memberCmd ] )

                                ( cleared, Residency.Refused ) ->
                                    -- Nothing was merged: no member lookups and
                                    -- no redraw. Only the in-flight mark went,
                                    -- so a walk the position still needs (an
                                    -- evicted one) can restart.
                                    withNeededSlices ( admit cleared model, Cmd.none )

                        Payload.Replaced ->
                            graphChanged ticket.origin model

                        Payload.Ignore ->
                            ( model, Cmd.none )

                Err err ->
                    sliceFailed ticket err store model


{-| The cursor a community request was sent with (`Nothing` for a first page).
-}
requestedCursor : Payload.Request -> Maybe String
requestedCursor req =
    case req of
        Payload.FetchCommunity r ->
            r.cursor

        Payload.FetchNeighborhood _ ->
            Nothing


gotNeighborhood : SliceTicket -> Result Slice.Error Slice.Neighborhood -> Model -> ( Model, Cmd Msg )
gotNeighborhood ticket result model =
    withCurrentStore ticket model <|
        \store ->
            case result of
                Ok slice ->
                    case Payload.answerFate store { issuedFor = ticket.issuedFor, answerHash = slice.graphHash } of
                        Payload.Merge ->
                            let
                                merged =
                                    admit (Residency.addNeighborhood slice store) model
                                        |> syncEditForms

                                ( m2, memberCmd ) =
                                    groupMemberRequests (List.map .id slice.nodes) model.groups merged
                            in
                            ( m2, Cmd.batch [ renderCmd m2, memberCmd ] )

                        Payload.Replaced ->
                            graphChanged ticket.origin model

                        Payload.Ignore ->
                            ( model, Cmd.none )

                Err err ->
                    sliceFailed ticket err store model


withCurrentStore : SliceTicket -> Model -> (Residency.Store -> ( Model, Cmd Msg )) -> ( Model, Cmd Msg )
withCurrentStore ticket model fn =
    case model.payload of
        Remote store ->
            if ticket.issuedFor == store.hash && Residency.isCurrentRequest (Payload.requestKey ticket.request) ticket.token store then
                fn store

            else
                ( model, Cmd.none )

        Embedded ->
            ( model, Cmd.none )


{-| A failed slice request. A stale cursor (409) means the graph was replaced;
an unknown id (404) degrades the position; anything else is reported.
-}
sliceFailed : SliceTicket -> Slice.Error -> Residency.Store -> Model -> ( Model, Cmd Msg )
sliceFailed ticket err store model =
    let
        cleared =
            { model | payload = Remote (Residency.clearInFlight (Payload.requestKey ticket.request) store) }
    in
    case err of
        Slice.StaleCursor _ ->
            graphChanged ticket.origin model

        Slice.NotFound message ->
            let
                fallback =
                    case ( ticket.request, cleared.nav.pos ) of
                        ( Payload.FetchNeighborhood nid, Node cid current ) ->
                            if nid == current then
                                Just (Community cid)

                            else
                                Nothing

                        ( Payload.FetchCommunity r, pos ) ->
                            if communityOf pos == Just r.community then
                                Just Overview

                            else
                                Nothing

                        _ ->
                            Nothing
            in
            case fallback of
                Just pos ->
                    let
                        ( m2, cmd ) =
                            changeNav { pos = pos, tuning = cleared.nav.tuning } cleared
                    in
                    addToastWithCmd "error" message m2 cmd

                Nothing ->
                    addToast "error" message cleared

        _ ->
            addToastWithRetry ticket.request
                (describeRequest ticket.request ++ ": " ++ Slice.errorMessage err)
                cleared


describeRequest : Payload.Request -> String
describeRequest req =
    case req of
        Payload.FetchCommunity r ->
            "Community " ++ String.fromInt r.community

        Payload.FetchNeighborhood nid ->
            "Neighbourhood of " ++ nid


{-| The server's graph was replaced (a different `graph_hash`, or 409 on a
cursor): drop every resident slice, keep the position, reload the aggregates
and say so. Stale data never renders silently.
-}
graphChanged : String -> Model -> ( Model, Cmd Msg )
graphChanged origin model =
    let
        graph =
            model.graph

        m2 =
            { model
                | payload = Remote (Residency.empty "")
                , graph = { graph | nodes = Dict.empty, edges = Dict.empty }
                , groupEval = Dict.empty
                , groupCounts = Nothing
                , groupMembers = Dict.empty
                , pendingHash = Just (Navi.encodeHash model.nav)
                , overviewFetch = Fetching origin
                , carryGroups = True
                , groupPending = Groups.noPending
                , toasts = List.filter (\t -> t.retry == Nothing) model.toasts
            }
    in
    addToastWithCmd "info"
        "The graph changed on the server: resident slices were dropped and the overview reloaded."
        m2
        (Cmd.batch [ Api.fetchOverview origin (GotOverview origin), renderCmd m2 ])


{-| Re-project the resident graph after the store changed.
-}
refreshGraph : Model -> Model
refreshGraph model =
    case model.payload of
        Remote store ->
            { model | graph = Residency.toGraph model.graph.aggregates store }

        Embedded ->
            model


communityOf : Position -> Maybe Int
communityOf pos =
    case pos of
        Community cid ->
            Just cid

        Node cid _ ->
            Just cid

        Overview ->
            Nothing


updateCaps : (Api.Capabilities -> Api.Capabilities) -> Model -> Model
updateCaps fn model =
    let
        c =
            fn model.caps
    in
    case model.source of
        Connected k ->
            { model | caps = c, source = Connected { k | caps = c } }

        _ ->
            { model | caps = c }


mapGroupForm :
    ({ name : String, query : String, color : String } -> { name : String, query : String, color : String })
    -> Model
    -> { name : String, query : String, color : String }
mapGroupForm fn model =
    fn model.groupForm


loadFile : File -> Model -> ( Model, Cmd Msg )
loadFile file model =
    if File.size file > Source.sizeThresholdBytes then
        addToast "error"
            ("File exceeds the studio threshold ("
                ++ String.fromInt (Source.sizeThresholdBytes // (1024 * 1024))
                ++ " MB) — use connected mode against graphos serve instead"
            )
            model

    else
        ( model, Task.perform (GotFileContent (File.name file)) (File.toString file) )


{-| Shared load path (`studio-data-sources`): identity, per-graph persisted
state, deep-link restore with the stale check, replay offer.
-}
graphLoaded : Source -> String -> String -> Model -> ( Model, Cmd Msg )
graphLoaded source identity content model =
    case D.decodeString Graph.decoder content of
        Err err ->
            addToast "error" ("Not a graph.json: " ++ shortDecodeError err) model

        Ok graph ->
            let
                storedGroups =
                    Dict.get (Persist.groupsKey identity) model.stored
                        |> Maybe.andThen (Groups.decodeSet >> Result.toMaybe)
                        |> Maybe.withDefault []

                storedLog =
                    Dict.get (Persist.editlogKey identity) model.stored
                        |> Maybe.andThen (Edit.decodeLog >> Result.toMaybe)
                        |> Maybe.withDefault []

                navState =
                    model.pendingHash
                        |> Maybe.andThen Navi.decodeHash
                        |> Maybe.map (Navi.sanitize (validPos graph))
                        |> Maybe.withDefault Navi.initialState

                offerReplay =
                    case source of
                        FileMode _ ->
                            not (List.isEmpty storedLog)

                        _ ->
                            False

                m2 =
                    syncEditForms
                        { model
                            | source = source
                            , graph = graph
                            , identity = Just identity
                            , nav = navState
                            , pendingHash = Nothing
                            , suppressUrlMsg = True
                            , groups = storedGroups
                            , serverCounts = Dict.empty
                            , stack = Edit.emptyStack
                            , log = []
                            , scope = Scope.empty
                            , overview = Nothing
                            , payload = Embedded
                            , liveTuning = tuningFor False identity model
                            , appliedTuning = tuningFor False identity model
                            , connecting = False
                            , overviewFetch = Idle
                            , carryGroups = False
                            , dialog = Nothing
                        }

                -- A replay offer means state is stored for this identity, so the
                -- migration settles at once (the lineage is still recorded).
                ( armed, openCmd ) =
                    if offerReplay then
                        migrateStoredState (armDialog (OfferReplay storedLog) m2)

                    else
                        migrateStoredState ( m2, Cmd.none )
            in
            ( armed
            , Cmd.batch
                [ Nav.replaceUrl armed.key (Navi.encodeHash navState)
                , renderCmd armed
                , serverCountCmds armed
                , openCmd
                ]
            )



-- ── Dialog focus glue (see ports above) ────────────────────────────────────
-- The generic, unit-tested stop list: dialog container, then cancel, then
-- confirm. Every studio dialog shares it (`Studio.DialogFocus.tabStops`), so
-- the pure nextIndex/prevIndex arithmetic (mod count) stays aligned with the
-- selectors the browser glue actually moves focus to.


armDialog : Dialog -> Model -> ( Model, Cmd Msg )
armDialog newDialog model =
    ( { model | dialog = Just newDialog, dialogStops = DF.tabStops, focusIndex = 0 }
    , openDialog { stops = DF.tabStops, index = 0 }
    )



-- Move the trap to a computed stop index; the browser glue performs the focus.


focusDialogAt : Model -> Int -> ( Model, Cmd Msg )
focusDialogAt model i =
    case List.head (List.drop i model.dialogStops) of
        Just sel ->
            ( { model | focusIndex = i }, moveFocus sel )

        Nothing ->
            ( { model | focusIndex = i }, Cmd.none )



-- Clear the dialog and hand focus back to the control that opened it.


closeDialog : Model -> ( Model, Cmd Msg )
closeDialog model =
    ( { model | dialog = Nothing, focusIndex = 0 }, restoreFocus E.null )


confirmDialog : Model -> ( Model, Cmd Msg )
confirmDialog model =
    case model.dialog of
        Just (ConfirmIntent intent) ->
            let
                ( closed, cmd ) =
                    closeDialog model

                ( applied, cmd2 ) =
                    acceptIntent intent closed
            in
            ( applied, Cmd.batch [ cmd, cmd2 ] )

        Just (OfferReplay log) ->
            let
                ( closed, cmd ) =
                    closeDialog model

                m2 =
                    { closed
                        | graph = List.foldl Edit.applyIntent closed.graph log
                        , log = List.reverse log
                    }
            in
            ( m2, Cmd.batch [ cmd, renderCmd m2 ] )

        Just (ExportScopeDialog form) ->
            let
                ( closed, cmd ) =
                    closeDialog model
            in
            ( closed
            , Cmd.batch
                [ cmd
                , File.Download.string
                    (slugify form.title ++ ".json")
                    "application/json"
                    (E.encode 2
                        (Scope.encodeCanonical
                            { title = form.title, boundary = model.scopeBoundary, bakeGroups = form.bake }
                            model.graph
                            model.groups
                            model.scope
                        )
                    )
                ]
            )

        Just (GalleryDemo _) ->
            closeDialog model

        Just (AdoptState d) ->
            case d.choice of
                Nothing ->
                    -- Nothing chosen yet (no candidate has a known time to
                    -- default to): the dialog stays.
                    ( model, Cmd.none )

                Just choice ->
                    let
                        ( closed, cmd ) =
                            closeDialog model
                    in
                    if closed.identity /= Just d.identity then
                        ( closed, cmd )

                    else if Persist.hasState d.identity closed.stored then
                        -- State arrived while the dialog was open (a server
                        -- set loaded, another tab): it is kept, not replaced.
                        let
                            ( settled, settleCmd ) =
                                settleMigration d.source d.identity Persist.Settled closed

                            ( told, toastCmd ) =
                                addToast "info" "This graph has stored state now; nothing was adopted." settled
                        in
                        ( told, Cmd.batch [ cmd, settleCmd, toastCmd ] )

                    else
                        let
                            ( adopted, adoptCmd ) =
                                settleMigration d.source d.identity (Persist.Adopted choice) closed
                        in
                        ( adopted, Cmd.batch [ cmd, adoptCmd ] )

        Nothing ->
            ( model, Cmd.none )


{-| Accept an edit: validate, apply optimistically, log (file mode), send the
mutation (connected mode).
-}
acceptIntent : Edit.EditIntent -> Model -> ( Model, Cmd Msg )
acceptIntent intent model =
    case Edit.validate model.graph intent of
        Err reason ->
            addToast "error" reason model

        Ok _ ->
            applyAndSend intent
                model.stack
                { model | stack = Edit.pushDone intent model.stack }


{-| Optimistic local apply + connected-mode mutation carrying the pre-action
stack snapshot for revert. File mode appends to the persisted log instead.
-}
applyAndSend : Edit.EditIntent -> Edit.UndoStack -> Model -> ( Model, Cmd Msg )
applyAndSend intent prevStack model =
    let
        m2 =
            syncEditForms { model | graph = Edit.applyIntent intent model.graph }
    in
    case m2.source of
        Connected c ->
            ( m2
            , Cmd.batch
                [ renderCmd m2
                , Api.mutate c.origin
                    (Edit.toCypher intent)
                    (MutateResult { source = lineageSource m2.source, base = m2.identity } intent prevStack)
                ]
            )

        FileMode _ ->
            -- Offline edits (file mode): apply locally and keep the persisted
            -- edit log.
            let
                m3 =
                    { m2 | log = intent :: m2.log }

                ( m4, logCmd ) =
                    persistLog m3
            in
            ( m4, Cmd.batch [ renderCmd m4, logCmd ] )

        Disconnected _ ->
            -- Connected mode after a connection loss: apply locally and keep
            -- the edit log so a Retry can carry them across once the origin is
            -- back.
            let
                m3 =
                    { m2 | log = intent :: m2.log }

                ( m4, logCmd ) =
                    persistLog m3
            in
            ( m4, Cmd.batch [ renderCmd m4, logCmd ] )

        NoGraph ->
            ( model, Cmd.none )


persistValue : String -> E.Value -> Cmd Msg
persistValue key value =
    persist (E.object [ ( "key", E.string key ), ( "value", value ) ])


persistLog : Model -> ( Model, Cmd Msg )
persistLog model =
    case model.identity of
        Just identity ->
            storeValue (Persist.editlogKey identity)
                (Edit.encodeLog (List.reverse model.log))
                model

        Nothing ->
            ( model, Cmd.none )


{-| Persist a value and keep the session's view of storage (`model.stored`,
read at start-up) in step, so a later load in the same session reads it.
-}
storeValue : String -> E.Value -> Model -> ( Model, Cmd Msg )
storeValue k value model =
    ( { model | stored = Dict.insert k value model.stored }, persistValue k value )


storeValues : List ( String, E.Value ) -> Model -> ( Model, Cmd Msg )
storeValues entries model =
    List.foldl
        (\( k, v ) ( m, cmds ) ->
            let
                ( m2, c ) =
                    storeValue k v m
            in
            ( m2, c :: cmds )
        )
        ( model, [] )
        entries
        |> Tuple.mapSecond Cmd.batch


{-| The lineage source of a loaded graph: its server origin, or the dropped
file's name (`Persist.Lineage`).
-}
lineageSource : Source -> Maybe String
lineageSource source =
    case source of
        Connected c ->
            Just ("origin:" ++ c.origin)

        Disconnected d ->
            Just ("origin:" ++ d.origin)

        FileMode name ->
            Just ("file:" ++ name)

        NoGraph ->
            Nothing


{-| Record a successful edit of the Studio's own against the version it was
made on (`Persist.ownEditWrites`), on the lineage of the source the edit was
sent to, even if the Studio has since moved to another source (it is that
source's key); never for a version that source has moved past.
-}
recordOwnEdit : EditBase -> Model -> ( Model, Cmd Msg )
recordOwnEdit editBase model =
    case ( editBase.source, editBase.base ) of
        ( Just source, Just base ) ->
            storeValues
                (Persist.ownEditWrites { source = source, base = base } model.stored)
                model

        _ ->
            ( model, Cmd.none )


{-| After a load (`studio-query-groups`, #34): when nothing is stored for the
loaded identity, carry the state of the source's previous version (left by the
Studio's own edit) or offer to adopt one. The lineage is recorded once the
decision is settled: at once, or when the offer is answered. An offer that
cannot be shown now is made again at the next load.
-}
migrateStoredState : ( Model, Cmd Msg ) -> ( Model, Cmd Msg )
migrateStoredState ( model, cmd ) =
    case ( lineageSource model.source, model.identity ) of
        ( Just source, Just identity ) ->
            let
                ( migrated, migrateCmd ) =
                    case Persist.migrationFor source identity model.stored of
                        Persist.NoMigration ->
                            settleMigration source identity Persist.Settled model

                        Persist.Carry from ->
                            let
                                ( carried, carryCmd ) =
                                    settleMigration source identity (Persist.Adopted from) model

                                ( told, toastCmd ) =
                                    addToast "info"
                                        ("Groups and tuning carried over from the previous version of this graph ("
                                            ++ String.left 12 from
                                            ++ "), changed by your edit."
                                        )
                                        carried
                            in
                            ( told, Cmd.batch [ carryCmd, toastCmd ] )

                        Persist.Offer ids ->
                            case Persist.candidates model.stored ids of
                                [] ->
                                    settleMigration source identity Persist.Settled model

                                (first :: _) as described ->
                                    if model.dialog == Nothing then
                                        armDialog
                                            (AdoptState
                                                { source = source
                                                , identity = identity
                                                , candidates = described
                                                , choice = Maybe.map (\_ -> first.identity) first.seen
                                                }
                                            )
                                            model

                                    else
                                        ( model, Cmd.none )
            in
            ( migrated, Cmd.batch [ cmd, migrateCmd ] )

        _ ->
            ( model, cmd )


{-| Write what settles the load (`Persist.settle`): carried entries, the
declined mark, the lineage, the one-time marker. When state was carried, show
it: the groups as a load would (validated in remote mode), the tuning through
the live pipeline.
-}
settleMigration : String -> String -> Persist.Settlement -> Model -> ( Model, Cmd Msg )
settleMigration source identity settlement model =
    let
        writes =
            Persist.settle { source = source, identity = identity, now = model.now } settlement model.stored

        carried =
            List.any (\( k, _ ) -> k == Persist.groupsKey identity || k == Persist.tuningKey identity) writes

        ( stored, storeCmd ) =
            storeValues writes model
    in
    if carried && stored.identity == Just identity then
        let
            ( tuned, tunedCmd ) =
                case
                    Dict.get (Persist.tuningKey identity) stored.stored
                        |> Maybe.andThen (D.decodeValue Tuning.decoder >> Result.toMaybe)
                of
                    Just tuning ->
                        applyTuning { stored | liveTuning = tuning }

                    Nothing ->
                        ( stored, Cmd.none )

            remote =
                Payload.isRemote tuned.payload

            ( groups, dropped ) =
                if remote then
                    Groups.keepValid (storedGroupsFor identity tuned)

                else
                    ( storedGroupsFor identity tuned, [] )

            ( shown, groupCmd ) =
                groupsChanged groups (droppedNotice dropped tuned)
        in
        ( shown, Cmd.batch [ storeCmd, tunedCmd, groupCmd ] )

    else
        ( stored, storeCmd )


{-| Another tab wrote or removed a key (the `storage` event), or a write of
this tab failed and the port reports what storage really holds: the session's
view follows, so a later decision never overwrites state it has not seen.
-}
syncStorage : D.Value -> Model -> ( Model, Cmd Msg )
syncStorage value model =
    let
        decoder =
            D.map3 (\k v failed -> { key = k, value = v, failed = failed })
                (D.field "key" D.string)
                (D.field "value" (D.nullable D.value))
                (D.oneOf [ D.field "failed" D.bool, D.succeed False ])
    in
    case D.decodeValue decoder value of
        Ok change ->
            let
                updated =
                    { model
                        | stored =
                            case change.value of
                                Just v ->
                                    Dict.insert change.key v model.stored

                                Nothing ->
                                    Dict.remove change.key model.stored
                    }

                message =
                    "Could not store " ++ change.key ++ " (storage full or unavailable)."
            in
            if change.failed && not (List.any (\t -> t.message == message) model.toasts) then
                -- One toast per key while it is shown: a slider dragged
                -- with storage full does not stack them.
                addToast "error" message updated

            else
                ( updated, Cmd.none )

        Err _ ->
            ( model, Cmd.none )


describeCandidate : Persist.Candidate -> String
describeCandidate c =
    let
        count =
            List.length c.groupNames

        names =
            case c.groupNames of
                [] ->
                    ""

                _ ->
                    ": "
                        ++ String.join ", " (List.take 4 c.groupNames)
                        ++ (if count > 4 then
                                ", …"

                            else
                                ""
                           )
    in
    String.fromInt count
        ++ (if count == 1 then
                " group"

            else
                " groups"
           )
        ++ names
        ++ (if c.tuning then
                " · tuning"

            else
                ""
           )
        ++ (case c.seen of
                Just ms ->
                    " · last loaded " ++ formatTime ms

                Nothing ->
                    " · stored before versions were tracked"
           )
        ++ " · "
        ++ String.left 16 c.identity


{-| `YYYY-MM-DD HH:MM` UTC.
-}
formatTime : Int -> String
formatTime ms =
    let
        t =
            Time.millisToPosix ms

        pad n =
            String.padLeft 2 '0' (String.fromInt n)

        month =
            case Time.toMonth Time.utc t of
                Time.Jan ->
                    1

                Time.Feb ->
                    2

                Time.Mar ->
                    3

                Time.Apr ->
                    4

                Time.May ->
                    5

                Time.Jun ->
                    6

                Time.Jul ->
                    7

                Time.Aug ->
                    8

                Time.Sep ->
                    9

                Time.Oct ->
                    10

                Time.Nov ->
                    11

                Time.Dec ->
                    12
    in
    String.fromInt (Time.toYear Time.utc t)
        ++ "-"
        ++ pad month
        ++ "-"
        ++ pad (Time.toDay Time.utc t)
        ++ " "
        ++ pad (Time.toHour Time.utc t)
        ++ ":"
        ++ pad (Time.toMinute Time.utc t)
        ++ " UTC"


groupsChanged : List Groups.Group -> Model -> ( Model, Cmd Msg )
groupsChanged groups model =
    let
        ( m2, persistCmd ) =
            case model.identity of
                Just identity ->
                    storeValue (Persist.groupsKey identity) (Groups.encodeSet groups) { model | groups = groups, serverCounts = Dict.empty }

                Nothing ->
                    ( { model | groups = groups, serverCounts = Dict.empty }, Cmd.none )

        ( m3, groupCmd ) =
            groupData m2
    in
    ( m3, Cmd.batch [ persistCmd, renderCmd m3, serverCountCmds m3, groupCmd ] )


{-| Leave the edit form: the group it edits is addressed by its index, which a
delete, a move, an import or a load changes.
-}
stopEditing : Model -> Model
stopEditing model =
    case model.editingGroup of
        Just _ ->
            { model | editingGroup = Nothing, groupForm = { name = "", query = "", color = model.groupForm.color } }

        Nothing ->
            model


{-| In remote mode a group set must be one the server accepts (it validates
resolve and save requests the same way); other modes keep the local rules.
-}
checkGroups : Model -> List Groups.Group -> Result String (List Groups.Group)
checkGroups model groups =
    if Payload.isRemote model.payload then
        Groups.validate groups

    else if Set.size (Set.fromList (List.map .name groups)) /= List.length groups then
        Err "group names must be unique"

    else
        Ok groups


storedGroupsFor : String -> Model -> List Groups.Group
storedGroupsFor identity model =
    Dict.get (Persist.groupsKey identity) model.stored
        |> Maybe.andThen (Groups.decodeSet >> Result.toMaybe)
        |> Maybe.withDefault []


{-| The server-side group data a remote panel needs and neither holds nor
waits for (`Groups.plan`): each new group's whole-graph total and
per-community counts (evaluate, cached by membership key), its resident
members, and the effective counts of the ordered set (resolve, at most 16
groups). Hiding, isolating or recolouring sends nothing; a reorder sends the
counts only.
-}
groupData : Model -> ( Model, Cmd Msg )
groupData model =
    case ( model.source, model.payload ) of
        ( Connected c, Remote store ) ->
            if store.hash == "" then
                ( model, Cmd.none )

            else
                let
                    p =
                        Groups.plan
                            { groups = model.groups
                            , evaluated = Set.fromList (Dict.keys model.groupEval)
                            , membersKnown = Set.fromList (Dict.keys model.groupMembers)
                            , countsFor = Maybe.map .keys model.groupCounts
                            , pending = model.groupPending
                            }

                    ticket g =
                        { issuedFor = store.hash, key = Groups.memberKey g }

                    evals =
                        List.map (\g -> Api.evaluateGroup c.origin g (GotGroupEval (ticket g))) p.evaluate

                    pending =
                        model.groupPending

                    ( counts, countsPending ) =
                        case p.counts of
                            Just counted ->
                                let
                                    keys =
                                        List.map Groups.memberKey counted
                                in
                                ( Api.resolveGroups c.origin counted [] (GotGroupCounts { issuedFor = store.hash, key = "" } keys)
                                , Just keys
                                )

                            Nothing ->
                                ( Cmd.none, pending.counts )

                    ( m2, memberCmd ) =
                        groupMemberRequests (Dict.keys (Residency.residentNodes store))
                            p.members
                            { model
                                | groupPending =
                                    { pending
                                        | evaluations = List.foldl (Groups.memberKey >> Set.insert) pending.evaluations p.evaluate
                                        , counts = countsPending
                                    }
                            }
                in
                ( m2, Cmd.batch (counts :: memberCmd :: evals) )

        _ ->
            ( model, Cmd.none )


{-| Ask the server which of `nodeIds` belong to each of `groups`, one group per
request (so every group's membership is known, not only its winning share)
and at most 5,000 ids per request (the server's cap). Each chunk is counted
as pending until it answers.
-}
groupMemberRequests : List String -> List Groups.Group -> Model -> ( Model, Cmd Msg )
groupMemberRequests nodeIds groups model =
    case ( model.source, model.payload ) of
        ( Connected c, Remote store ) ->
            if List.isEmpty nodeIds || List.isEmpty groups || store.hash == "" then
                ( model, Cmd.none )

            else
                let
                    chunks =
                        chunksOf 5000 nodeIds

                    distinct =
                        dedupeBy Groups.memberKey groups

                    pending =
                        model.groupPending

                    members =
                        List.foldl
                            (\g acc ->
                                Dict.update (Groups.memberKey g)
                                    (\n -> Just (Maybe.withDefault 0 n + List.length chunks))
                                    acc
                            )
                            pending.members
                            distinct
                in
                ( { model | groupPending = { pending | members = members } }
                , Cmd.batch
                    (List.concatMap
                        (\g ->
                            List.map
                                (\chunk ->
                                    Api.resolveGroups c.origin
                                        [ g ]
                                        chunk
                                        (GotGroupMembers { issuedFor = store.hash, key = Groups.memberKey g })
                                )
                                chunks
                        )
                        distinct
                    )
                )

        _ ->
            ( model, Cmd.none )


{-| An answer to a group request issued under the current hash is no longer
pending, whatever it says.
-}
settleGroupRequest : GroupTicket -> (Groups.Pending -> Groups.Pending) -> Model -> Model
settleGroupRequest ticket settle model =
    case model.payload of
        Remote store ->
            if ticket.issuedFor == store.hash then
                { model | groupPending = settle model.groupPending }

            else
                model

        Embedded ->
            model


{-| Merge a group answer only when it belongs to the current graph; a new hash
in a group answer is a graph replacement like any slice answer.
-}
withGroupAnswer : GroupTicket -> Result Slice.Error { a | graphHash : String } -> Model -> ({ a | graphHash : String } -> ( Model, Cmd Msg )) -> ( Model, Cmd Msg )
withGroupAnswer ticket result model fn =
    case ( model.payload, model.source ) of
        ( Remote store, Connected c ) ->
            case result of
                Ok answer ->
                    case Payload.answerFate store { issuedFor = ticket.issuedFor, answerHash = answer.graphHash } of
                        Payload.Merge ->
                            fn answer

                        Payload.Replaced ->
                            graphChanged c.origin model

                        Payload.Ignore ->
                            ( model, Cmd.none )

                Err err ->
                    let
                        message =
                            "Groups: " ++ Slice.errorMessage err
                    in
                    -- one toast per failure, not one per chunk
                    if ticket.issuedFor == store.hash && not (List.any (\t -> t.message == message) model.toasts) then
                        addToast "error" message model

                    else
                        ( model, Cmd.none )

        _ ->
            ( model, Cmd.none )


dedupeBy : (a -> comparable) -> List a -> List a
dedupeBy key xs =
    List.foldl
        (\x ( seen, acc ) ->
            if Set.member (key x) seen then
                ( seen, acc )

            else
                ( Set.insert (key x) seen, x :: acc )
        )
        ( Set.empty, [] )
        xs
        |> Tuple.second
        |> List.reverse


chunksOf : Int -> List a -> List (List a)
chunksOf n xs =
    if List.isEmpty xs then
        []

    else
        List.take n xs :: chunksOf n (List.drop n xs)


{-| Approximate server counts via /api/query for a connected server without the
slice and group API (legacy mode); remote mode asks the group endpoints.
-}
serverCountCmds : Model -> Cmd Msg
serverCountCmds model =
    case model.source of
        Connected c ->
            if c.caps.query && not (Payload.isRemote model.payload) then
                Cmd.batch
                    (List.indexedMap
                        (\i g -> Api.groupCount c.origin g.query (GotServerCount i))
                        model.groups
                    )

            else
                Cmd.none

        _ ->
            Cmd.none


scopeChanged : Scope.Scope -> Model -> ( Model, Cmd Msg )
scopeChanged scope model =
    let
        m2 =
            { model | scope = scope }
    in
    ( m2, renderIfPreview m2 )


renderIfPreview : Model -> Cmd Msg
renderIfPreview model =
    if model.scopePreview then
        renderCmd model

    else
        Cmd.none


mapExportDialog :
    ({ title : String, bake : Bool } -> { title : String, bake : Bool })
    -> Maybe Dialog
    -> Maybe Dialog
mapExportDialog fn dialog =
    case dialog of
        Just (ExportScopeDialog form) ->
            Just (ExportScopeDialog (fn form))

        other ->
            other


handleKey : { key : String, ctrl : Bool, shift : Bool, typing : Bool } -> Model -> ( Model, Cmd Msg )
handleKey k model =
    if k.key == "Escape" then
        -- Hierarchical dismissal: dialog → help overlay → navigation escape.
        if model.dialog /= Nothing then
            case model.dialog of
                Just (AdoptState _) ->
                    -- Escape answers the adopt offer like Cancel: declined.
                    update CancelDialog model

                _ ->
                    ( { model | dialog = Nothing }, Cmd.none )

        else if model.helpOpen then
            ( { model | helpOpen = False }, Cmd.none )

        else if model.nav.pos /= Overview then
            changeNav { pos = Navi.escape model.nav.pos, tuning = model.nav.tuning } model

        else
            ( model, Cmd.none )

    else if k.typing then
        ( model, Cmd.none )

    else if k.ctrl && k.key == "z" && not k.shift then
        update Undo model

    else if k.ctrl && (k.key == "y" || k.key == "Z" || (k.key == "z" && k.shift)) then
        update Redo model

    else if k.key == "?" then
        ( { model | helpOpen = not model.helpOpen }, Cmd.none )

    else
        ( model, Cmd.none )


handleRendererEvent : D.Value -> Model -> ( Model, Cmd Msg )
handleRendererEvent value model =
    let
        tag =
            D.decodeValue (D.field "tag" D.string) value
                |> Result.withDefault ""

        nodeId =
            D.decodeValue (D.field "id" D.string) value
                |> Result.toMaybe
    in
    case ( tag, nodeId ) of
        ( "click", Just id ) ->
            if String.startsWith "c:" id then
                case String.toInt (String.dropLeft 2 id) of
                    Just cid ->
                        changeNav { pos = Community cid, tuning = model.nav.tuning } model

                    Nothing ->
                        ( model, Cmd.none )

            else
                case Dict.get id model.graph.nodes |> Maybe.andThen .communityId of
                    Just cid ->
                        changeNav { pos = Node cid id, tuning = model.nav.tuning } model

                    Nothing ->
                        ( model, Cmd.none )

        ( "clickBackground", _ ) ->
            case model.nav.pos of
                Node cid _ ->
                    changeNav { pos = Community cid, tuning = model.nav.tuning } model

                _ ->
                    ( model, Cmd.none )

        _ ->
            ( model, Cmd.none )


addToast : String -> String -> Model -> ( Model, Cmd Msg )
addToast level message model =
    addToastWithCmd level message model Cmd.none


addToastWithCmd : String -> String -> Model -> Cmd Msg -> ( Model, Cmd Msg )
addToastWithCmd level message model cmd =
    ( pushToast { id = model.toastSeq, level = level, message = message, retry = Nothing } model, cmd )


{-| A non-blocking error toast that offers to re-issue a failed slice request.
-}
addToastWithRetry : Payload.Request -> String -> Model -> ( Model, Cmd Msg )
addToastWithRetry req message model =
    ( pushToast { id = model.toastSeq, level = "error", message = message, retry = Just req } model, Cmd.none )


pushToast : Toast -> Model -> Model
pushToast toast model =
    { model | toasts = List.take 4 (toast :: model.toasts), toastSeq = model.toastSeq + 1 }


shortDecodeError : D.Error -> String
shortDecodeError err =
    String.left 160 (D.errorToString err)


slugify : String -> String
slugify s =
    s
        |> String.toLower
        |> String.map
            (\c ->
                if Char.isAlphaNum c then
                    c

                else
                    '-'
            )



-- LIST HELPERS


removeAt : Int -> List a -> List a
removeAt i xs =
    List.take i xs ++ List.drop (i + 1) xs


mapAt : Int -> (a -> a) -> List a -> List a
mapAt i fn =
    List.indexedMap
        (\j x ->
            if j == i then
                fn x

            else
                x
        )


moveUp : Int -> List a -> List a
moveUp i xs =
    if i <= 0 then
        xs

    else
        List.take (i - 1) xs
            ++ (List.drop (i - 1) xs |> List.take 2 |> List.reverse)
            ++ List.drop (i + 1) xs



-- RENDERER PAYLOAD


{-| Everything the canvas shows, derived from the Model: LOD phase from the
position, facet filtering, group colors (first-match-wins), isolation,
scope-preview dimming, theme canvas tokens.
-}
renderCmd : Model -> Cmd Msg
renderCmd model =
    let
        t =
            Tokens.tokens model.theme
    in
    if Dict.isEmpty model.graph.nodes && List.isEmpty model.graph.aggregates then
        Cmd.none

    else
        toRenderer
            (E.object
                [ ( "tag", E.string "render" )
                , ( "canvas"
                  , E.object
                        [ ( "bg", E.string t.canvasBg )
                        , ( "edge", E.string t.canvasEdge )
                        , ( "label", E.string t.canvasLabel )
                        ]
                  )
                , ( "fit", E.bool True )
                , ( "options", Tuning.networkOptions model.liveTuning )
                , ( "livePhysics", E.bool model.liveTuning.livePhysics )
                , ( "selected"
                  , case model.nav.pos of
                        Node _ nid ->
                            E.string nid

                        _ ->
                            E.null
                  )
                , ( "nodes", E.list identity (renderNodes model) )
                , ( "edges", E.list identity (renderEdges model) )
                ]
            )


renderNodes : Model -> List E.Value
renderNodes model =
    case model.nav.pos of
        Overview ->
            List.map (renderAggregateDot model) model.graph.aggregates

        Community cid ->
            renderResidentMembers model cid

        Node cid _ ->
            renderResidentMembers model cid


{-| A remote community renders only once a page of the current graph hash is
resident; while it loads, the canvas stays empty rather than drawing stray or
stale nodes.
-}
renderResidentMembers : Model -> Int -> List E.Value
renderResidentMembers model cid =
    if Payload.renderable model.payload cid then
        renderMembers model cid

    else
        []


renderAggregateDot : Model -> Graph.Aggregate -> E.Value
renderAggregateDot model agg =
    let
        color =
            Tokens.harmonize model.theme agg.color

        label =
            agg.label ++ " (" ++ String.fromInt agg.memberCount ++ ")"

        base =
            [ ( "id", E.string ("c:" ++ String.fromInt agg.id) )
            , ( "value", E.int agg.memberCount )
            , ( "shape", E.string "dot" )
            ]
    in
    E.object
        (base
            ++ (case Payload.communityState model.payload agg.id of
                    Nothing ->
                        -- embedded: every community is resident, drawn as before
                        [ ( "label", E.string label ), ( "color", E.string color ) ]

                    Just state ->
                        residencyStyle (Tokens.tokens model.theme)
                            { color = color
                            , label = label
                            , group = Dict.get agg.id (Groups.presence model.groups model.groupEval)
                            , isolating = List.any .isolated model.groups
                            }
                            state
               )
        )


{-| Remote overview dots say what is resident: a solid ring for a resident
community, a faded dashed dot for an aggregate-only one, a label suffix while
its first page loads. A community holding a group's members (counted by the
server over the whole graph, loaded or not) takes that group's colour as a
thick ring; while a group is isolated, communities without members fade out.
-}
residencyStyle :
    Tokens.Tokens
    -> { color : String, label : String, group : Maybe String, isolating : Bool }
    -> Residency.CommunityState
    -> List ( String, E.Value )
residencyStyle t dot state =
    let
        color =
            dot.color

        label =
            dot.label

        ( ring, ringWidth ) =
            case dot.group of
                Just groupColor ->
                    ( Just groupColor, 5 )

                Nothing ->
                    ( Nothing, 0 )

        faded opacity =
            if dot.isolating && dot.group == Nothing then
                0.15

            else
                opacity

        resident =
            [ ( "label", E.string label )
            , ( "color", E.object [ ( "background", E.string color ), ( "border", E.string (Maybe.withDefault t.canvasLabel ring) ) ] )
            , ( "borderWidth", E.int (max 3 ringWidth) )
            , ( "opacity", E.float (faded 1) )
            ]

        aggregateOnly suffix =
            [ ( "label", E.string (label ++ suffix) )
            , ( "color", E.object [ ( "background", E.string color ), ( "border", E.string (Maybe.withDefault color ring) ) ] )
            , ( "borderWidth", E.int (max 1 ringWidth) )
            , ( "opacity", E.float (faded 0.55) )
            , ( "shapeProperties", E.object [ ( "borderDashes", E.list E.int [ 4, 4 ] ) ] )
            ]
    in
    case state of
        Residency.Partial _ ->
            resident

        Residency.Complete _ ->
            resident

        Residency.Loading ->
            aggregateOnly " · loading…"

        Residency.NotLoaded ->
            aggregateOnly ""


renderMembers : Model -> Int -> List E.Value
renderMembers model cid =
    let
        t =
            Tokens.tokens model.theme

        members =
            Graph.communityMembers model.graph cid
                |> List.map (\node -> ( node, Graph.fileTypeToString node.fileType ))

        communityColor =
            model.graph.aggregates
                |> List.filter (\a -> a.id == cid)
                |> List.head
                |> Maybe.map (.color >> Tokens.harmonize model.theme)
                |> Maybe.withDefault t.canvasLabel

        scopeAll =
            if model.scopePreview then
                Just
                    (Set.union model.scope
                        (Scope.scopeEdges model.graph model.scopeBoundary model.scope).boundaryNodes
                    )

            else
                Nothing

        colorOf node group =
            let
                base =
                    case group of
                        Just g ->
                            g.color

                        Nothing ->
                            communityColor
            in
            case scopeAll of
                Just inScope ->
                    if Set.member node.id inScope then
                        base

                    else
                        t.canvasDim

                Nothing ->
                    base
    in
    Groups.paint (groupMembership model) model.groups model.nav.tuning.facets members
        |> Tuning.lodCut model.liveTuning
            (\( node, _ ) -> Just node.id == selectedId model || Set.member node.id model.pinned)
            (\( node, _ ) -> Maybe.withDefault 0 node.degree)
        |> List.map
            (\( node, group ) ->
                E.object
                    [ ( "id", E.string node.id )
                    , ( "label", E.string (Tuning.nodeLabel model.liveTuning node.degree node.label) )
                    , ( "color", E.string (colorOf node group) )
                    , ( "shape", E.string "dot" )
                    , ( "value", E.int (Tuning.nodeValue model.liveTuning node.degree) )
                    ]
            )


{-| Who belongs to a group: the server's answer for resident nodes in remote
mode, the local subset otherwise.
-}
groupMembership : Model -> Groups.Membership
groupMembership model =
    if Payload.isRemote model.payload then
        Groups.serverMembership model.groupMembers

    else
        Groups.localMembership


renderEdges : Model -> List E.Value
renderEdges model =
    case currentCommunity model of
        Nothing ->
            []

        Just cid ->
            let
                memberIds =
                    Graph.communityMembers model.graph cid
                        |> List.map .id
                        |> Set.fromList
            in
            Dict.values model.graph.edges
                |> List.filter (\e -> Set.member e.source memberIds && Set.member e.target memberIds)
                |> List.map
                    (\e ->
                        E.object
                            [ ( "id", E.string e.id )
                            , ( "from", E.string e.source )
                            , ( "to", E.string e.target )
                            ]
                    )



-- SUBSCRIPTIONS


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ fromRenderer RendererEvent
        , Browser.Events.onKeyDown keyDecoder
        , storageChanged StorageChanged
        , Time.every 60000 Tick
        ]


keyDecoder : D.Decoder Msg
keyDecoder =
    D.map4
        (\key ctrl shift tag ->
            KeyPressed
                { key = key
                , ctrl = ctrl
                , shift = shift
                , typing = List.member tag [ "INPUT", "TEXTAREA", "SELECT" ]
                }
        )
        (D.field "key" D.string)
        (D.oneOf [ D.field "ctrlKey" D.bool, D.succeed False ])
        (D.oneOf [ D.field "shiftKey" D.bool, D.succeed False ])
        (D.oneOf [ D.at [ "target", "tagName" ] D.string, D.succeed "" ])



-- VIEW


view : Model -> Browser.Document Msg
view model =
    { title = "Graphos Studio"
    , body =
        [ Html.node "style" [] [ text (Tokens.stylesheet model.theme) ]
        , div [ A.class "studio-shell" ]
            ([ viewTopbar model
             , div [ A.class "studio-main" ]
                (if model.galleryOpen then
                    [ viewGallery model ]

                 else
                    case model.source of
                        NoGraph ->
                            [ viewWelcome model ]

                        _ ->
                            [ viewSidebar model
                            , div [ A.class "studio-canvas" ] [ div [ A.id "graph-canvas" ] [] ]
                            ]
                                ++ (case selectedNode model of
                                        Just node ->
                                            [ viewDetail model node ]

                                        Nothing ->
                                            []
                                   )
                )
             , viewToasts model
             ]
                ++ viewDialog model
                ++ viewHelp model
            )
        ]
    }


viewTopbar : Model -> Html Msg
viewTopbar model =
    div [ A.class "studio-topbar" ]
        [ h1 [ A.style "font-size" "inherit" ] [ text "Graphos Studio" ]
        , viewCrumbs model
        , div [ A.style "flex" "1" ] []
        , viewInFlight model
        , UI.btn { label = "↶ Undo", enabled = not (List.isEmpty model.stack.done), onPress = Undo }
        , UI.btn { label = "↷ Redo", enabled = not (List.isEmpty model.stack.undone), onPress = Redo }
        , UI.btn
            { label =
                case model.theme of
                    Light ->
                        "◑ Dark"

                    Dark ->
                        "◐ Light"
            , enabled = True
            , onPress = ToggleTheme
            }
        , UI.btn
            { label = "▦ Gallery", enabled = True, onPress = ToggleGallery }
        , UI.btn { label = "?", enabled = True, onPress = ToggleHelp }
        ]


{-| How many slice requests are on the wire (remote mode).
-}
viewInFlight : Model -> Html Msg
viewInFlight model =
    case model.payload of
        Remote store ->
            if Residency.inFlightCount store == 0 then
                text ""

            else
                UI.badge "accent"
                    ("loading "
                        ++ String.fromInt (Residency.inFlightCount store)
                        ++ (if Residency.inFlightCount store == 1 then
                                " slice…"

                            else
                                " slices…"
                           )
                    )

        Embedded ->
            text ""


viewCrumbs : Model -> Html Msg
viewCrumbs model =
    let
        segments =
            Navi.breadcrumb model.nav.pos

        lastIndex =
            List.length segments - 1

        segLabel pos =
            case pos of
                Overview ->
                    "Overview"

                Community cid ->
                    Graph.communityLabel model.graph cid

                Node _ nid ->
                    Dict.get nid model.graph.nodes
                        |> Maybe.map .label
                        |> Maybe.withDefault nid

        renderSeg i pos =
            let
                lbl =
                    segLabel pos
            in
            if i == lastIndex then
                [ span [ A.class "crumb-current", A.title lbl ] [ text lbl ] ]

            else
                [ Html.button [ A.class "crumb-link", Ev.onClick (NavigateTo pos) ] [ text lbl ]
                , span [ A.class "crumb-sep" ] [ text "▸" ]
                ]
    in
    div [ A.class "crumbs" ] (List.concat (List.indexedMap renderSeg segments))


viewWelcome : Model -> Html Msg
viewWelcome model =
    div
        [ A.style "flex" "1"
        , A.style "display" "flex"
        , A.style "align-items" "center"
        , A.style "justify-content" "center"
        ]
        [ div [ A.style "width" "480px" ]
            [ UI.panel "Open a graph"
                [ div
                    [ A.class
                        (if model.dropActive then
                            "drop-zone drop-zone-active"

                         else
                            "drop-zone"
                        )
                    , Ev.preventDefaultOn "dragover" (D.succeed ( DragEnter, True ))
                    , Ev.on "dragleave" (D.succeed DragLeave)
                    , Ev.preventDefaultOn "drop" (D.map (\f -> ( GotDropFile f, True )) dropFileDecoder)
                    ]
                    [ text "Drop a graph.json here" ]
                , div [ A.style "text-align" "center", A.style "margin" "8px 0" ]
                    [ span [ A.class "muted" ] [ text "or" ] ]
                , UI.btnPrimary { label = "Choose a file…", enabled = True, onPress = PickFile }
                ]
            , UI.panel "Connect to graphos serve"
                [ UI.field "Origin"
                    (UI.textInput { value = model.originInput, placeholder = "http://localhost:8080", onInput = OriginInput })
                , UI.btnPrimary
                    { label =
                        if model.connecting then
                            "Connecting…"

                        else
                            "Connect"
                    , enabled = not model.connecting
                    , onPress = Connect
                    }
                ]
            ]
        ]


dropFileDecoder : D.Decoder File
dropFileDecoder =
    D.at [ "dataTransfer", "files" ] (D.index 0 File.decoder)


viewSidebar : Model -> Html Msg
viewSidebar model =
    div [ A.class "studio-sidebar" ]
        (viewSourcePanel model
            :: viewSlicePanel model
            ++ [ viewTuningPanel model
               , viewLiveTuningPanel model
               , viewGroupsPanel model
               , viewScopePanel model
               ]
            ++ (case model.source of
                    FileMode _ ->
                        [ viewFileEditPanel model ]

                    _ ->
                        []
               )
        )


viewSourcePanel : Model -> Html Msg
viewSourcePanel model =
    UI.panel "Source"
        (case model.source of
            NoGraph ->
                [ UI.emptyState "No graph loaded" ]

            FileMode name ->
                [ div [ A.class "spread" ]
                    [ span [] [ text name ]
                    , UI.badge "" "file mode"
                    ]
                , viewGraphStats model
                , UI.btn { label = "Close graph", enabled = True, onPress = Disconnect }
                ]

            Connected c ->
                let
                    mode =
                        Source.resolveMode c.caps
                in
                [ div [ A.class "spread" ]
                    [ span [] [ text c.origin ]
                    , UI.badge "accent" "connected"
                    ]
                , div [ A.class "row" ]
                    [ UI.badge "" (Source.slicesReason mode)
                    , UI.badge ""
                        (if c.caps.query then
                            "query ✓"

                         else
                            "query ✗"
                        )
                    ]
                , viewGraphStats model
                , case model.overviewFetch of
                    FetchFailed _ ->
                        div [ A.class "row" ]
                            [ UI.badge "danger" "overview not loaded"
                            , UI.btn { label = "Reload overview", enabled = True, onPress = ReloadOverview }
                            ]

                    Fetching _ ->
                        UI.badge "accent" "loading the overview…"

                    Idle ->
                        text ""
                , UI.btn { label = "Disconnect", enabled = True, onPress = ConnectionLost }
                ]

            Disconnected k ->
                [ div [ A.class "spread" ]
                    [ span [] [ text k.origin ]
                    , UI.badge "" "disconnected"
                    ]
                , div [ A.class "row" ]
                    [ UI.btn { label = "Retry", enabled = True, onPress = Retry }
                    , UI.btn { label = "Clear everything", enabled = True, onPress = Discard }
                    ]
                , div [ A.class "muted" ]
                    [ text "Working offline — your edits are kept locally and replayed on retry." ]
                ]
        )


{-| Load state of the current community in remote mode: "N of M members
loaded" from the response totals, and the next page on demand.
-}
viewSlicePanel : Model -> List (Html Msg)
viewSlicePanel model =
    case ( Maybe.andThen (Payload.communityState model.payload) (currentCommunity model), currentCommunity model ) of
        ( Just state, Just cid ) ->
            let
                loadedLine p =
                    div [ A.class "muted" ]
                        [ text
                            (formatInt p.loadedThrough
                                ++ " of "
                                ++ formatInt p.totalMembers
                                ++ " members loaded"
                            )
                        ]
            in
            [ UI.panel "Community slice"
                (case state of
                    Residency.NotLoaded ->
                        [ div [ A.class "muted" ] [ text "Not loaded — aggregate only" ] ]

                    Residency.Loading ->
                        [ UI.badge "accent" "loading…" ]

                    Residency.Partial p ->
                        if p.stalled then
                            [ loadedLine p
                            , UI.badge "danger" "paging stopped"
                            , div [ A.class "muted" ] [ text "The server answered the next page without advancing; no further page is requested." ]
                            ]

                        else
                            [ loadedLine p
                            , case Payload.nextPage model.payload cid of
                                Just _ ->
                                    UI.btn { label = "Load next page", enabled = True, onPress = LoadNextPage cid }

                                Nothing ->
                                    UI.badge "accent" "loading…"
                            ]

                    Residency.Complete p ->
                        [ loadedLine p, UI.badge "" "complete" ]
                )
            ]

        _ ->
            []


{-| `1234567` → `"1,234,567"`.
-}
formatInt : Int -> String
formatInt n =
    let
        group digits =
            if String.length digits <= 3 then
                digits

            else
                group (String.dropRight 3 digits) ++ "," ++ String.right 3 digits
    in
    if n < 0 then
        "-" ++ group (String.fromInt (negate n))

    else
        group (String.fromInt n)


viewGraphStats : Model -> Html Msg
viewGraphStats model =
    let
        ( n, e, c ) =
            case model.overview of
                Just ov ->
                    -- Overview totals are authoritative in slices mode (the
                    -- graph is loaded lazily via slices, so local node/edge
                    -- counts start empty).
                    ( ov.nodeCount, ov.edgeCount, ov.communityCount )

                Nothing ->
                    ( Graph.nodeCount model.graph
                    , Graph.edgeCount model.graph
                    , List.length model.graph.aggregates
                    )

        identity =
            model.identity
                |> Maybe.map (\h -> "graph " ++ String.left 16 h)
                |> Maybe.withDefault ""

        statsText =
            formatInt n
                ++ " nodes · "
                ++ formatInt e
                ++ " edges · "
                ++ formatInt c
                ++ " communities"
                ++ (case model.payload of
                        Remote store ->
                            " · " ++ formatInt (Residency.residentCount store) ++ " resident"

                        Embedded ->
                            ""
                   )
    in
    div [ A.class "muted" ]
        (List.concat
            [ [ text statsText ]
            , if identity == "" then
                []

              else
                [ div [ A.class "hash" ] [ text identity ] ]
            ]
        )


viewTuningPanel : Model -> Html Msg
viewTuningPanel model =
    let
        facet ft =
            let
                name =
                    Graph.fileTypeToString ft

                active =
                    List.member name model.nav.tuning.facets
            in
            Html.label [ A.class "list-item row" ]
                [ input [ A.type_ "checkbox", A.checked active, Ev.onCheck (\_ -> ToggleFacet name) ] []
                , text name
                ]
    in
    UI.panel "View"
        [ UI.field ("Neighborhood hops: " ++ String.fromInt model.nav.tuning.hops)
            (UI.slider { min = 1, max = 6, value = model.nav.tuning.hops, onChange = SetHops })
        , UI.field "File-type facets (empty = all)"
            (div []
                (List.map facet
                    [ Graph.CodeFile
                    , Graph.DocFile
                    , Graph.PaperFile
                    , Graph.ImageFile
                    , Graph.VideoFile
                    , Graph.AudioFile
                    , Graph.OfficeFile
                    ]
                )
            )
        ]


{-| The live tuning panel (`live-render-tuning`): physics and visuals apply to
the running canvas, budgets to the next fetch or eviction; one reset to the
documented defaults (`Tuning.defaults`).
-}
viewLiveTuningPanel : Model -> Html Msg
viewLiveTuningPanel model =
    let
        t =
            model.liveTuning

        slider param label shown =
            let
                b =
                    Tuning.bounds param
            in
            UI.field (label ++ ": " ++ shown)
                (UI.slider
                    { min = b.min
                    , max = b.max
                    , value = Tuning.sliderValue param t
                    , onChange = SetTuning param
                    }
                )

        check flag label on =
            Html.label [ A.class "list-item row" ]
                [ input [ A.type_ "checkbox", A.checked on, Ev.onCheck (\_ -> ToggleTuning flag) ] []
                , text label
                ]

        cappedNote =
            case Maybe.andThen (Payload.communityState model.payload) (currentCommunity model) of
                Just (Residency.Partial p) ->
                    serverCap p

                Just (Residency.Complete p) ->
                    serverCap p

                _ ->
                    []

        serverCap p =
            if p.pageSize.capped then
                [ div [ A.class "muted" ]
                    [ text ("The server capped the last page to " ++ formatInt p.pageSize.effective ++ " members") ]
                ]

            else
                []

        budgets =
            if Payload.isRemote model.payload then
                slider Tuning.PageSize "Page size (next fetch)" (formatInt t.pageSize)
                    :: cappedNote
                    ++ [ slider Tuning.ResidentBudget "Resident budget (nodes)" (formatInt t.residentBudget) ]

            else
                []
    in
    UI.panel "Tuning"
        ([ check Tuning.LivePhysics "Live physics (keep simulating)" t.livePhysics
         , slider Tuning.CentralGravity "Central gravity" (String.fromFloat t.centralGravity)
         , slider Tuning.LinkDistance "Link distance" (String.fromInt t.springLength)
         , slider Tuning.Repulsion "Repulsion" (String.fromInt t.repulsion)
         , check Tuning.DegreeScaling "Node size by degree" t.degreeScaling
         , slider Tuning.LabelThreshold "Label threshold (min degree)" (String.fromInt t.labelThreshold)
         , slider Tuning.EdgeOpacity "Edge opacity" (String.fromInt (round (t.edgeOpacity * 100)) ++ "%")
         , check Tuning.Arrows "Arrows" t.arrows
         ]
            ++ budgets
            ++ [ slider Tuning.LodCap
                    "Drill-down render cap"
                    (if t.lodCap == 0 then
                        "none"

                     else
                        formatInt t.lodCap ++ " nodes"
                    )
               , UI.btn { label = "Reset to defaults", enabled = t /= Tuning.defaults, onPress = ResetTuning }
               ]
        )


viewGroupsPanel : Model -> Html Msg
viewGroupsPanel model =
    let
        remote =
            Payload.isRemote model.payload

        localCounts =
            Groups.membershipsWith (groupMembership model) model.groups model.graph
                |> Dict.foldl
                    (\_ i acc -> Dict.update i (\c -> Just (Maybe.withDefault 0 c + 1)) acc)
                    Dict.empty

        evalBadge =
            case model.source of
                Connected c ->
                    if remote then
                        UI.badge "accent" "server eval · whole graph"

                    else if c.caps.query then
                        UI.badge "accent" "local + server counts"

                    else
                        UI.badge "" "local eval"

                _ ->
                    UI.badge "" "local eval"

        -- effective (first-match-wins) counts, when they were resolved for
        -- the panel's current order
        effective i =
            case model.groupCounts of
                Just gc ->
                    if gc.keys == List.map Groups.memberKey (List.take 16 model.groups) then
                        List.head (List.drop i gc.resolution.groups)

                    else
                        Nothing

                Nothing ->
                    Nothing

        countText i g =
            if remote then
                let
                    resident =
                        Maybe.withDefault 0 (Dict.get i localCounts)
                in
                case Dict.get (Groups.memberKey g) model.groupEval of
                    Just ev ->
                        formatInt ev.total
                            ++ " matches"
                            ++ (case effective i of
                                    Just rg ->
                                        if rg.evaluated then
                                            " · " ++ formatInt rg.effective ++ " coloured"

                                        else
                                            " · not evaluated (match budget)"

                                    Nothing ->
                                        ""
                               )
                            ++ " · "
                            ++ formatInt resident
                            ++ " resident"

                    Nothing ->
                        "counting…"

            else
                String.fromInt (Maybe.withDefault 0 (Dict.get i localCounts))
                    ++ (case Dict.get i model.serverCounts of
                            Just n ->
                                " · srv " ++ String.fromInt n

                            Nothing ->
                                ""
                       )

        serverStore =
            case ( remote, model.serverGroups ) of
                ( True, Just stored ) ->
                    [ div [ A.class "spread", A.style "margin-top" "4px" ]
                        [ span [ A.class "muted" ] [ text ("Server set: " ++ String.fromInt (List.length stored) ++ " groups") ]
                        , div [ A.class "row" ]
                            [ UI.btn
                                { label = "Load"
                                , enabled = not (List.isEmpty stored) && stored /= model.groups
                                , onPress = LoadServerGroups
                                }
                            , UI.btn { label = "Save", enabled = True, onPress = SaveServerGroups }
                            ]
                        ]
                    , UI.field "API token (for Save)"
                        (UI.secretInput { value = model.apiToken, placeholder = "X-API-Key", onInput = ApiTokenInput })
                    ]

                _ ->
                    []

        viewGroup i g =
            div [ A.class "panel", A.style "margin-bottom" "8px" ]
                [ div [ A.class "spread" ]
                    [ div [ A.class "row" ]
                        [ span [ A.class "group-color-dot", A.style "background" g.color ] []
                        , span [] [ text g.name ]
                        ]
                    , span [ A.class "muted" ] [ text (countText i g) ]
                    ]
                , div [ A.class "muted" ] [ text g.query ]
                , div [ A.class "row", A.style "margin-top" "4px" ]
                    [ UI.btn
                        { label =
                            if g.hidden then
                                "Show"

                            else
                                "Hide"
                        , enabled = True
                        , onPress = ToggleGroupHidden i
                        }
                    , UI.btn
                        { label =
                            if g.isolated then
                                "Un-isolate"

                            else
                                "Isolate"
                        , enabled = True
                        , onPress = ToggleGroupIsolated i
                        }
                    , UI.btn { label = "↑", enabled = i > 0, onPress = MoveGroupUp i }
                    , UI.btn { label = "Edit", enabled = True, onPress = EditGroup i }
                    , UI.btn { label = "+scope", enabled = True, onPress = ScopeAddGroup i }
                    , UI.btnDanger { label = "✕", enabled = True, onPress = DeleteGroup i }
                    ]
                ]
    in
    UI.panel "Groups"
        (div [ A.class "spread" ]
            [ evalBadge
            , div [ A.class "row" ]
                [ UI.btn { label = "Import", enabled = True, onPress = ImportGroups }
                , UI.btn { label = "Export", enabled = not (List.isEmpty model.groups), onPress = ExportGroups }
                ]
            ]
            :: serverStore
            ++ List.indexedMap viewGroup model.groups
            ++ [ UI.field "Name" (UI.textInput { value = model.groupForm.name, placeholder = "auth", onInput = GroupFormName })
               , UI.field "Query" (UI.textInput { value = model.groupForm.query, placeholder = "auth token", onInput = GroupFormQuery })
               , UI.field "Color"
                    (input
                        [ A.type_ "color"
                        , A.value model.groupForm.color
                        , Ev.onInput GroupFormColor
                        ]
                        []
                    )
               , case model.editingGroup of
                    Just _ ->
                        div [ A.class "row" ]
                            [ UI.btnPrimary { label = "Save group", enabled = True, onPress = AddGroup }
                            , UI.btn { label = "Cancel", enabled = True, onPress = CancelEditGroup }
                            ]

                    Nothing ->
                        UI.btnPrimary { label = "Add group", enabled = True, onPress = AddGroup }
               ]
        )


viewScopePanel : Model -> Html Msg
viewScopePanel model =
    let
        c =
            Scope.counts model.graph model.scopeBoundary model.scope
    in
    UI.panel "Extract subgraph"
        [ div [ A.class "muted" ]
            [ text (String.fromInt c.nodes ++ " nodes · " ++ String.fromInt c.edges ++ " edges in scope") ]
        , div [ A.class "row", A.style "flex-wrap" "wrap", A.style "margin-top" "4px" ]
            [ UI.btn { label = "+ community", enabled = currentCommunity model /= Nothing, onPress = ScopeAddCommunity }
            , UI.btn { label = "+ selection", enabled = selectedNode model /= Nothing, onPress = ScopeAddSelection }
            , UI.btn { label = "+ neighborhood", enabled = selectedNode model /= Nothing, onPress = ScopeAddNeighborhood }
            ]
        , Html.label [ A.class "list-item row" ]
            [ input [ A.type_ "checkbox", A.checked model.scopeBoundary, Ev.onCheck (\_ -> ScopeToggleBoundary) ] []
            , text "include boundary edges (1 hop out)"
            ]
        , div [ A.class "row", A.style "margin-top" "4px" ]
            [ UI.btn
                { label =
                    if model.scopePreview then
                        "Exit preview"

                    else
                        "Preview"
                , enabled = not (Scope.isEmpty model.scope)
                , onPress = ScopeTogglePreview
                }
            , UI.btn { label = "Clear", enabled = not (Scope.isEmpty model.scope), onPress = ScopeClear }
            , UI.btnPrimary { label = "Export…", enabled = not (Scope.isEmpty model.scope), onPress = OpenExportScope }
            ]
        ]


viewFileEditPanel : Model -> Html Msg
viewFileEditPanel model =
    UI.panel "Edited graph"
        [ div [ A.class "muted" ]
            [ text (String.fromInt (List.length model.log) ++ " edits in this session's log") ]
        , div [ A.class "row", A.style "margin-top" "4px" ]
            [ UI.btn { label = "Export graph.json", enabled = not (List.isEmpty model.log), onPress = ExportGraph }
            , UI.btn { label = "Export changelog", enabled = not (List.isEmpty model.log), onPress = ExportLog }
            ]
        ]


viewDetail : Model -> Graph.Node -> Html Msg
viewDetail model node =
    let
        edges =
            Graph.incidentEdges model.graph node.id

        neighborChip e =
            let
                ( other, arrow ) =
                    if e.source == node.id then
                        ( e.target, "→ " )

                    else
                        ( e.source, "← " )

                lbl =
                    Dict.get other model.graph.nodes
                        |> Maybe.map .label
                        |> Maybe.withDefault other
            in
            div [ A.class "list-item spread" ]
                [ span
                    [ Ev.onClick
                        (case Dict.get other model.graph.nodes |> Maybe.andThen .communityId of
                            Just cid ->
                                NavigateTo (Node cid other)

                            Nothing ->
                                NoOp
                        )
                    ]
                    [ text (arrow ++ e.relation ++ " " ++ lbl) ]
                , UI.btnDanger { label = "✕", enabled = True, onPress = RequestDeleteEdge e.id }
                ]

        info label_ value_ =
            div [ A.class "spread" ]
                [ span [ A.class "muted" ] [ text label_ ], span [] [ text value_ ] ]
    in
    div [ A.class "studio-detail" ]
        [ UI.panel node.label
            ([ info "id" node.id
             , info "kind" (Maybe.withDefault "—" node.kind)
             , info "type" (Graph.fileTypeToString node.fileType)
             , info "source"
                (node.sourceFile
                    ++ (case node.lineStart of
                            Just l ->
                                ":" ++ String.fromInt l

                            Nothing ->
                                ""
                       )
                )
             , info "community"
                (case node.communityId of
                    Just cid ->
                        Graph.communityLabel model.graph cid

                    Nothing ->
                        "—"
                )
             , info "degree"
                (String.fromInt
                    (if Payload.isRemote model.payload then
                        -- the served degree counts neighbours that are not resident
                        Maybe.withDefault (List.length edges) node.degree

                     else
                        List.length edges
                    )
                )
             , info "bridge"
                (if node.isBridge == Just True then
                    "yes"

                 else
                    "no"
                )
             ]
                ++ (if Payload.isRemote model.payload then
                        [ UI.btn
                            { label =
                                if Set.member node.id model.pinned then
                                    "Unpin"

                                else
                                    "Pin (keep resident)"
                            , enabled = True
                            , onPress = TogglePin node.id
                            }
                        ]

                    else
                        []
                   )
            )
        , UI.panel ("Neighbours (" ++ String.fromInt (List.length edges) ++ ")")
            (List.map neighborChip (List.take 40 edges)
                ++ (if List.length edges > 40 then
                        [ div [ A.class "muted" ]
                            [ text ("… and " ++ String.fromInt (List.length edges - 40) ++ " more") ]
                        ]

                    else
                        []
                   )
            )
        , viewEditPanel model node
        ]


viewEditPanel : Model -> Graph.Node -> Html Msg
viewEditPanel model node =
    UI.panel "Edit"
        [ UI.field "Label" (UI.textInput { value = model.editLabel, placeholder = node.label, onInput = EditLabelInput })
        , UI.btn { label = "Rename", enabled = model.editLabel /= node.label, onPress = SubmitRelabel }
        , UI.field "Kind" (UI.textInput { value = model.editKind, placeholder = "Function", onInput = EditKindInput })
        , UI.btn { label = "Set kind", enabled = model.editKind /= Maybe.withDefault "" node.kind, onPress = SubmitRetype }
        , UI.field "New edge to (node id)"
            (UI.textInput { value = model.edgeTarget, placeholder = "target node id", onInput = EdgeTargetInput })
        , UI.field "Relation"
            (UI.selectInput
                { value = model.edgeRelation
                , options =
                    List.map (\r -> ( r, r ))
                        [ "calls", "imports", "extends", "implements", "references", "contains", "depends_on", "inferred" ]
                , onSelect = EdgeRelationInput
                }
            )
        , UI.btn { label = "Add edge", enabled = model.edgeTarget /= "", onPress = SubmitCreateEdge }
        , Html.hr [] []
        , UI.field "New node id" (UI.textInput { value = model.newNodeId, placeholder = "concept_auth_flow", onInput = NewNodeIdInput })
        , UI.field "New node label" (UI.textInput { value = model.newNodeLabel, placeholder = "Auth flow", onInput = NewNodeLabelInput })
        , UI.btn { label = "Create node", enabled = model.newNodeId /= "" && model.newNodeLabel /= "", onPress = SubmitCreateNode }
        , Html.hr [] []
        , UI.btnDanger { label = "Delete this node…", enabled = True, onPress = RequestDeleteNode }
        ]


viewToasts : Model -> Html Msg
viewToasts model =
    div [ A.class "toasts" ]
        (List.map
            (\t ->
                div [ Ev.onClick (DismissToast t.id) ]
                    (UI.toast { level = t.level, message = t.message }
                        :: (case t.retry of
                                Just req ->
                                    [ UI.btn { label = "Retry", enabled = True, onPress = RetrySlice req } ]

                                Nothing ->
                                    []
                           )
                    )
            )
            model.toasts
        )


viewDialog : Model -> List (Html Msg)
viewDialog model =
    case model.dialog of
        Nothing ->
            []

        Just (ConfirmIntent intent) ->
            [ UI.dialog
                { title = "Confirm edit"
                , body = [ text (Edit.describe intent) ]
                , confirmLabel = "Apply"
                , onConfirm = ConfirmDialog
                , onCancel = CancelDialog
                , onTab = DialogTab
                , onShiftTab = DialogShiftTab
                , destructive = True
                }
            ]

        Just (OfferReplay log) ->
            [ UI.dialog
                { title = "Stored edits found"
                , body =
                    [ text
                        ("This graph has "
                            ++ String.fromInt (List.length log)
                            ++ " stored edits from a previous session. Replay them?"
                        )
                    ]
                , confirmLabel = "Replay"
                , onConfirm = ConfirmDialog
                , onCancel = CancelDialog
                , onTab = DialogTab
                , onShiftTab = DialogShiftTab
                , destructive = False
                }
            ]

        Just (ExportScopeDialog form) ->
            [ UI.dialog
                { title = "Export subgraph"
                , body =
                    [ UI.field "Title"
                        (UI.textInput { value = form.title, placeholder = "auth-core", onInput = ExportScopeTitle })
                    , Html.label [ A.class "list-item row" ]
                        [ input [ A.type_ "checkbox", A.checked form.bake, Ev.onCheck ExportScopeBake ] []
                        , text "bake group colors into nodes"
                        ]
                    ]
                , confirmLabel = "Download"
                , onConfirm = ConfirmDialog
                , onCancel = CancelDialog
                , onTab = DialogTab
                , onShiftTab = DialogShiftTab
                , destructive = False
                }
            ]

        Just (AdoptState d) ->
            [ UI.dialog
                { title = "Stored state from another version"
                , body =
                    text "Nothing is stored for this graph yet. Adopt the groups and tuning stored for another version of it? Cancel keeps it empty and is remembered. The edit log is not carried."
                        :: List.map
                            (\c ->
                                Html.label [ A.class "list-item row" ]
                                    [ input
                                        [ A.type_ "radio"
                                        , A.name "adopt-state"
                                        , A.checked (Just c.identity == d.choice)
                                        , Ev.onCheck (\_ -> AdoptChoice c.identity)
                                        ]
                                        []
                                    , text (describeCandidate c)
                                    ]
                            )
                            d.candidates
                , confirmLabel = "Adopt"
                , onConfirm = ConfirmDialog
                , onCancel = CancelDialog
                , onTab = DialogTab
                , onShiftTab = DialogShiftTab
                , destructive = False
                }
            ]

        Just (GalleryDemo msg) ->
            [ UI.dialog
                { title = "Keyboard-complete dialog"
                , body = [ text msg.message ]
                , confirmLabel = "Got it"
                , onConfirm = GalleryConfirmDialog
                , onCancel = CancelDialog
                , onTab = DialogTab
                , onShiftTab = DialogShiftTab
                , destructive = False
                }
            ]


viewGallery : Model -> Html Msg
viewGallery model =
    div [ A.class "gallery" ]
        [ div [ A.class "gallery-head" ]
            [ h2 [] [ text "Component gallery" ]
            , span [ A.class "muted" ]
                [ text " Every control below is theme-correct. Toggle "
                , Html.button [ A.class "btn", Ev.onClick ToggleTheme ] [ text "◑◐" ]
                , text " above — each re-renders with the active Tokens."
                ]
            ]
        , div [ A.class "gallery-grid" ]
            [ UI.panel "Buttons"
                [ div [ A.class "row" ]
                    [ UI.btn { label = "Default", enabled = True, onPress = GalleryNoop }
                    , UI.btnPrimary { label = "Primary", enabled = True, onPress = GalleryNoop }
                    , UI.btnDanger { label = "Danger", enabled = True, onPress = GalleryNoop }
                    , UI.btn { label = "Disabled", enabled = False, onPress = GalleryNoop }
                    ]
                , UI.btn
                    { label = "Open a keyboard-complete dialog", enabled = True, onPress = OpenGalleryDemo }
                ]
            , UI.panel "Text input"
                [ UI.field "Editable text"
                    (UI.textInput
                        { value = model.galleryTitle
                        , placeholder = "Type here..."
                        , onInput = GalleryInput
                        }
                    )
                ]
            , UI.panel "Select"
                [ UI.field "Kind"
                    (UI.selectInput
                        { value = model.gallerySelect
                        , options =
                            [ ( "doc", "Documents" )
                            , ( "code", "Code" )
                            , ( "meta", "Metadata" )
                            ]
                        , onSelect = GallerySelect
                        }
                    )
                ]
            , UI.panel "Slider"
                [ UI.field "Intensity"
                    (UI.slider
                        { min = 0
                        , max = 100
                        , value = model.gallerySlider
                        , onChange = GallerySlider
                        }
                    )
                ]
            , UI.panel "Badges + empty state"
                [ div [ A.class "row" ]
                    [ UI.badge "default" "default"
                    , UI.badge "accent" "accent"
                    , UI.badge "danger" "danger"
                    ]
                , UI.emptyState "No entries match this group."
                ]
            , UI.panel "Toast + panel"
                [ UI.toast { level = "success", message = "Re-styling with the active theme." }
                , UI.panel "Container panel"
                    [ p [ A.class "muted" ] [ text "Panels and their contents inherit theme tokens." ]
                    , UI.btn { label = "Do something", enabled = True, onPress = GalleryNoop }
                    ]
                ]
            , UI.panel "Dialog (openable)"
                [ UI.btn
                    { label = "Open a modal", enabled = True, onPress = OpenGalleryDemo }
                ]
            ]
        ]


viewHelp : Model -> List (Html Msg)
viewHelp model =
    if not model.helpOpen then
        []

    else
        [ div [ A.class "dialog-backdrop", Ev.onClick ToggleHelp ]
            [ div [ A.class "dialog" ]
                [ div [ A.class "dialog-title" ] [ text "Keyboard shortcuts" ]
                , shortcutRow "Esc" "close dialog / help → deselect node → up to overview"
                , shortcutRow "Ctrl+Z" "undo"
                , shortcutRow "Ctrl+Shift+Z / Ctrl+Y" "redo"
                , shortcutRow "?" "toggle this overlay"
                ]
            ]
        ]


shortcutRow : String -> String -> Html Msg
shortcutRow keys desc =
    div [ A.class "spread", A.style "margin-bottom" "8px" ]
        [ span [ A.class "kbd" ] [ text keys ], span [ A.class "muted" ] [ text desc ] ]



-- MAIN


main : Program D.Value Model Msg
main =
    Browser.application
        { init = init
        , view = view
        , update = update
        , subscriptions = subscriptions
        , onUrlRequest = UrlRequested
        , onUrlChange = UrlChanged
        }
