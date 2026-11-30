module Mnemo.Main exposing (main)

{-| The Mnemo page's entry point: a `Browser.element` with its own model. It is
built to `public/mnemo/mnemo.js`; the console serves `public/mnemo/` at
`/studio/`. The flags carry the stored theme and the system preference from
`boot.js`, so the page opens in the theme the person already chose.
-}

import Browser
import Json.Decode as D
import Mnemo.App as App
import Mnemo.State as State


main : Program D.Value App.Model State.Msg
main =
    Browser.element
        { init = App.init
        , update = App.update
        , view = App.view
        , subscriptions = App.subscriptions
        }
