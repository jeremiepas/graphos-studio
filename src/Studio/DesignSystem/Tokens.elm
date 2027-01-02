module Studio.DesignSystem.Tokens exposing
    ( Theme(..)
    , Tokens
    , defaultGroupColor
    , harmonize
    , stylesheet
    , themeFromString
    , themeToString
    , tokens
    )

{-| The single source of truth for the studio's visual language
(`studio-design-system`): every color, size and radius in the app comes from
this module — literal values anywhere else fail the lint gate. The stylesheet
is generated from the token record, so tokens and CSS cannot drift.
-}

-- THEME


type Theme
    = Light
    | Dark


{-| Default color offered for a newly created group.
-}
defaultGroupColor : String
defaultGroupColor =
    "#e8833a"


themeToString : Theme -> String
themeToString t =
    case t of
        Light ->
            "light"

        Dark ->
            "dark"


themeFromString : String -> Theme
themeFromString s =
    if s == "dark" then
        Dark

    else
        Light



-- TOKENS


type alias Tokens =
    { -- color roles
      bg : String
    , surface : String
    , surfaceAlt : String
    , text : String
    , textMuted : String
    , accent : String
    , accentText : String
    , danger : String
    , warning : String
    , success : String
    , border : String
    , focus : String

    -- graph canvas roles
    , canvasBg : String
    , canvasEdge : String
    , canvasLabel : String
    , canvasDim : String

    -- type scale (px)
    , fontXs : Int
    , fontSm : Int
    , fontMd : Int
    , fontLg : Int
    , fontXl : Int

    -- spacing scale (px)
    , s1 : Int
    , s2 : Int
    , s3 : Int
    , s4 : Int
    , s6 : Int
    , s8 : Int

    -- radii / elevation
    , radiusSm : Int
    , radiusMd : Int
    , shadow : String
    }


tokens : Theme -> Tokens
tokens theme =
    case theme of
        Light ->
            { bg = "#f6f7f9"
            , surface = "#ffffff"
            , surfaceAlt = "#eef0f3"
            , text = "#1a1d21"
            , textMuted = "#5c6470"
            , accent = "#2563eb"
            , accentText = "#ffffff"
            , danger = "#dc2626"
            , warning = "#b45309"
            , success = "#15803d"
            , border = "#d8dce2"
            , focus = "#93b4f5"
            , canvasBg = "#fdfdfe"
            , canvasEdge = "#c3c9d2"
            , canvasLabel = "#33383f"
            , canvasDim = "#e3e6ea"
            , fontXs = 11
            , fontSm = 12
            , fontMd = 14
            , fontLg = 16
            , fontXl = 20
            , s1 = 4
            , s2 = 8
            , s3 = 12
            , s4 = 16
            , s6 = 24
            , s8 = 32
            , radiusSm = 4
            , radiusMd = 8
            , shadow = "0 4px 16px rgba(16,20,28,0.14)"
            }

        Dark ->
            { bg = "#12151a"
            , surface = "#1b1f26"
            , surfaceAlt = "#242933"
            , text = "#e6e9ee"
            , textMuted = "#9aa3b0"
            , accent = "#5b8def"
            , accentText = "#0d1117"
            , danger = "#f0555f"
            , warning = "#e5a03c"
            , success = "#3fbf6f"
            , border = "#323945"
            , focus = "#3d5a99"
            , canvasBg = "#0e1116"
            , canvasEdge = "#3a4150"
            , canvasLabel = "#c9cfd8"
            , canvasDim = "#232833"
            , fontXs = 11
            , fontSm = 12
            , fontMd = 14
            , fontLg = 16
            , fontXl = 20
            , s1 = 4
            , s2 = 8
            , s3 = 12
            , s4 = 16
            , s6 = 24
            , s8 = 32
            , radiusSm = 4
            , radiusMd = 8
            , shadow = "0 4px 16px rgba(0,0,0,0.45)"
            }



-- COMMUNITY COLOR HARMONIZATION
--
-- Community colors arrive as arbitrary hex/hsl from the export; clamp their
-- lightness into a band that keeps contrast against the theme canvas.


harmonize : Theme -> String -> String
harmonize theme color =
    case parseHex color of
        Nothing ->
            -- hsl()/named colors pass through — the synthesized palette is
            -- already in-band.
            color

        Just ( r, g, b ) ->
            let
                ( h, s, l ) =
                    rgbToHsl r g b

                clamped =
                    case theme of
                        Dark ->
                            clamp 0.45 0.72 l

                        Light ->
                            clamp 0.3 0.62 l
            in
            hslString h s clamped


parseHex : String -> Maybe ( Int, Int, Int )
parseHex color =
    let
        hex =
            if String.startsWith "#" color then
                String.dropLeft 1 color

            else
                color

        channel i =
            hexPair (String.slice (i * 2) (i * 2 + 2) hex)
    in
    if String.length hex == 6 then
        Maybe.map3 (\r g b -> ( r, g, b )) (channel 0) (channel 1) (channel 2)

    else
        Nothing


hexPair : String -> Maybe Int
hexPair s =
    let
        digit c =
            String.indexes (String.fromChar (Char.toLower c)) "0123456789abcdef"
                |> List.head
    in
    case String.toList s of
        [ a, b ] ->
            Maybe.map2 (\x y -> x * 16 + y) (digit a) (digit b)

        _ ->
            Nothing


rgbToHsl : Int -> Int -> Int -> ( Float, Float, Float )
rgbToHsl ri gi bi =
    let
        r =
            toFloat ri / 255

        g =
            toFloat gi / 255

        b =
            toFloat bi / 255

        maxC =
            max r (max g b)

        minC =
            min r (min g b)

        l =
            (maxC + minC) / 2

        d =
            maxC - minC

        s =
            if d == 0 then
                0

            else
                d / (1 - abs (2 * l - 1))

        h =
            if d == 0 then
                0

            else if maxC == r then
                60 * fmod ((g - b) / d) 6

            else if maxC == g then
                60 * ((b - r) / d + 2)

            else
                60 * ((r - g) / d + 4)
    in
    ( if h < 0 then
        h + 360

      else
        h
    , s
    , l
    )


fmod : Float -> Float -> Float
fmod a m =
    a - m * toFloat (floor (a / m))


hslString : Float -> Float -> Float -> String
hslString h s l =
    "hsl("
        ++ String.fromInt (round h)
        ++ ","
        ++ String.fromInt (round (s * 100))
        ++ "%,"
        ++ String.fromInt (round (l * 100))
        ++ "%)"



-- STYLESHEET (generated from tokens — the only CSS in the app)


px : Int -> String
px n =
    String.fromInt n ++ "px"


stylesheet : Theme -> String
stylesheet theme =
    let
        t =
            tokens theme

        rule selector body =
            selector ++ "{" ++ body ++ "}"
    in
    String.join "\n"
        [ rule "*" "box-sizing:border-box;margin:0"
        , rule "html,body,#app"
            ("height:100%;font-family:'Inter','Segoe UI',system-ui,sans-serif;font-size:"
                ++ px t.fontMd
                ++ ";background:"
                ++ t.bg
                ++ ";color:"
                ++ t.text
            )
        , rule ".studio-shell" "display:flex;flex-direction:column;height:100%"
        , rule ".studio-topbar"
            ("display:flex;align-items:center;gap:" ++ px t.s3 ++ ";padding:" ++ px t.s2 ++ " " ++ px t.s4 ++ ";background:" ++ t.surface ++ ";border-bottom:1px solid " ++ t.border)
        , rule ".studio-main" "display:flex;flex:1;min-height:0"
        , rule ".studio-sidebar"
            ("width:320px;min-width:320px;overflow-y:auto;background:" ++ t.surface ++ ";border-right:1px solid " ++ t.border ++ ";padding:" ++ px t.s3)
        , rule ".studio-canvas" ("flex:1;position:relative;background:" ++ t.canvasBg)
        , rule "#graph-canvas" "position:absolute;inset:0"
        , rule ".studio-detail"
            ("width:340px;min-width:340px;overflow-y:auto;background:" ++ t.surface ++ ";border-left:1px solid " ++ t.border ++ ";padding:" ++ px t.s3)

        -- breadcrumb
        , rule ".crumbs" ("display:flex;align-items:center;gap:" ++ px t.s1 ++ ";font-size:" ++ px t.fontSm ++ ";flex-wrap:nowrap;white-space:nowrap;overflow:hidden")
        , rule ".crumb-link" ("color:" ++ t.accent ++ ";cursor:pointer;background:none;border:none;font-size:" ++ px t.fontSm ++ ";padding:0")
        , rule ".crumb-link:hover" "text-decoration:underline"
        , rule ".crumb-current" ("color:" ++ t.text ++ ";max-width:260px;overflow:hidden;text-overflow:ellipsis")
        , rule ".crumb-sep" ("color:" ++ t.textMuted)

        -- components
        , rule ".btn"
            ("display:inline-flex;align-items:center;gap:" ++ px t.s1 ++ ";padding:" ++ px t.s1 ++ " " ++ px t.s3 ++ ";border-radius:" ++ px t.radiusSm ++ ";border:1px solid " ++ t.border ++ ";background:" ++ t.surfaceAlt ++ ";color:" ++ t.text ++ ";cursor:pointer;font-size:" ++ px t.fontSm)
        , rule ".btn:hover:not(:disabled)" ("border-color:" ++ t.accent)
        , rule ".btn:disabled" "opacity:0.45;cursor:not-allowed"
        , rule ".btn:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")
        , rule ".btn-primary" ("background:" ++ t.accent ++ ";border-color:" ++ t.accent ++ ";color:" ++ t.accentText)
        , rule ".btn-danger" ("background:" ++ t.danger ++ ";border-color:" ++ t.danger ++ ";color:" ++ t.accentText)
        , rule ".input,.select"
            ("width:100%;padding:" ++ px t.s1 ++ " " ++ px t.s2 ++ ";border-radius:" ++ px t.radiusSm ++ ";border:1px solid " ++ t.border ++ ";background:" ++ t.bg ++ ";color:" ++ t.text ++ ";font-size:" ++ px t.fontSm)
        , rule ".input:focus,.select:focus" ("outline:2px solid " ++ t.focus ++ ";outline-offset:0")
        , rule ".slider" "width:100%"
        , rule ".panel"
            ("background:" ++ t.surface ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusMd ++ ";padding:" ++ px t.s3 ++ ";margin-bottom:" ++ px t.s3)
        , rule ".panel-title"
            ("font-size:" ++ px t.fontSm ++ ";font-weight:600;text-transform:uppercase;letter-spacing:0.04em;color:" ++ t.textMuted ++ ";margin-bottom:" ++ px t.s2)
        , rule ".field-label" ("display:block;font-size:" ++ px t.fontXs ++ ";color:" ++ t.textMuted ++ ";margin:" ++ px t.s2 ++ " 0 " ++ px t.s1)
        , rule ".badge"
            ("display:inline-block;padding:0 " ++ px t.s2 ++ ";border-radius:" ++ px t.radiusMd ++ ";font-size:" ++ px t.fontXs ++ ";background:" ++ t.surfaceAlt ++ ";color:" ++ t.textMuted ++ ";border:1px solid " ++ t.border)
        , rule ".badge-accent" ("background:" ++ t.accent ++ ";color:" ++ t.accentText ++ ";border-color:" ++ t.accent)
        , rule ".badge-danger" ("background:" ++ t.danger ++ ";color:" ++ t.accentText ++ ";border-color:" ++ t.danger)

        -- dialog
        , rule ".dialog-backdrop"
            "position:fixed;inset:0;background:rgba(0,0,0,0.5);display:flex;align-items:center;justify-content:center;z-index:40"
        , rule ".dialog"
            ("background:" ++ t.surface ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusMd ++ ";box-shadow:" ++ t.shadow ++ ";padding:" ++ px t.s4 ++ ";min-width:360px;max-width:520px")
        , rule ".dialog-title" ("font-size:" ++ px t.fontLg ++ ";font-weight:600;margin-bottom:" ++ px t.s3)
        , rule ".dialog-actions" ("display:flex;justify-content:flex-end;gap:" ++ px t.s2 ++ ";margin-top:" ++ px t.s4)

        -- toasts
        , rule ".toasts" ("position:fixed;bottom:" ++ px t.s4 ++ ";right:" ++ px t.s4 ++ ";display:flex;flex-direction:column;gap:" ++ px t.s2 ++ ";z-index:50")
        , rule ".toast"
            ("background:" ++ t.surface ++ ";border:1px solid " ++ t.border ++ ";border-left:3px solid " ++ t.accent ++ ";border-radius:" ++ px t.radiusSm ++ ";box-shadow:" ++ t.shadow ++ ";padding:" ++ px t.s2 ++ " " ++ px t.s3 ++ ";font-size:" ++ px t.fontSm ++ ";max-width:380px")
        , rule ".toast-error" ("border-left-color:" ++ t.danger)
        , rule ".toast-success" ("border-left-color:" ++ t.success)

        -- gallery
        , rule ".gallery"
            ("display:flex;flex-direction:column;gap:" ++ px t.s4 ++ ";padding:" ++ px t.s4 ++ ";overflow:auto;min-height:100%")
        , rule ".gallery-head"
            ("display:flex;align-items:baseline;gap:" ++ px t.s3 ++ ";margin-bottom:" ++ px t.s4)
        , rule ".gallery-head h2" ("font-size:" ++ px t.fontLg ++ ";margin:0")
        , rule ".gallery-grid"
            ("display:grid;grid-template-columns:repeat(auto-fill,minmax(320px,1fr));gap:" ++ px t.s3 ++ ";align-items:start")

        -- misc
        , rule ".empty-state" ("text-align:center;color:" ++ t.textMuted ++ ";padding:" ++ px t.s8 ++ " " ++ px t.s4)
        , rule ".muted" ("color:" ++ t.textMuted ++ ";font-size:" ++ px t.fontSm)
        , rule ".row" ("display:flex;align-items:center;gap:" ++ px t.s2)
        , rule ".spread" "display:flex;align-items:center;justify-content:space-between"
        , rule ".group-color-dot" ("width:12px;height:12px;border-radius:50%;display:inline-block;border:1px solid " ++ t.border)
        , rule ".drop-zone"
            ("border:2px dashed " ++ t.border ++ ";border-radius:" ++ px t.radiusMd ++ ";padding:" ++ px t.s8 ++ ";text-align:center;color:" ++ t.textMuted)
        , rule ".drop-zone-active" ("border-color:" ++ t.accent ++ ";color:" ++ t.accent)
        , rule ".kbd"
            ("font-family:monospace;font-size:" ++ px t.fontXs ++ ";background:" ++ t.surfaceAlt ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm ++ ";padding:0 " ++ px t.s1)
        , rule ".list-item"
            ("padding:" ++ px t.s1 ++ " " ++ px t.s2 ++ ";border-radius:" ++ px t.radiusSm ++ ";cursor:pointer;font-size:" ++ px t.fontSm)
        , rule ".list-item:hover" ("background:" ++ t.surfaceAlt)

        -- navigation (a space or a run is a real button)
        , rule ".nav-item" ("display:block;width:100%;text-align:left;background:none;border:1px solid transparent;color:" ++ t.text)
        , rule ".nav-item-selected" ("background:" ++ t.surfaceAlt ++ ";border-color:" ++ t.accent ++ ";border-left:3px solid " ++ t.accent ++ ";font-weight:600")
        , rule ".nav-item:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")
        , rule ".badge-success" ("background:" ++ t.success ++ ";color:" ++ t.accentText ++ ";border-color:" ++ t.success)
        , rule ".badge-warning" ("background:" ++ t.warning ++ ";color:" ++ t.accentText ++ ";border-color:" ++ t.warning)
        , rule ".badge-muted" ("background:" ++ t.surfaceAlt ++ ";color:" ++ t.textMuted ++ ";border-color:" ++ t.border)

        -- the Mnemo page
        , rule ".mnemo-shell" "display:flex;flex-direction:column;height:100%"
        , rule ".mnemo-header"
            ("display:flex;align-items:center;gap:" ++ px t.s3 ++ ";padding:" ++ px t.s2 ++ " " ++ px t.s4 ++ ";background:" ++ t.surface ++ ";border-bottom:1px solid " ++ t.border ++ ";flex-wrap:wrap")
        , rule ".mnemo-title" ("font-size:" ++ px t.fontLg ++ ";font-weight:600;margin-right:" ++ px t.s2)
        , rule ".mnemo-main" "display:flex;flex:1;min-height:0"
        , rule ".mnemo-spaces"
            ("width:240px;min-width:240px;overflow-y:auto;background:" ++ t.surface ++ ";border-right:1px solid " ++ t.border ++ ";padding:" ++ px t.s3)
        , rule ".mnemo-runs"
            ("width:420px;min-width:360px;overflow-y:auto;background:" ++ t.bg ++ ";border-right:1px solid " ++ t.border ++ ";padding:" ++ px t.s3)
        , rule ".mnemo-detail" ("flex:1;min-width:0;overflow:auto;background:" ++ t.canvasBg ++ ";padding:" ++ px t.s4)
        , rule ".mnemo-group" ("margin-bottom:" ++ px t.s4)
        , rule ".mnemo-group-title"
            ("font-size:" ++ px t.fontSm ++ ";font-weight:600;text-transform:uppercase;letter-spacing:0.04em;color:" ++ t.textMuted ++ ";margin-bottom:" ++ px t.s2)
        , rule ".mnemo-run"
            ("display:block;width:100%;text-align:left;cursor:pointer;background:" ++ t.surface ++ ";color:" ++ t.text ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusMd ++ ";padding:" ++ px t.s2 ++ " " ++ px t.s3 ++ ";margin-bottom:" ++ px t.s2 ++ ";font-size:" ++ px t.fontSm)
        , rule ".mnemo-run:hover" ("border-color:" ++ t.accent)
        , rule ".mnemo-run:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")
        , rule ".mnemo-run-selected" ("background:" ++ t.surfaceAlt ++ ";border-color:" ++ t.accent ++ ";border-left:3px solid " ++ t.accent)
        , rule ".mnemo-run-head" "display:flex;align-items:center;justify-content:space-between;gap:8px"
        , rule ".mnemo-run-title" ("font-weight:600;font-size:" ++ px t.fontSm ++ ";overflow:hidden;text-overflow:ellipsis;white-space:nowrap")
        , rule ".mnemo-run-meta" ("color:" ++ t.textMuted ++ ";font-size:" ++ px t.fontXs ++ ";margin-top:" ++ px t.s1)
        , rule ".mnemo-run-tokens" ("display:flex;gap:" ++ px t.s3 ++ ";font-size:" ++ px t.fontXs ++ ";margin-top:" ++ px t.s1)
        , rule ".mnemo-orchestrator" ("margin-bottom:" ++ px t.s4)
        , rule ".mnemo-heartbeats" ("margin-bottom:" ++ px t.s4)
        , rule ".mnemo-heartbeat-card"
            ("background:" ++ t.surface ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusMd ++ ";padding:" ++ px t.s2 ++ " " ++ px t.s3 ++ ";margin-top:" ++ px t.s2)
        , rule ".mnemo-heartbeat-card:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")
        , rule ".mnemo-heartbeats-not-served" ("font-size:" ++ px t.fontSm ++ ";color:" ++ t.textMuted)
        , rule ".mnemo-heartbeat-by" ("margin-bottom:" ++ px t.s2)
        , rule ".mnemo-heartbeat-controls" ("display:flex;flex-wrap:wrap;gap:" ++ px t.s2 ++ ";align-items:flex-start;margin-top:" ++ px t.s2)
        , rule ".mnemo-heartbeat-control" "display:flex;flex-direction:column;gap:2px"
        , rule ".mnemo-held-runs" ("margin-top:" ++ px t.s3)
        , rule ".mnemo-held-runs-scroll" "overflow:auto"
        , rule ".mnemo-held-table"
            ("width:100%;border-collapse:collapse;font-size:" ++ px t.fontXs ++ ";color:" ++ t.text)
        , rule ".mnemo-held-table th"
            ("text-align:left;padding:" ++ px t.s1 ++ " " ++ px t.s2 ++ ";border-bottom:1px solid " ++ t.border ++ ";color:" ++ t.textMuted ++ ";font-weight:600")
        , rule ".mnemo-held-table td"
            ("padding:" ++ px t.s1 ++ " " ++ px t.s2 ++ ";border-bottom:1px solid " ++ t.border)
        , rule ".mnemo-backlog-libraries" ("margin-top:" ++ px t.s4)
        , rule ".mnemo-library-candidates-scroll" "overflow:auto"
        , rule ".mnemo-library-candidates"
            ("width:100%;border-collapse:collapse;font-size:" ++ px t.fontXs ++ ";color:" ++ t.text)
        , rule ".mnemo-library-candidates th"
            ("text-align:left;padding:" ++ px t.s1 ++ " " ++ px t.s2 ++ ";border-bottom:1px solid " ++ t.border ++ ";color:" ++ t.textMuted ++ ";font-weight:600")
        , rule ".mnemo-library-candidates td"
            ("vertical-align:top;overflow-wrap:anywhere;padding:" ++ px t.s1 ++ " " ++ px t.s2 ++ ";border-bottom:1px solid " ++ t.border)
        , rule ".mnemo-held-row" "cursor:pointer"
        , rule ".mnemo-held-row:hover" ("background:" ++ t.surfaceAlt)
        , rule ".mnemo-held-row:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:-1px")
        , rule ".mnemo-deliveries" ("margin-bottom:" ++ px t.s4)
        , rule ".mnemo-deliveries-not-served" ("font-size:" ++ px t.fontSm ++ ";color:" ++ t.textMuted)
        , rule ".mnemo-delivery-row"
            ("display:block;width:100%;text-align:left;background:" ++ t.surface ++ ";color:" ++ t.text ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusMd ++ ";padding:" ++ px t.s2 ++ " " ++ px t.s3 ++ ";margin-top:" ++ px t.s2 ++ ";font-size:" ++ px t.fontSm)
        , rule ".mnemo-delivery-row-select"
            "display:block;width:100%;text-align:left;cursor:pointer;background:transparent;color:inherit;border:0;padding:0;font:inherit"
        , rule ".mnemo-delivery-row-select:hover .mnemo-run-title" ("color:" ++ t.accent ++ ";text-decoration:underline")
        , rule ".mnemo-delivery-row-select:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")

        -- the Backlog page (mnemo-backlog)
        , rule ".mnemo-backlog" ("display:flex;flex-direction:column;gap:" ++ px t.s3)
        , rule ".mnemo-backlog-head" ("display:flex;align-items:center;flex-wrap:wrap;gap:" ++ px t.s2)
        , rule ".mnemo-backlog-card" ("background:" ++ t.surface ++ ";color:" ++ t.text ++ ";border:1px solid " ++ t.border ++ ";border-left:3px solid " ++ t.accent ++ ";border-radius:" ++ px t.radiusMd ++ ";padding:" ++ px t.s3 ++ ";font-size:" ++ px t.fontSm ++ ";display:flex;flex-direction:column;gap:" ++ px t.s1)
        , rule ".mnemo-backlog-title" ("display:flex;align-items:center;flex-wrap:wrap;gap:" ++ px t.s2)
        , rule ".mnemo-backlog-blocked" ("color:" ++ t.danger)
        , rule ".mnemo-backlog-control" ("margin-top:" ++ px t.s2 ++ ";display:flex;flex-direction:column;align-items:flex-start;gap:" ++ px t.s1)
        , rule ".mnemo-backlog-actions" ("display:flex;gap:" ++ px t.s2)

        -- the To approve page (mnemo-to-approve)
        , rule ".mnemo-approvals" ("display:flex;flex-direction:column;gap:" ++ px t.s3)
        , rule ".mnemo-approvals-head" ("display:flex;align-items:center;gap:" ++ px t.s2)
        , rule ".mnemo-approval-card" ("background:" ++ t.surface ++ ";color:" ++ t.text ++ ";border:1px solid " ++ t.border ++ ";border-left:3px solid " ++ t.warning ++ ";border-radius:" ++ px t.radiusMd ++ ";padding:" ++ px t.s3 ++ ";font-size:" ++ px t.fontSm)
        , rule ".mnemo-approval-title" ("display:flex;align-items:center;flex-wrap:wrap;gap:" ++ px t.s2)
        , rule ".mnemo-approval-section" ("margin-top:" ++ px t.s2)
        , rule ".mnemo-approval-list" ("margin:" ++ px t.s1 ++ " 0;padding-left:" ++ px t.s4)
        , rule ".mnemo-approval-generated" ("display:flex;align-items:center;gap:" ++ px t.s2)
        , rule ".mnemo-unavailable" "font-style:italic"
        , rule ".mnemo-approval-control" ("margin-top:" ++ px t.s3 ++ ";display:flex;flex-direction:column;align-items:flex-start;gap:" ++ px t.s1)
        , rule ".mnemo-pr-link" ("color:" ++ t.accent ++ ";text-decoration:underline")
        , rule ".mnemo-pr-link:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")
        , rule ".mnemo-approval-summary"
            ("margin:" ++ px t.s1 ++ " 0;padding:" ++ px t.s2 ++ ";background:" ++ t.surfaceAlt ++ ";border:1px solid " ++ t.border ++ ";border-left:3px solid " ++ t.warning ++ ";border-radius:" ++ px t.radiusSm ++ ";font-size:" ++ px t.fontXs ++ ";color:" ++ t.text)
        , rule ".mnemo-summary-line" ("margin-top:" ++ px t.s1)
        , rule ".mnemo-summary-label" ("font-weight:600;color:" ++ t.textMuted ++ ";margin-top:" ++ px t.s1)
        , rule ".mnemo-summary-event" ("color:" ++ t.textMuted ++ ";margin-top:2px")
        , rule ".mnemo-summary-more summary" "cursor:pointer"
        , rule ".mnemo-space-entry" ("margin-bottom:" ++ px t.s1)
        , rule ".mnemo-space-unserved"
            ("padding:" ++ px t.s1 ++ " " ++ px t.s2 ++ ";border:1px dashed " ++ t.border ++ ";border-radius:" ++ px t.radiusSm ++ ";color:" ++ t.textMuted)
        , rule ".mnemo-delivery-row-selected" ("background:" ++ t.surfaceAlt ++ ";border-color:" ++ t.accent ++ ";border-left:3px solid " ++ t.accent)
        , rule ".mnemo-delivery-approvals" ("margin-top:" ++ px t.s1)
        , rule ".mnemo-delivery-approval" ("font-size:" ++ px t.fontXs ++ ";color:" ++ t.textMuted)
        , rule ".mnemo-delivery-approve-control" ("margin-top:" ++ px t.s1)
        , rule ".mnemo-delivery-board"
            ("margin-top:" ++ px t.s3 ++ ";padding:" ++ px t.s3 ++ ";background:" ++ t.surface ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusMd)
        , rule ".mnemo-delivery-steps" ("margin:" ++ px t.s2 ++ " 0")
        , rule ".mnemo-delivery-step"
            ("display:flex;flex-wrap:wrap;align-items:center;gap:" ++ px t.s1 ++ ";border-left:2px solid " ++ t.border ++ ";padding:" ++ px t.s1 ++ " " ++ px t.s2 ++ ";margin-bottom:" ++ px t.s1 ++ ";font-size:" ++ px t.fontSm ++ ";color:" ++ t.text)
        , rule ".mnemo-delivery-step-current" ("border-left-color:" ++ t.accent ++ ";font-weight:600")
        , rule ".mnemo-delivery-step-id" "font-weight:600"
        , rule ".mnemo-delivery-step-title" ("color:" ++ t.textMuted)
        , rule ".mnemo-delivery-events" ("margin-top:" ++ px t.s2)
        , rule ".mnemo-delivery-event" ("font-size:" ++ px t.fontXs ++ ";color:" ++ t.textMuted ++ ";margin-top:" ++ px t.s1)
        , rule ".mnemo-orchestrator-state" ("font-size:" ++ px t.fontSm ++ ";font-weight:600;color:" ++ t.text ++ ";margin-bottom:" ++ px t.s1)
        , rule ".mnemo-orchestrator-heartbeat" ("font-size:" ++ px t.fontSm ++ ";color:" ++ t.text)
        , rule ".mnemo-orchestrator-run"
            ("background:" ++ t.surface ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusMd ++ ";padding:" ++ px t.s2 ++ " " ++ px t.s3 ++ ";margin-top:" ++ px t.s2)
        , rule ".mnemo-orchestrator-badges" "display:inline-flex;align-items:center;gap:6px"
        , rule ".mnemo-orchestrator-reason" ("font-size:" ++ px t.fontSm ++ ";color:" ++ t.text ++ ";margin-top:" ++ px t.s1)
        , rule ".mnemo-orchestrator-log" ("font-size:" ++ px t.fontXs ++ ";color:" ++ t.textMuted ++ ";margin-top:" ++ px t.s1)
        , rule ".mnemo-detail-grid"
            ("display:grid;grid-template-columns:minmax(0,1fr);gap:" ++ px t.s4 ++ ";align-items:start")
        , rule ".mnemo-copy"
            ("font-family:monospace;background:" ++ t.surfaceAlt ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm ++ ";padding:0 " ++ px t.s1 ++ ";user-select:all")
        , rule ".mnemo-orchestrator-open" ("margin-top:" ++ px t.s2)
        , rule ".mnemo-notice"
            ("display:flex;align-items:center;gap:" ++ px t.s2 ++ ";padding:" ++ px t.s2 ++ " " ++ px t.s3 ++ ";margin-bottom:" ++ px t.s3 ++ ";background:" ++ t.surfaceAlt ++ ";border:1px solid " ++ t.border ++ ";border-left:3px solid " ++ t.warning ++ ";border-radius:" ++ px t.radiusSm ++ ";font-size:" ++ px t.fontSm)
        , rule ".mnemo-notice-error" ("border-left-color:" ++ t.danger)
        , rule ".mnemo-legend"
            ("display:flex;flex-wrap:wrap;align-items:center;gap:" ++ px t.s3 ++ ";margin-top:" ++ px t.s3 ++ ";font-size:" ++ px t.fontXs ++ ";color:" ++ t.textMuted)
        , rule ".mnemo-legend-item" ("display:inline-flex;align-items:center;gap:" ++ px t.s1)
        , rule ".mnemo-swatch"
            ("width:12px;height:12px;border-radius:50%;display:inline-block;border:1px solid " ++ t.border)
        , rule ".mnemo-swatch-implied"
            ("width:18px;height:0;border:0;border-top:2px dashed " ++ t.canvasEdge ++ ";border-radius:0")
        , rule ".mnemo-swatch-edge"
            ("width:18px;height:0;border:0;border-top:2px solid " ++ t.textMuted ++ ";border-radius:0")
        , rule ".mnemo-graph-layout"
            ("display:grid;grid-template-columns:minmax(0,1fr);gap:" ++ px t.s3 ++ ";align-items:start")
        , rule "@media (min-width: 1100px)" ".mnemo-graph-layout-split{grid-template-columns:minmax(480px,1fr) clamp(380px,32vw,520px)}"
        , rule ".mnemo-graph-main" "min-width:0"
        , rule ".mnemo-graph-side" "min-width:0"
        , rule ".mnemo-graph-scroll" "overflow:hidden"
        , rule ".mnemo-graph-viewport"
            ("position:relative;width:100%;min-height:240px;overflow:hidden;background:" ++ t.canvasBg ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusMd)
        , rule ".mnemo-graph-toolbar"
            ("display:flex;align-items:center;gap:" ++ px t.s1 ++ ";margin-bottom:" ++ px t.s2)
        , rule ".mnemo-graph"
            "display:block;cursor:grab;touch-action:none"
        , rule ".mnemo-graph:active" "cursor:grabbing"
        , rule ".mnemo-graph:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:2px")
        , rule ".mnemo-node" "cursor:default"
        , rule ".mnemo-node-clickable" "cursor:pointer"
        , rule ".mnemo-node:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:2px")

        -- notices (a dismissible banner for a failed read)
        , rule ".banner"
            ("display:flex;flex-direction:column;gap:" ++ px t.s1 ++ ";background:" ++ t.surface ++ ";border:1px solid " ++ t.border ++ ";border-left:4px solid " ++ t.accent ++ ";border-radius:" ++ px t.radiusMd ++ ";padding:" ++ px t.s2 ++ " " ++ px t.s3 ++ ";margin-bottom:" ++ px t.s3 ++ ";font-size:" ++ px t.fontSm)
        , rule ".banner-error" ("border-left-color:" ++ t.danger)
        , rule ".banner-warning" ("border-left-color:" ++ t.warning)
        , rule ".banner-info" ("border-left-color:" ++ t.accent)
        , rule ".banner-inner" ("display:flex;flex-direction:column;gap:" ++ px t.s1)
        , rule ".banner-head" ("display:flex;align-items:center;justify-content:space-between;gap:" ++ px t.s2)
        , rule ".banner-title" ("font-weight:600;color:" ++ t.text)
        , rule ".banner-actions" ("display:flex;align-items:center;gap:" ++ px t.s1)
        , rule ".banner-details" ("margin-top:" ++ px t.s1 ++ ";background:" ++ t.bg ++ ";border-radius:" ++ px t.radiusSm ++ ";padding:" ++ px t.s1 ++ " " ++ px t.s2)
        , rule ".banner-details-hidden" "display:none"
        , rule ".banner-details-text" ("font-family:monospace;font-size:" ++ px t.fontXs ++ ";color:" ++ t.textMuted ++ ";white-space:pre-wrap;word-break:break-word")

        -- status filter (all / running / waiting / failed / passed)
        , rule ".segmented"
            ("display:inline-flex;align-items:center;gap:" ++ px t.s1 ++ ";background:" ++ t.bg ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusMd ++ ";padding:" ++ px t.s1)
        , rule ".segmented-button"
            ("background:none;border:1px solid transparent;color:" ++ t.text ++ ";cursor:pointer;font-size:" ++ px t.fontXs ++ ";padding:" ++ px t.s1 ++ " " ++ px t.s2 ++ ";border-radius:" ++ px t.radiusSm ++ ";font-weight:600")
        , rule ".segmented-button:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")
        , rule ".segmented-button-active" ("background:" ++ t.accent ++ ";border-color:" ++ t.accent ++ ";color:" ++ t.accentText)
        , rule ".checkbox" ("display:flex;align-items:center;gap:" ++ px t.s2 ++ ";font-size:" ++ px t.fontSm ++ ";color:" ++ t.text ++ ";cursor:pointer")
        , rule ".checkbox input:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")

        -- the configuration editor (mnemo-config-editor)
        , rule ".mnemo-config" ("display:flex;flex-direction:column;gap:" ++ px t.s4)
        , rule ".mnemo-config-bar" ("display:flex;align-items:center;gap:" ++ px t.s3 ++ ";flex-wrap:wrap")
        , rule ".mnemo-config-section" ("margin-bottom:" ++ px t.s4)
        , rule ".mnemo-config-record" ("border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusMd ++ ";background:" ++ t.surface ++ ";padding:" ++ px t.s3 ++ ";margin-bottom:" ++ px t.s3)
        , rule ".mnemo-config-leaf" ("display:grid;grid-template-columns:minmax(0,14rem) minmax(0,1fr);gap:" ++ px t.s3 ++ ";align-items:start;padding:" ++ px t.s2 ++ " 0;border-top:1px solid " ++ t.border)
        , rule ".mnemo-config-key" ("font-family:monospace;font-size:" ++ px t.fontSm ++ ";color:" ++ t.text ++ ";word-break:break-word")
        , rule ".mnemo-config-meta" ("display:flex;align-items:center;flex-wrap:wrap;gap:" ++ px t.s2 ++ ";font-size:" ++ px t.fontXs ++ ";color:" ++ t.textMuted ++ ";margin-top:" ++ px t.s1)
        , rule ".mnemo-config-value" ("font-family:monospace;font-size:" ++ px t.fontSm ++ ";white-space:pre-wrap;word-break:break-word")
        , rule ".mnemo-config-error" ("color:" ++ t.danger ++ ";font-size:" ++ px t.fontXs ++ ";margin-top:" ++ px t.s1)
        , rule ".mnemo-config-removed" ("opacity:0.6;border-color:" ++ t.danger)
        , rule ".mnemo-config-added" ("border-left:3px solid " ++ t.accent)
        , rule ".mnemo-config-add" ("border:1px dashed " ++ t.border ++ ";border-radius:" ++ px t.radiusMd ++ ";padding:" ++ px t.s3 ++ ";display:flex;flex-direction:column;gap:" ++ px t.s2)
        , rule ".mnemo-config-changed" ("border-left:3px solid " ++ t.accent ++ ";padding-left:" ++ px t.s2)
        , rule ".mnemo-config-diff" ("font-family:monospace;font-size:" ++ px t.fontXs ++ ";background:" ++ t.surfaceAlt ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm ++ ";padding:" ++ px t.s2 ++ ";max-height:24rem;overflow:auto;white-space:pre")
        , rule ".mnemo-config-actions" ("display:flex;align-items:center;gap:" ++ px t.s2 ++ ";flex-wrap:wrap;position:sticky;bottom:0;background:" ++ t.canvasBg ++ ";padding:" ++ px t.s2 ++ " 0")

        -- icon-only buttons (details, retry, dismiss) and the copy button
        , rule ".icon-button,.copy-button"
            ("display:inline-flex;align-items:center;justify-content:center;gap:" ++ px t.s1 ++ ";background:" ++ t.surfaceAlt ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm ++ ";cursor:pointer;font-size:" ++ px t.fontSm ++ ";color:" ++ t.text ++ ";min-width:" ++ px t.s3 ++ ";height:" ++ px t.s3)
        , rule ".icon-button:hover,.copy-button:hover" ("border-color:" ++ t.accent)
        , rule ".icon-button:focus-visible,.copy-button:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")
        , rule ".icon-button:disabled,.copy-button:disabled" "opacity:0.45;cursor:not-allowed"
        , rule ".mnemo-detail-title" ("font-size:" ++ px t.fontLg ++ ";font-weight:600;margin-bottom:" ++ px t.s2)
        , rule ".mnemo-thread" ("margin-top:" ++ px t.s4)
        , rule ".mnemo-thread-steps" ("margin:" ++ px t.s2 ++ " 0")
        , rule ".mnemo-thread-step"
            ("border-left:2px solid " ++ t.border ++ ";padding:" ++ px t.s1 ++ " " ++ px t.s2 ++ ";margin-bottom:" ++ px t.s1)
        , rule ".mnemo-thread-step-id" ("font-weight:600;font-size:" ++ px t.fontSm ++ ";color:" ++ t.text)
        , rule ".mnemo-thread-status" ("color:" ++ t.textMuted ++ ";font-size:" ++ px t.fontXs)
        , rule ".mnemo-thread-waiting" ("font-weight:600;color:" ++ t.text)
        , rule ".mnemo-thread-ask"
            ("margin-top:" ++ px t.s1 ++ ";padding:" ++ px t.s2 ++ ";background:" ++ t.surfaceAlt)
        , rule ".mnemo-thread-ask-text" ("font-size:" ++ px t.fontSm ++ ";color:" ++ t.text)
        , rule ".mnemo-thread-controls" ("margin-top:" ++ px t.s1)
        , rule ".mnemo-thread-action" ("margin-top:" ++ px t.s2)
        , rule ".mnemo-thread-text"
            ("margin-top:" ++ px t.s2 ++ ";padding:" ++ px t.s2 ++ ";border:1px solid " ++ t.border ++ ";background:" ++ t.canvasBg)
        , rule ".mnemo-thread-body" ("font-size:" ++ px t.fontSm ++ ";margin-top:" ++ px t.s1 ++ ";white-space:pre-wrap")

        -- mnemo-step-run-actions: the step run's output, its trace link and the reruns
        , rule ".mnemo-step-section" ("margin-top:" ++ px t.s2)
        , rule ".mnemo-step-output-head" ("display:flex;align-items:center;gap:" ++ px t.s1)
        , rule ".mnemo-step-output"
            ("font-family:monospace;font-size:" ++ px t.fontXs ++ ";white-space:pre;overflow:auto;max-height:16rem;max-width:100%;margin:" ++ px t.s1 ++ " 0 0;padding:" ++ px t.s2 ++ ";background:" ++ t.canvasBg ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm)
        , rule ".mnemo-step-output:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")
        , rule ".mnemo-step-trace" ("display:flex;flex-wrap:wrap;align-items:baseline;gap:" ++ px t.s1)
        , rule ".mnemo-step-trace a:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")

        -- mnemo-node-inspector: the inspector, its rows and the progress bar
        , rule ".mnemo-inspector" "min-width:0"

        -- mnemo-node-chat: the chat of the open node, under the graph
        , rule ".mnemo-chat" ("margin-top:" ++ px t.s3 ++ ";min-width:0")
        , rule ".mnemo-chat-head" ("display:flex;align-items:center;flex-wrap:wrap;gap:" ++ px t.s2 ++ ";margin-bottom:" ++ px t.s2)
        , rule ".mnemo-chat-title" "margin:0"
        , rule ".mnemo-chat-count" "margin-left:auto"
        , rule ".mnemo-chat-wrap" "position:relative"
        , rule ".mnemo-chat-scroll"
            ("max-height:70vh;overflow:auto;display:flex;flex-direction:column;gap:" ++ px t.s2 ++ ";padding:" ++ px t.s2 ++ ";background:" ++ t.canvasBg ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm)
        , rule ".mnemo-chat-scroll:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")
        , rule ".mnemo-chat-note" ("margin:" ++ px t.s1 ++ " 0;font-size:" ++ px t.fontSm)
        , rule ".mnemo-chat-notice" ("display:flex;align-items:center;gap:" ++ px t.s2)
        , rule ".mnemo-chat-bubble" ("max-width:80%;padding:" ++ px t.s2 ++ " " ++ px t.s3 ++ ";border-radius:" ++ px t.radiusMd ++ ";border:1px solid " ++ t.border)
        , rule ".mnemo-chat-user" ("align-self:flex-end;background:" ++ t.surfaceAlt)
        , rule ".mnemo-chat-assistant" ("align-self:flex-start;background:" ++ t.surface)
        , rule ".mnemo-chat-who" ("display:flex;align-items:center;gap:" ++ px t.s1 ++ ";font-size:" ++ px t.fontXs)
        , rule ".mnemo-chat-text" ("white-space:pre-wrap;overflow-wrap:anywhere;font-size:" ++ px t.fontSm)
        , rule ".mnemo-chat-thinking" ("align-self:flex-start;max-width:80%;font-size:" ++ px t.fontSm ++ ";color:" ++ t.textMuted)
        , rule ".mnemo-chat-card" ("border:1px solid " ++ t.border ++ ";border-left:3px solid " ++ t.accent ++ ";border-radius:" ++ px t.radiusSm ++ ";background:" ++ t.surface ++ ";padding:" ++ px t.s2)
        , rule ".mnemo-chat-tool" "font-family:monospace;font-weight:600"
        , rule ".mnemo-chat-pre"
            ("font-family:monospace;font-size:" ++ px t.fontXs ++ ";white-space:pre-wrap;overflow-wrap:anywhere;overflow:auto;max-height:16rem;margin:" ++ px t.s1 ++ " 0 0;padding:" ++ px t.s2 ++ ";background:" ++ t.canvasBg ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm)
        , rule ".mnemo-chat-result" ("margin-top:" ++ px t.s1 ++ ";font-size:" ++ px t.fontSm)
        , rule ".mnemo-chat-result-error" ("color:" ++ t.danger)
        , rule ".mnemo-chat-marker" ("text-align:center;font-size:" ++ px t.fontXs)
        , rule ".mnemo-chat-cut" "text-align:center"
        , rule ".mnemo-chat-new" ("position:absolute;right:" ++ px t.s3 ++ ";bottom:" ++ px t.s3 ++ ";box-shadow:" ++ t.shadow)
        , rule ".spacechat"
            ("width:380px;min-width:320px;max-width:45vw;display:flex;flex-direction:column;min-height:0;background:" ++ t.surface ++ ";border-left:1px solid " ++ t.border ++ ";padding:" ++ px t.s3)
        , rule ".spacechat-head" ("display:flex;align-items:center;justify-content:space-between;gap:" ++ px t.s2 ++ ";margin-bottom:" ++ px t.s2)
        , rule ".spacechat-title" ("font-weight:600;font-size:" ++ px t.fontMd)
        , rule ".spacechat-body" "display:flex;flex-direction:column;flex:1;min-height:0;gap:8px"
        , rule ".spacechat-picker" ("display:flex;flex-direction:column;gap:" ++ px t.s1)
        , rule ".spacechat-badges" "flex-wrap:wrap"
        , rule ".spacechat-log" ("flex:1;min-height:8rem;overflow:auto;display:flex;flex-direction:column;gap:" ++ px t.s2 ++ ";padding:" ++ px t.s2 ++ ";background:" ++ t.canvasBg ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm)
        , rule ".spacechat-msg" ("max-width:92%;padding:" ++ px t.s2 ++ " " ++ px t.s3 ++ ";border-radius:" ++ px t.radiusMd ++ ";border:1px solid " ++ t.border ++ ";display:flex;flex-direction:column;gap:" ++ px t.s1)
        , rule ".spacechat-user" ("align-self:flex-end;background:" ++ t.surfaceAlt)
        , rule ".spacechat-answer" ("align-self:flex-start;background:" ++ t.surface)
        , rule ".spacechat-text" ("white-space:pre-wrap;overflow-wrap:anywhere;font-size:" ++ px t.fontSm)
        , rule ".spacechat-call" ("font-size:" ++ px t.fontXs ++ ";color:" ++ t.textMuted)
        , rule ".spacechat-tool" "font-family:monospace;font-weight:600"
        , rule ".spacechat-args" ("font-family:monospace;font-size:" ++ px t.fontXs ++ ";white-space:pre-wrap;overflow-wrap:anywhere;max-height:10rem;overflow:auto;margin:" ++ px t.s1 ++ " 0 0;padding:" ++ px t.s2 ++ ";background:" ++ t.canvasBg ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm)
        , rule ".spacechat-citations" ("display:flex;flex-wrap:wrap;align-items:center;gap:" ++ px t.s2 ++ ";font-size:" ++ px t.fontSm)
        , rule ".spacechat-link" ("color:" ++ t.accent ++ ";text-decoration:underline;overflow-wrap:anywhere")
        , rule ".spacechat-open" "background:none;border:0;padding:0;cursor:pointer;font:inherit;text-align:left"
        , rule ".spacechat-link:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")
        , rule ".spacechat-proposal" ("display:flex;flex-direction:column;align-items:flex-start;gap:" ++ px t.s1 ++ ";padding:" ++ px t.s2 ++ ";border:1px solid " ++ t.border ++ ";border-left:3px solid " ++ t.accent ++ ";border-radius:" ++ px t.radiusSm)
        , rule ".spacechat-usage" ("font-size:" ++ px t.fontXs)
        , rule ".spacechat-compose" ("display:flex;flex-direction:column;gap:" ++ px t.s2)
        , rule ".mnemo-inspector-title" ("font-size:" ++ px t.fontSm ++ ";font-weight:600;margin:0 0 " ++ px t.s1)
        , rule ".mnemo-inspector-row" ("display:flex;gap:" ++ px t.s2 ++ ";font-size:" ++ px t.fontSm ++ ";overflow-wrap:anywhere")
        , rule ".mnemo-inspector-row > .muted" "min-width:6.5rem;flex:none"
        , rule ".mnemo-progress-bar" ("display:flex;gap:2px;height:1.25rem;margin-bottom:" ++ px t.s1)
        , rule ".mnemo-progress-seg" ("display:flex;align-items:center;justify-content:center;min-width:1.5rem;font-size:" ++ px t.fontXs ++ ";color:" ++ t.accentText ++ ";border:2px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm)
        , rule ".mnemo-progress-passed" ("background:" ++ t.success ++ ";border-style:solid")
        , rule ".mnemo-progress-failed" ("background:repeating-linear-gradient(45deg," ++ t.danger ++ " 0 4px," ++ t.surface ++ " 4px 6px);color:" ++ t.text ++ ";border-style:double")
        , rule ".mnemo-progress-running" ("background:" ++ t.accent ++ ";border-style:dashed")
        , rule ".mnemo-progress-waiting" ("background:" ++ t.warning ++ ";border-style:dotted")
        , rule ".mnemo-progress-not-started" ("background:" ++ t.surfaceAlt ++ ";color:" ++ t.text ++ ";border-style:solid")
        , rule ".mnemo-rerun" ("margin-top:" ++ px t.s2 ++ ";display:flex;flex-direction:column;gap:" ++ px t.s1)
        , rule ".mnemo-run-controls" ("margin-bottom:" ++ px t.s2 ++ ";padding:" ++ px t.s2 ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm ++ ";background:" ++ t.surfaceAlt)

        -- mnemo-node-view: the node view, its attempts and its action rail
        , rule ".mnemo-node-view" "min-width:0"
        , rule ".mnemo-node-layout"
            ("display:grid;grid-template-columns:minmax(0,1fr);gap:" ++ px t.s3 ++ ";align-items:start")
        , rule "@media (min-width: 1100px)" ".mnemo-node-layout{grid-template-columns:minmax(0,1fr) 11rem}"
        , rule ".mnemo-node-main" "min-width:0"
        , rule ".mnemo-node-wide" "grid-column:1 / -1;min-width:0"
        , rule ".mnemo-run-subtitle" ("font-size:" ++ px t.fontXs ++ ";color:" ++ t.textMuted)
        , rule ".mnemo-attempts" ("display:flex;flex-wrap:wrap;gap:" ++ px t.s1 ++ ";margin:" ++ px t.s2 ++ " 0")
        , rule ".mnemo-attempt"
            ("display:inline-flex;align-items:center;gap:" ++ px t.s1 ++ ";padding:0 " ++ px t.s1 ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm ++ ";background:" ++ t.surfaceAlt ++ ";color:" ++ t.text ++ ";cursor:pointer;font-size:" ++ px t.fontXs)
        , rule ".mnemo-attempt:hover" ("border-color:" ++ t.accent)
        , rule ".mnemo-attempt:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")
        , rule ".mnemo-attempt-shown" ("border-color:" ++ t.accent ++ ";background:" ++ t.accent ++ ";color:" ++ t.accentText)
        , rule ".mnemo-attempt-shown .muted" "color:inherit"
        , rule ".mnemo-attempt-shown:hover" ("border-color:" ++ t.accent)
        , rule ".mnemo-attempt-marker" "font-weight:600"
        , rule ".mnemo-rail" ("display:flex;flex-direction:column;gap:" ++ px t.s2 ++ ";min-width:0")
        , rule ".mnemo-rail-actions" ("display:flex;flex-direction:column;gap:" ++ px t.s1)
        , rule ".mnemo-rail-action" ("display:flex;flex-direction:column;gap:2px;padding:" ++ px t.s1 ++ " 0")
        , rule ".mnemo-rail-help" ("font-size:" ++ px t.fontXs)
        , rule ".mnemo-rail-panel"
            ("display:flex;flex-direction:column;gap:" ++ px t.s1 ++ ";padding:" ++ px t.s2 ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm ++ ";background:" ++ t.surfaceAlt)
        , rule ".mnemo-rail-panel-title" ("font-weight:600;font-size:" ++ px t.fontSm)

        -- mnemo-node-view: the Debug view and its dialog with the model
        , rule ".mnemo-debug" ("display:flex;flex-direction:column;gap:" ++ px t.s3)
        , rule ".mnemo-debug:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:2px")
        , rule ".mnemo-debug-head" ("display:flex;flex-wrap:wrap;align-items:center;gap:" ++ px t.s2)
        , rule ".mnemo-debug-body" ("display:flex;flex-direction:column;gap:" ++ px t.s2)
        , rule ".mnemo-debug-graph"
            ("overflow:auto;max-width:100%;background:" ++ t.canvasBg ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusMd)
        , rule ".mnemo-debug-blocking"
            ("display:flex;flex-direction:column;gap:" ++ px t.s1 ++ ";padding:" ++ px t.s2 ++ ";background:" ++ t.surfaceAlt ++ ";border:1px solid " ++ t.border ++ ";border-left:3px solid " ++ t.warning ++ ";border-radius:" ++ px t.radiusSm ++ ";font-size:" ++ px t.fontSm)
        , rule ".mnemo-debug-blocker" ("color:" ++ t.text ++ ";overflow-wrap:anywhere")
        , rule ".mnemo-debug-dialog" ("margin-top:" ++ px t.s3)
        , rule ".mnemo-debug-dialog-head" ("display:flex;align-items:center;justify-content:space-between;gap:" ++ px t.s2)
        , rule ".mnemo-debug-calls" ("display:flex;flex-direction:column;gap:" ++ px t.s2)
        , rule ".mnemo-debug-call"
            ("border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm ++ ";padding:" ++ px t.s2)
        , rule ".mnemo-debug-call > summary" ("cursor:pointer;font-weight:600;font-size:" ++ px t.fontSm)
        , rule ".mnemo-debug-call > summary:focus-visible" ("outline:2px solid " ++ t.focus ++ ";outline-offset:1px")
        , rule ".mnemo-debug-message,.mnemo-debug-block,.mnemo-debug-tool" ("margin-top:" ++ px t.s2)
        , rule ".mnemo-debug-role" ("font-size:" ++ px t.fontXs ++ ";font-weight:600;color:" ++ t.textMuted)
        , rule ".mnemo-debug-text"
            ("font-family:monospace;font-size:" ++ px t.fontXs ++ ";white-space:pre-wrap;overflow-wrap:anywhere;overflow:auto;max-height:16rem;margin:" ++ px t.s1 ++ " 0 0;padding:" ++ px t.s2 ++ ";background:" ++ t.canvasBg ++ ";border:1px solid " ++ t.border ++ ";border-radius:" ++ px t.radiusSm)
        ]
