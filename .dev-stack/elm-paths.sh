#!/usr/bin/env bash
# Source this to get the studio's Elm toolchain on PATH.
#   source /home/jeremie/Documents/perso/graphos-studio/.dev-stack/elm-paths.sh
export ELM_TOOLS="/nix/store/jln22j1ck6inmhvdjlxkskq5zjwp4h2n-elm-0.19.2/bin:/nix/store/0bjh8fj481iahsljhyjidww05ig4gwnh-elm-test-0.19.2-1/bin:/nix/store/4irm1vwf9rb2mfwcy5fhz4nck7h4w00w-elm-format-0.8.8/bin:/nix/store/pdpnncc7nngy3xna90brsm05zqpzd9gp-elm-review-2.13.5/bin"
export PATH="$ELM_TOOLS:$PATH"
