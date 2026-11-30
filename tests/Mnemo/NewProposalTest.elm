module Mnemo.NewProposalTest exposing (suite)

{-| The panel's pure rules (`mnemo-new-proposal`, design decisions 2 and 3):
the order of the workflows, the kebab-case suggestion, the fields drawn from a
workflow's parameters and the readiness of the start. No HTTP and no view.
-}

import Dict
import Expect
import Json.Decode as D
import Mnemo.Decode as Decode exposing (WorkflowEntry)
import Mnemo.Fixtures as Fixtures
import Mnemo.NewProposal as NewProposal
import Test exposing (Test, describe, test)


entries : List WorkflowEntry
entries =
    case D.decodeString Decode.workflowsDecoder Fixtures.workflowsJson of
        Ok value ->
            value

        Err _ ->
            []


entry : String -> Bool -> List String -> Maybe String -> WorkflowEntry
entry workflow available params reason =
    { workflow = workflow
    , description = Nothing
    , params = params
    , available = available
    , reason = reason
    }


stateFor : List String -> String -> String -> NewProposal.State
stateFor params prompt by =
    let
        base =
            NewProposal.initial
    in
    { base
        | workflows = [ entry "w" True params Nothing ]
        , loaded = True
        , chosen = Just "w"
        , prompt = prompt
        , params = NewProposal.fieldsFor { params = params, prompt = prompt }
        , by = by
    }


suite : Test
suite =
    describe "Mnemo.NewProposal"
        [ describe "suggestName"
            [ test "a suggestion from the prompt's words" <|
                \_ ->
                    Expect.equal
                        "add-a-decisions-view-and-follow-it"
                        (NewProposal.suggestName "Add a decisions view and follow it")
            , test "punctuation is corrected to a single hyphen" <|
                \_ ->
                    Expect.equal "fix-the-thing" (NewProposal.suggestName "fix!! the thing")
            , test "no leading, trailing or double hyphen" <|
                \_ ->
                    Expect.equal "hello-world" (NewProposal.suggestName "  --Hello, World--  ")
            , test "an empty prompt suggests no name" <|
                \_ ->
                    Expect.equal "" (NewProposal.suggestName "   ")
            ]
        , describe "orderedWorkflows"
            [ test "the available workflows come first, each group in the console's order" <|
                \_ ->
                    Expect.equal
                        [ "w-startable", "w-missing" ]
                        (List.map .workflow (NewProposal.orderedWorkflows entries))
            , test "an unavailable workflow keeps the reason the console gave" <|
                \_ ->
                    NewProposal.orderedWorkflows entries
                        |> List.filter (\item -> not item.available)
                        |> List.map .reason
                        |> Expect.equal [ Just "the workflow is not imported in the space poc" ]
            ]
        , describe "fieldsFor"
            [ test "mnemo-plan: change is suggested and topic takes the prompt" <|
                \_ ->
                    NewProposal.fieldsFor { params = [ "change", "topic" ], prompt = "rename the poll field" }
                        |> Expect.equal
                            (Dict.fromList
                                [ ( "change", "rename-the-poll-field" )
                                , ( "topic", "rename the poll field" )
                                ]
                            )
            , test "openspec-release: change is suggested and idea takes the prompt" <|
                \_ ->
                    NewProposal.fieldsFor { params = [ "change", "idea" ], prompt = "add a decisions view" }
                        |> Expect.equal
                            (Dict.fromList
                                [ ( "change", "add-a-decisions-view" )
                                , ( "idea", "add a decisions view" )
                                ]
                            )
            , test "an extra parameter is left empty" <|
                \_ ->
                    NewProposal.fieldsFor { params = [ "change", "colour" ], prompt = "a plan" }
                        |> Dict.get "colour"
                        |> Expect.equal (Just "")
            ]
        , describe "start"
            [ test "filled parameters and a name make the start ready" <|
                \_ ->
                    NewProposal.startReady (stateFor [ "change", "topic" ] "a plan" "ana")
                        |> Expect.equal True
            , test "a blank parameter refuses the start" <|
                \_ ->
                    NewProposal.startReady (stateFor [ "change", "topic" ] "" "ana")
                        |> Expect.equal False
            , test "a typed name is required" <|
                \_ ->
                    NewProposal.startReady (stateFor [ "change" ] "a plan" " ")
                        |> Expect.equal False
            , test "the start's parameters keep the workflow's order" <|
                \_ ->
                    NewProposal.startParams (stateFor [ "topic", "change" ] "a plan" "ana")
                        |> Expect.equal [ ( "topic", "a plan" ), ( "change", "a-plan" ) ]
            ]
        ]
