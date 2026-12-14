module Mnemo.Spaces exposing
    ( Entry
    , State(..)
    , countsText
    , entries
    , fail
    , initial
    , notServed
    , receive
    )

{-| Every space the memory graph holds (graphos-studio #24), read from the
console's `GET /api/spaces`. The served spaces of the session stay the only
ones a person can select; a space the console does not serve is listed with the
console's hint and offers no control. Listing reads only: it selects, creates
and deletes nothing.

A console that does not serve the route (`404`) leaves the Spaces panel as it
was: the session's served spaces, without counts.

-}

import Mnemo.Decode exposing (Session, SpaceCounts, SpaceList)


{-| The list as the page holds it: not read yet, not served by this console,
read, or failed with the last list kept.
-}
type State
    = NotRead
    | NotServed
    | Loaded SpaceList
    | Failed { message : String, last : Maybe SpaceList }


initial : State
initial =
    NotRead


receive : SpaceList -> State -> State
receive list _ =
    Loaded list


notServed : State
notServed =
    NotServed


{-| A failed read keeps the last list, so a failure never hides a space.
-}
fail : String -> State -> State
fail message state =
    Failed
        { message = message
        , last =
            case state of
                Loaded list ->
                    Just list

                Failed failed ->
                    failed.last

                _ ->
                    Nothing
        }


{-| One line of the panel. `counts` is `Nothing` when they are not available;
`listed` is whether the console's list was read, so a console without the
route shows the panel as before.
-}
type alias Entry =
    { space : String
    , served : Bool
    , selected : Bool
    , counts : Maybe SpaceCounts
    , hint : Maybe String
    , listed : Bool
    }


{-| The lines of the panel, served spaces first, each group by name. A space
the session serves is always served and selectable, whatever the list says;
the selected one is the session's.
-}
entries : Session -> State -> List Entry
entries session state =
    let
        list =
            case state of
                Loaded loaded ->
                    Just loaded

                Failed failed ->
                    failed.last

                _ ->
                    Nothing

        listed =
            list /= Nothing

        fromList =
            Maybe.map .spaces list
                |> Maybe.withDefault []
                |> List.map
                    (\entry ->
                        let
                            served =
                                List.member entry.space session.spaces
                        in
                        { space = entry.space
                        , served = served
                        , selected = entry.space == session.space
                        , counts = entry.counts
                        , hint =
                            if served then
                                Nothing

                            else
                                Just (Maybe.withDefault "Add it to console.spaces in the configuration to serve it." entry.hint)
                        , listed = True
                        }
                    )

        missing =
            session.spaces
                |> List.filter (\name -> not (List.any (\entry -> entry.space == name) fromList))
                |> List.map
                    (\name ->
                        { space = name
                        , served = True
                        , selected = name == session.space
                        , counts = Nothing
                        , hint = Nothing
                        , listed = listed
                        }
                    )

        all =
            fromList ++ missing
    in
    if listed then
        List.sortBy .space (List.filter .served all)
            ++ List.sortBy .space (List.filter (not << .served) all)

    else
        -- No list: the served spaces in the session's order, as before.
        missing


{-| The counts of a space, or "counts not available".
-}
countsText : Maybe SpaceCounts -> String
countsText counts =
    case counts of
        Just c ->
            String.fromInt c.runs
                ++ " runs · "
                ++ String.fromInt c.waiting
                ++ " waiting · "
                ++ String.fromInt c.failed
                ++ " failed · "
                ++ String.fromInt c.deliveries
                ++ " deliveries"
                ++ (case c.lastActivity of
                        Just at ->
                            " · last " ++ at

                        Nothing ->
                            ""
                   )

        Nothing ->
            "counts not available"
