module Mnemo.LibraryProposals exposing
    ( Context
    , Form
    , Listing(..)
    , Mode(..)
    , Model
    , Msg(..)
    , canApprove
    , canRefuse
    , current
    , empty
    , fetch
    , formFor
    , update
    )

{-| The state of the library proposal controls (`mnemo-library-proposals`): the
listing the Backlog reads (`GET /api/library-proposals`), and one small form per
proposal being approved or refused.

Nothing is approved or refused on its own. A person opens **Approve…**, types
their name and presses **Approve and start**: the console records the approval
and starts the generated dev workflow. **Refuse…** needs a name and a reason,
which the console records; that version is never proposed again.

-}

import Dict exposing (Dict)
import Mnemo.Api as Api
import Mnemo.LibraryData as LibraryData exposing (Outcome(..), Proposal)


type Listing
    = ListingNotAsked
    | ListingLoading
    | ListingNotServed
    | ListingLoaded LibraryData.Listing
    | ListingFailed String


type Mode
    = Idle
    | Approving
    | Refusing


type alias Form =
    { mode : Mode
    , by : String
    , reason : String
    , sending : Bool
    , error : Maybe String
    }


type alias Model =
    { listing : Listing
    , forms : Dict String Form
    , decided : Dict String Proposal
    }


{-| What the page gives the update: the session's CSRF token (without one
nothing is sent) and the name typed elsewhere on the page, to start a form with.
-}
type alias Context =
    { csrf : Maybe String
    , by : String
    }


type Msg
    = OpenApprove String
    | OpenRefuse String
    | Close String
    | SetBy String String
    | SetReason String String
    | SubmitApprove String
    | SubmitRefuse String
    | GotOutcome String (Result Api.Error Outcome)
    | GotListing (Result Api.Error LibraryData.Listing)


empty : Model
empty =
    { listing = ListingNotAsked, forms = Dict.empty, decided = Dict.empty }


{-| Read the listing again; the last one stays in view while the read runs.
-}
fetch : Model -> ( Model, Cmd Msg )
fetch model =
    ( case model.listing of
        ListingLoaded _ ->
            model

        _ ->
            { model | listing = ListingLoading }
    , Api.getLibraryProposals GotListing
    )


closedForm : String -> Form
closedForm by =
    { mode = Idle, by = by, reason = "", sending = False, error = Nothing }


formFor : String -> Model -> Form
formFor id model =
    Dict.get id model.forms |> Maybe.withDefault (closedForm "")


{-| The proposal as the page knows it: the console's answer to a decision this
page sent wins over the list it was read from.
-}
current : Model -> Proposal -> Proposal
current model proposal =
    Dict.get proposal.id model.decided |> Maybe.withDefault proposal


update : Context -> Msg -> Model -> ( Model, Cmd Msg )
update context msg model =
    case msg of
        OpenApprove id ->
            ( setForm id (\form -> { form | mode = Approving, error = Nothing, by = startBy context form }) model, Cmd.none )

        OpenRefuse id ->
            ( setForm id (\form -> { form | mode = Refusing, error = Nothing, by = startBy context form }) model, Cmd.none )

        Close id ->
            ( { model | forms = Dict.remove id model.forms }, Cmd.none )

        SetBy id value ->
            ( setForm id (\form -> { form | by = value }) model, Cmd.none )

        SetReason id value ->
            ( setForm id (\form -> { form | reason = value }) model, Cmd.none )

        SubmitApprove id ->
            let
                form =
                    formFor id model
            in
            case context.csrf of
                Just csrf ->
                    if canApprove form then
                        ( setForm id (\f -> { f | sending = True, error = Nothing }) model
                        , Api.approveLibraryProposal { csrf = csrf, id = id, by = String.trim form.by } (GotOutcome id)
                        )

                    else
                        ( model, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        SubmitRefuse id ->
            let
                form =
                    formFor id model
            in
            case context.csrf of
                Just csrf ->
                    if canRefuse form then
                        ( setForm id (\f -> { f | sending = True, error = Nothing }) model
                        , Api.refuseLibraryProposal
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

        GotOutcome id (Ok (StartFailed proposal message)) ->
            -- The approval is recorded; the card stays, says why the start
            -- failed, and approving again retries only the start.
            ( { model | decided = Dict.insert id proposal model.decided }
                |> setForm id (\form -> { form | sending = False, mode = Approving, error = Just ("The approval is recorded, the dev workflow did not start (502): " ++ message) })
            , Cmd.none
            )

        GotOutcome id (Ok (Rejected status message)) ->
            ( setForm id (\form -> { form | sending = False, error = Just (refusal status message) }) model, Cmd.none )

        GotOutcome id (Err err) ->
            ( setForm id (\form -> { form | sending = False, error = Just (describe err) }) model, Cmd.none )

        GotListing (Ok listing) ->
            ( { model | listing = ListingLoaded listing }, Cmd.none )

        GotListing (Err Api.NotFound) ->
            ( { model | listing = ListingNotServed }, Cmd.none )

        GotListing (Err err) ->
            ( { model | listing = ListingFailed (describe err) }, Cmd.none )


{-| An approval needs a name and no request in flight.
-}
canApprove : Form -> Bool
canApprove form =
    form.mode
        == Approving
        && not form.sending
        && not (String.isEmpty (String.trim form.by))


{-| A refusal needs a name and a reason.
-}
canRefuse : Form -> Bool
canRefuse form =
    form.mode
        == Refusing
        && not form.sending
        && not (String.isEmpty (String.trim form.by))
        && not (String.isEmpty (String.trim form.reason))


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
            "This console does not serve library proposals (404)."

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
            "The console has no write environment or no watched library (503): " ++ message

        403 ->
            "The console refused the request (403): " ++ message

        404 ->
            "The console does not know this proposal in the selected space (404): " ++ message ++ " Select the proposal's space first."

        _ ->
            message
