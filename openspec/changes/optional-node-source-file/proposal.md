## Why

The Graphos `graph-json-contract` makes `source_file` optional on a node: absent or `null` is accepted and rendered as an empty location (a synthetic external package node, for example). The studio's two graph decoders (the flat contract shape and the JGF envelope) require it as a string, so a graph that is valid under the contract but omits the field, or sets it to `null`, fails to load in the studio (issue #40). Graphos writes `""` today, which hides the gap; any other producer, or a later Graphos, would hit it.

## What Changes

- The flat contract node decoder and the JGF envelope node decoder accept a node whose `source_file` is absent or `null`, and decode it as an empty location. A string decodes as before.
- The node model keeps `sourceFile` as a string: an empty string already means "no location" to every consumer (search haystack, details panel, edit properties, contract encoder), so no consumer changes.
- Decoder tests cover absent, `null` and string `source_file` in both wire shapes.

## Capabilities

### New Capabilities

- `studio-graph-decoding`: which graph documents the studio accepts when it loads a graph, and how optional node fields decode.

### Modified Capabilities

- none

## Impact

- **Code**: `src/Studio/Data/Graph.elm` (`nodeDecoder`, `jgfNodeDecoder`).
- **Tests**: `tests/GraphTest.elm` gains the absent / `null` / string cases for both shapes.
- **Compatibility**: purely additive. Every graph that decoded before decodes to the same value; the encoder still writes `source_file` as a string (empty when absent), which is valid under the contract.
