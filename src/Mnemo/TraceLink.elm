module Mnemo.TraceLink exposing
    ( grafanaLink
    , validateTemplate
    )

{-| `mnemo-trace-links`: the two checks the page makes on a Grafana address.

`validateTemplate` is the rule of the console's `trace.grafana.url_template`
(`mnemo config check`): an absolute `http://` or `https://` URL that names
`{trace_id}` and uses no placeholder other than `{trace_id}` and `{span_id}`.
`grafanaLink` is what the page applies to the `grafana_url` the console
answers, before it makes a link of it. Neither builds a URL: the console does,
from the configuration and the two derived ids only.

-}


{-| The refusal of a template, in words, or the template itself.
-}
validateTemplate : String -> Result String String
validateTemplate template =
    if not (isAbsoluteHttp template) then
        Err "must start with http:// or https://"

    else if not (String.contains "{trace_id}" template) then
        Err "must contain {trace_id}"

    else
        case List.filter (\name -> name /= "trace_id" && name /= "span_id") (placeholders template) of
            unknown :: _ ->
                Err ("names the unknown placeholder {" ++ unknown ++ "}; only {trace_id} and {span_id} are known")

            [] ->
                Ok template


{-| The address the console answered as a link, or why it is not one: it must
be an absolute `http://` or `https://` URL with a host and no blank. A relative
path, another scheme (`javascript:`), a double slash or an empty host is refused.
-}
grafanaLink : String -> Result String String
grafanaLink url =
    if not (isAbsoluteHttp url) then
        Err "the console's Grafana address is not an absolute http(s) URL"

    else if String.any (\c -> c == ' ' || c == '\n' || c == '\t' || c == '\u{000D}') url then
        Err "the console's Grafana address holds a blank"

    else if String.isEmpty (host url) then
        Err "the console's Grafana address has no host"

    else
        Ok url


isAbsoluteHttp : String -> Bool
isAbsoluteHttp url =
    String.startsWith "http://" url || String.startsWith "https://" url


host : String -> String
host url =
    url
        |> String.split "://"
        |> List.drop 1
        |> String.join "://"
        |> String.split "/"
        |> List.head
        |> Maybe.withDefault ""
        |> String.split "?"
        |> List.head
        |> Maybe.withDefault ""
        |> String.split "#"
        |> List.head
        |> Maybe.withDefault ""


placeholders : String -> List String
placeholders text =
    case String.split "{" text of
        [] ->
            []

        _ :: rest ->
            List.filterMap
                (\part ->
                    case String.split "}" part of
                        name :: _ :: _ ->
                            Just name

                        _ ->
                            Nothing
                )
                rest
