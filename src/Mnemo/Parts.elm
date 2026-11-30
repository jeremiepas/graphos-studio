module Mnemo.Parts exposing (inlineNotice, noticeText, statusBadge, viewNotice)

{-| The small parts the header, the run list and the graph view share: the badge
of a status, the banner of a failed read, and the inline notice of the note.
-}

import Html exposing (Html, div, span, text)
import Html.Attributes as A
import Mnemo.State exposing (Model, Msg(..), Notice)
import Mnemo.Status as Status
import Studio.DesignSystem.Components as UI


statusBadge : String -> Html Msg
statusBadge status =
    UI.badge (Status.toneKey (Status.tone status)) (Status.label status)


{-| A failed or partial read as a dismissible banner: its title names the route
and the failure kind, the full error text waits under Details, and Retry,
Dismiss and the copy action stay reachable. A dismissed `(route, detail)` pair
stays hidden until the same route fails with a different error text.
-}
viewNotice : Model -> Notice -> Html Msg
viewNotice model notice =
    if List.member ( notice.route, notice.detail ) model.dismissed then
        text ""

    else
        UI.banner
            { level = notice.level
            , title = notice.title
            , details = notice.detail
            , showDetails = List.member notice.route model.noticeDetailsOpen
            , onToggleDetails = ToggleNoticeDetails notice.route
            , onCopy = CopyDetail notice.detail
            , onRetry = Retry
            , onDismiss = DismissNotice notice.route notice.detail
            }


{-| A short status line for the note, which is a write rather than a read: the
saving message and a refused save keep their Retry without becoming a banner.
-}
inlineNotice : String -> String -> Html Msg
inlineNotice level message =
    div [ A.class level ]
        [ span [] [ text message ]
        , UI.btn { label = "Retry", enabled = True, onPress = Retry }
        ]


{-| A plain status line with no control: what a write or a read of the proposal
and thread views answered, where the control that retries is elsewhere.
-}
noticeText : String -> String -> Html Msg
noticeText level message =
    div [ A.class level ] [ span [] [ text message ] ]
