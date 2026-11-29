module Mnemo.Parts exposing (notice, statusBadge)

{-| Two small parts the header, the run list and the graph view share: the badge
of a status and a notice with its retry.
-}

import Html exposing (Html, div, span, text)
import Html.Attributes as A
import Mnemo.State exposing (Msg(..))
import Mnemo.Status as Status
import Studio.DesignSystem.Components as UI


statusBadge : String -> Html Msg
statusBadge status =
    UI.badge (Status.toneKey (Status.tone status)) (Status.label status)


notice : String -> String -> Html Msg
notice level message =
    div [ A.class level ]
        [ span [] [ text message ]
        , UI.btn { label = "Retry", enabled = True, onPress = Retry }
        ]
