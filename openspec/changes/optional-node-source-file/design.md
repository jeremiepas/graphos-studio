## Context

See proposal.md for the motivation. `Studio.Data.Graph.Node.sourceFile` is a `String`. Two decoders build it: `nodeDecoder` (flat contract shape, `source_file` at the node's top level) and `jgfNodeDecoder` (JGF envelope, `metadata.source_file`). Both use a required `D.string`. The slice decoder (`Studio.Data.Slice`) already defaults an absent `source_file` to `""`.

## Goals / Non-Goals

**Goals:**

- Absent and `null` `source_file` decode to an empty location in both wire shapes.

**Non-Goals:**

- Changing how an empty location is rendered (the details panel already shows an empty source, as it does for Graphos' `External` nodes today).
- Changing the encoder: it keeps writing `source_file` as a string.

## Decisions

- **Keep `sourceFile : String`, default to `""`** rather than switching to `Maybe String`. The contract says an absent location is rendered as an empty one; Graphos itself writes `""` for the same case, so `""` already is the studio's "no location". A `Maybe` would add a second spelling of the same fact and touch every consumer (search, details, edit, encoder, fixtures) for no behaviour change.
- **Decode with the existing optional-field helpers** (`optField` / `optAt` with `D.string`, then `Maybe.withDefault ""`), so `source_file` follows the same absent-or-null rule as `line_start`, `signature` and the other optional fields. Alternative considered: `D.oneOf [ D.string, D.null "" ]` under a required field, which would still reject an absent field.

## Risks / Trade-offs

- [A `source_file` of the wrong type (a number) now decodes as `""` instead of failing] → the same leniency already applies to every other optional node field through the shared helpers; the contract job (`ContractTest`) still checks that real Graphos output carries non-empty source paths.
