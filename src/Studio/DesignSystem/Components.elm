module Studio.DesignSystem.Components exposing
    ( badge
    , banner
    , btn
    , btnDanger
    , btnPrimary
    , checkbox
    , copyButton
    , dialog
    , emptyState
    , field
    , iconButton
    , navItem
    , panel
    , secretInput
    , segmented
    , selectInput
    , slider
    , textArea
    , textInput
    , toast
    )

{-| The studio component library (`studio-design-system`): interactive
elements compose these, never raw styled HTML. All styling comes from the
Tokens-generated stylesheet classes.
-}

import Html exposing (Html, button, code, div, input, label, option, select, span, text, textarea)
import Html.Attributes as A
import Html.Events as Ev
import Json.Decode as D



-- BUTTONS


btnBase : String -> { label : String, enabled : Bool, onPress : msg } -> Html msg
btnBase cls cfg =
    button
        [ A.class cls
        , A.disabled (not cfg.enabled)
        , Ev.onClick cfg.onPress
        ]
        [ text cfg.label ]


btn : { label : String, enabled : Bool, onPress : msg } -> Html msg
btn =
    btnBase "btn"


btnPrimary : { label : String, enabled : Bool, onPress : msg } -> Html msg
btnPrimary =
    btnBase "btn btn-primary"


btnDanger : { label : String, enabled : Bool, onPress : msg } -> Html msg
btnDanger =
    btnBase "btn btn-danger"



-- FORM ELEMENTS


field : String -> Html msg -> Html msg
field labelText control =
    div []
        [ label [ A.class "field-label" ] [ text labelText ]
        , control
        ]


{-| A text input whose value is not shown (an API token).
-}
secretInput : { value : String, placeholder : String, onInput : String -> msg } -> Html msg
secretInput cfg =
    input
        [ A.class "input"
        , A.type_ "password"
        , A.attribute "autocomplete" "off"
        , A.value cfg.value
        , A.placeholder cfg.placeholder
        , Ev.onInput cfg.onInput
        ]
        []


textInput : { value : String, placeholder : String, onInput : String -> msg } -> Html msg
textInput cfg =
    input
        [ A.class "input"
        , A.type_ "text"
        , A.value cfg.value
        , A.placeholder cfg.placeholder
        , Ev.onInput cfg.onInput
        ]
        []


{-| A multi-line text field, styled as `textInput`.
-}
textArea : { value : String, placeholder : String, rows : Int, onInput : String -> msg } -> Html msg
textArea cfg =
    textarea
        [ A.class "input"
        , A.rows cfg.rows
        , A.value cfg.value
        , A.placeholder cfg.placeholder
        , Ev.onInput cfg.onInput
        ]
        []


selectInput : { value : String, options : List ( String, String ), onSelect : String -> msg } -> Html msg
selectInput cfg =
    select
        [ A.class "select", Ev.onInput cfg.onSelect ]
        (List.map
            (\( v, lbl ) ->
                option [ A.value v, A.selected (v == cfg.value) ] [ text lbl ]
            )
            cfg.options
        )


{-| A labelled check box (a served space, a switch): a real input, so keyboard
focus and the space key come for free.
-}
checkbox : { label : String, checked : Bool, onToggle : Bool -> msg } -> Html msg
checkbox cfg =
    label [ A.class "checkbox" ]
        [ input
            [ A.type_ "checkbox"
            , A.checked cfg.checked
            , Ev.onCheck cfg.onToggle
            ]
            []
        , span [] [ text cfg.label ]
        ]


slider : { min : Int, max : Int, value : Int, onChange : Int -> msg } -> Html msg
slider cfg =
    input
        [ A.class "slider"
        , A.type_ "range"
        , A.min (String.fromInt cfg.min)
        , A.max (String.fromInt cfg.max)
        , A.value (String.fromInt cfg.value)
        , Ev.onInput (\s -> cfg.onChange (Maybe.withDefault cfg.value (String.toInt s)))
        ]
        []



-- CONTAINERS


panel : String -> List (Html msg) -> Html msg
panel title children =
    div [ A.class "panel" ]
        (div [ A.class "panel-title" ] [ text title ] :: children)


badge : String -> String -> Html msg
badge variant content =
    span
        [ A.class
            (case variant of
                "accent" ->
                    "badge badge-accent"

                "danger" ->
                    "badge badge-danger"

                "success" ->
                    "badge badge-success"

                "warning" ->
                    "badge badge-warning"

                "muted" ->
                    "badge badge-muted"

                _ ->
                    "badge"
            )
        ]
        [ text content ]


{-| A navigation item (a space, a run): a real button, so keyboard focus and
activation come for free, and the selected one is marked for sighted and
assistive users alike.
-}
navItem : { label : String, selected : Bool, onPress : msg } -> Html msg
navItem cfg =
    button
        [ A.class
            ("list-item nav-item"
                ++ (if cfg.selected then
                        " nav-item-selected"

                    else
                        ""
                   )
            )
        , A.type_ "button"
        , A.attribute "aria-current"
            (if cfg.selected then
                "true"

             else
                "false"
            )
        , Ev.onClick cfg.onPress
        ]
        [ text cfg.label ]


emptyState : String -> Html msg
emptyState message =
    div [ A.class "empty-state" ] [ text message ]



-- DIALOG (Escape cancels, Enter confirms, focus trapped, returns on close)


dialog :
    { title : String
    , body : List (Html msg)
    , confirmLabel : String
    , onConfirm : msg
    , onCancel : msg
    , onTab : msg
    , onShiftTab : msg
    , destructive : Bool
    }
    -> Html msg
dialog cfg =
    let
        typingOf : String -> Bool
        typingOf tag =
            tag == "INPUT" || tag == "TEXTAREA" || tag == "SELECT"

        keyHandler =
            -- Activation + stop dispatch. Tab / Shift+Tab are dispatched here so
            -- Main can move to the next stop through Studio.DialogFocus.tabStops
            -- (moveFocus with the matching selector); native Tab is prevented by
            -- the JS focus-trap glue so focus never escapes the modal. Enter
            -- confirms and Escape cancels. Text-entry widgets still let Enter
            -- insert a newline (Enter is only trapped when not typing).
            Ev.on "keydown"
                (D.map2
                    (\key tag -> ( key, tag ))
                    (D.field "key" D.string)
                    (D.oneOf [ D.at [ "target", "tagName" ] D.string, D.succeed "" ])
                    |> D.andThen
                        (\( key, tag ) ->
                            case key of
                                "Escape" ->
                                    D.succeed cfg.onCancel

                                "Enter" ->
                                    if not (typingOf tag) then
                                        D.succeed cfg.onConfirm

                                    else
                                        D.fail "unhandled"

                                "Shift+Tab" ->
                                    D.succeed cfg.onShiftTab

                                "Tab" ->
                                    D.succeed cfg.onTab

                                _ ->
                                    D.fail "unhandled"
                        )
                )

        confirmClass =
            if cfg.destructive then
                "btn btn-danger"

            else
                "btn btn-primary"
    in
    div [ A.class "dialog-backdrop" ]
        [ div
            [ A.class "dialog"
            , A.tabindex 0
            , A.id "studio-dialog"
            , keyHandler
            ]
            (div [ A.class "dialog-title" ] [ text cfg.title ]
                :: cfg.body
                ++ [ div [ A.class "dialog-actions" ]
                        [ btnBase "btn btn-cancel" { label = "Cancel", enabled = True, onPress = cfg.onCancel }
                        , btnBase confirmClass { label = cfg.confirmLabel, enabled = True, onPress = cfg.onConfirm }
                        ]
                   ]
            )
        ]



-- TOASTS


toast : { level : String, message : String } -> Html msg
toast cfg =
    div
        [ A.class
            (case cfg.level of
                "error" ->
                    "toast toast-error"

                "success" ->
                    "toast toast-success"

                _ ->
                    "toast"
            )
        ]
        [ text cfg.message ]



-- BANNERS (a dismissible notice for the Mnemo page)


banner :
    { level : String
    , title : String
    , details : String
    , showDetails : Bool
    , onToggleDetails : msg
    , onCopy : msg
    , onRetry : msg
    , onDismiss : msg
    }
    -> Html msg
banner cfg =
    let
        cls =
            case cfg.level of
                "error" ->
                    "banner banner-error"

                "warning" ->
                    "banner banner-warning"

                _ ->
                    "banner banner-info"

        role =
            if cfg.level == "error" then
                "alert"

            else
                "status"
    in
    div [ A.class cls, A.attribute "role" role ]
        [ div [ A.class "banner-inner" ]
            [ div [ A.class "banner-head" ]
                [ span [ A.class "banner-title" ] [ text cfg.title ] ]
            , div [ A.class "banner-actions" ]
                [ iconButton
                    { icon = "▾"
                    , label = "Show the details"
                    , enabled = True
                    , onPress = cfg.onToggleDetails
                    }
                , copyButton
                    { value = cfg.details
                    , label = "Copy the details"
                    , onPress = cfg.onCopy
                    }
                , iconButton
                    { icon = "↻"
                    , label = "Retry"
                    , enabled = True
                    , onPress = cfg.onRetry
                    }
                , iconButton
                    { icon = "✕"
                    , label = "Dismiss the notice"
                    , enabled = True
                    , onPress = cfg.onDismiss
                    }
                ]
            , detailsBlock cfg
            ]
        ]


detailsBlock :
    { level : String
    , title : String
    , details : String
    , showDetails : Bool
    , onToggleDetails : msg
    , onCopy : msg
    , onRetry : msg
    , onDismiss : msg
    }
    -> Html msg
detailsBlock cfg =
    if cfg.showDetails then
        div [ A.class "banner-details" ]
            [ code [ A.class "banner-details-text" ] [ text cfg.details ] ]

    else
        div [ A.class "banner-details-hidden" ] []



-- SEGMENTED FILTER (all / running / waiting / failed / passed)


segmented :
    { value : String
    , options : List ( String, String )
    , onSelect : String -> msg
    }
    -> Html msg
segmented cfg =
    div [ A.class "segmented" ]
        (List.map
            (\( v, label ) ->
                button
                    [ A.class
                        ("segmented-button"
                            ++ (if v == cfg.value then
                                    " segmented-button-active"

                                else
                                    ""
                               )
                        )
                    , A.type_ "button"
                    , A.attribute "aria-pressed"
                        (if v == cfg.value then
                            "true"

                         else
                            "false"
                        )
                    , Ev.onClick (cfg.onSelect v)
                    ]
                    [ text label ]
            )
            cfg.options
        )



-- ICON BUTTON (an element with only an icon and an accessible label)


iconButton : { icon : String, label : String, enabled : Bool, onPress : msg } -> Html msg
iconButton cfg =
    button
        [ A.class "icon-button"
        , A.type_ "button"
        , A.disabled (not cfg.enabled)
        , A.attribute "aria-label" cfg.label
        , Ev.onClick cfg.onPress
        ]
        [ text cfg.icon ]



-- COPY BUTTON (copies a value to the clipboard through the copy port)


copyButton : { value : String, label : String, onPress : msg } -> Html msg
copyButton cfg =
    button
        [ A.class "copy-button"
        , A.type_ "button"
        , A.attribute "aria-label" cfg.label
        , A.attribute "title" cfg.label
        , Ev.onClick cfg.onPress
        ]
        [ text "⧉" ]
