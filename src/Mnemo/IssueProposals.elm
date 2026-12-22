module Mnemo.IssueProposals exposing
    ( Context
    , Form
    , Mode(..)
    , Model
    , Msg(..)
    , SimilarState(..)
    , StepRunProposals(..)
    , acknowledging
    , canCreate
    , canDiscard
    , current
    , empty
    , formFor
    , stepRunChanged
    , stepRunProposals
    , update
    )

{-| The state of the "Proposed issues" controls (`mnemo-issue-proposals`): the
proposals of the shown step run, and one small form per proposal being created
or discarded.

Nothing is created or discarded on its own. A person opens **Create** (the page
then reads the similar open issues of the target repository), types their name,
and presses the button; when similar issues exist the button says "Create
anyway" and only then does the request carry `acknowledge_similar`. A `409` with
similar issues (they appeared since the read) puts the form in that same state.
**Discard** needs a name and a reason.

-}

import Dict exposing (Dict)
import Mnemo.Api as Api
import Mnemo.IssueData exposing (Outcome(..), Proposal, Similar)


type StepRunProposals
    = NotAsked
    | Loading String
    | Loaded String (List Proposal)
    | Failed String String


type Mode
    = Idle
    | Creating
    | Discarding


type SimilarState
    = SimilarLoading
    | SimilarLoaded (List Similar)
    | SimilarFailed String


type alias Form =
    { mode : Mode
    , by : String
    , reason : String
    , similar : SimilarState
    , sending : Bool
    , error : Maybe String
    }


type alias Model =
    { stepRun : StepRunProposals
    , forms : Dict String Form
    , decided : Dict String Proposal
    }


{-| What the page gives the update: the session's CSRF token (without one nothing
is sent) and the name typed elsewhere on the page, to start a form with.
-}
type alias Context =
    { csrf : Maybe String
    , by : String
    }


type Msg
    = OpenCreate String
    | OpenDiscard String
    | Close String
    | SetBy String String
    | SetReason String String
    | GotSimilar String (Result Api.Error (List Similar))
    | SubmitCreate String
    | SubmitDiscard String
    | GotOutcome String (Result Api.Error Outcome)
    | GotStepRunProposals String (Result Api.Error (List Proposal))


empty : Model
empty =
    { stepRun = NotAsked, forms = Dict.empty, decided = Dict.empty }


closedForm : String -> Form
closedForm by =
    { mode = Idle, by = by, reason = "", similar = SimilarLoaded [], sending = False, error = Nothing }


formFor : String -> Model -> Form
formFor id model =
    Dict.get id model.forms |> Maybe.withDefault (closedForm "")


{-| The proposal as the page knows it: the console's answer to a decision this
page sent wins over the list it was read from.
-}
current : Model -> Proposal -> Proposal
current model proposal =
    Dict.get proposal.id model.decided |> Maybe.withDefault proposal


{-| The proposals of the shown step run, once read for that step run.
-}
stepRunProposals : String -> Model -> StepRunProposals
stepRunProposals key model =
    case model.stepRun of
        Loading k ->
            if k == key then
                model.stepRun

            else
                NotAsked

        Loaded k _ ->
            if k == key then
                model.stepRun

            else
                NotAsked

        Failed k _ ->
            if k == key then
                model.stepRun

            else
                NotAsked

        NotAsked ->
            NotAsked


{-| A different step run is shown: its proposals are read again, and the ones
of the previous one go away.
-}
stepRunChanged : String -> Model -> ( Model, Cmd Msg )
stepRunChanged key model =
    let
        kept =
            case model.stepRun of
                Loaded k _ ->
                    k == key

                Loading k ->
                    k == key

                _ ->
                    False
    in
    ( if kept then
        model

      else
        { model | stepRun = Loading key }
    , Api.getStepRunIssueProposals key (GotStepRunProposals key)
    )


update : Context -> Msg -> Model -> ( Model, Cmd Msg )
update context msg model =
    case msg of
        OpenCreate id ->
            ( setForm id
                (\form -> { form | mode = Creating, similar = SimilarLoading, error = Nothing, by = startBy context form })
                model
            , Api.getIssueProposalSimilar id (GotSimilar id)
            )

        OpenDiscard id ->
            ( setForm id (\form -> { form | mode = Discarding, error = Nothing, by = startBy context form }) model, Cmd.none )

        Close id ->
            ( { model | forms = Dict.remove id model.forms }, Cmd.none )

        SetBy id value ->
            ( setForm id (\form -> { form | by = value }) model, Cmd.none )

        SetReason id value ->
            ( setForm id (\form -> { form | reason = value }) model, Cmd.none )

        GotSimilar id (Ok similar) ->
            ( setForm id (\form -> { form | similar = SimilarLoaded similar }) model, Cmd.none )

        GotSimilar id (Err err) ->
            ( setForm id (\form -> { form | similar = SimilarFailed (describe err) }) model, Cmd.none )

        SubmitCreate id ->
            let
                form =
                    formFor id model
            in
            case context.csrf of
                Just csrf ->
                    if canCreate form then
                        ( setForm id (\f -> { f | sending = True, error = Nothing }) model
                        , Api.createIssueProposal
                            { csrf = csrf
                            , id = id
                            , by = String.trim form.by
                            , acknowledgeSimilar = acknowledging form.similar
                            }
                            (GotOutcome id)
                        )

                    else
                        ( model, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        SubmitDiscard id ->
            let
                form =
                    formFor id model
            in
            case context.csrf of
                Just csrf ->
                    if canDiscard form then
                        ( setForm id (\f -> { f | sending = True, error = Nothing }) model
                        , Api.discardIssueProposal
                            { csrf = csrf, id = id, by = String.trim form.by, reason = String.trim form.reason }
                            (GotOutcome id)
                        )

                    else
                        ( model, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        GotOutcome id (Ok (Decided proposal)) ->
            ( { model | decided = Dict.insert id proposal model.decided, forms = Dict.remove id model.forms }, Cmd.none )

        GotOutcome id (Ok (AlreadyDecided proposal _)) ->
            ( { model | decided = Dict.insert id proposal model.decided, forms = Dict.remove id model.forms }, Cmd.none )

        GotOutcome id (Ok (NeedsAcknowledgement similar)) ->
            ( setForm id (\form -> { form | sending = False, similar = SimilarLoaded similar, error = Nothing }) model, Cmd.none )

        GotOutcome id (Ok (Refused status message)) ->
            ( setForm id (\form -> { form | sending = False, error = Just (refusal status message) }) model, Cmd.none )

        GotOutcome id (Err err) ->
            ( setForm id (\form -> { form | sending = False, error = Just (describe err) }) model, Cmd.none )

        GotStepRunProposals key (Ok proposals) ->
            ( { model | stepRun = Loaded key proposals }, Cmd.none )

        GotStepRunProposals key (Err err) ->
            ( { model | stepRun = Failed key (describe err) }, Cmd.none )


{-| A creation needs a name, the similar-issues read settled and no request in flight.
-}
canCreate : Form -> Bool
canCreate form =
    form.mode
        == Creating
        && not form.sending
        && not (String.isEmpty (String.trim form.by))
        && form.similar
        /= SimilarLoading


{-| A discard needs a name and a reason.
-}
canDiscard : Form -> Bool
canDiscard form =
    form.mode
        == Discarding
        && not form.sending
        && not (String.isEmpty (String.trim form.by))
        && not (String.isEmpty (String.trim form.reason))


{-| Create anyway is the only way to send `acknowledge_similar`: it is sent when
the page showed similar issues, or could not read them (the console refuses a
creation whose search failed until a person says so), never otherwise.
-}
acknowledging : SimilarState -> Bool
acknowledging similar =
    case similar of
        SimilarLoaded (_ :: _) ->
            True

        SimilarFailed _ ->
            True

        SimilarLoaded [] ->
            False

        SimilarLoading ->
            False


startBy : Context -> Form -> String
startBy context form =
    if String.isEmpty (String.trim form.by) then
        context.by

    else
        form.by


setForm : String -> (Form -> Form) -> Model -> Model
setForm id change model =
    { model | forms = Dict.insert id (change (formFor id model)) model.forms }


describe : Api.Error -> String
describe err =
    case err of
        Api.Unauthorized ->
            "The session expired: reload the page."

        Api.NotFound ->
            "This console does not serve issue proposals (404)."

        Api.BadStatus code ->
            "The console answered " ++ String.fromInt code ++ "."

        Api.BadBody detail ->
            "The console's answer could not be read: " ++ detail

        Api.Network ->
            "The console could not be reached."


refusal : Int -> String -> String
refusal status message =
    case status of
        503 ->
            "The console has no write environment (503): " ++ message

        403 ->
            "The console refused the request (403): " ++ message

        502 ->
            "GitHub did not create the issue (502): " ++ message

        _ ->
            message
