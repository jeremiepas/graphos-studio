## Purpose

Defines which graph documents the studio accepts when it loads a graph (flat contract shape or Graphos' JGF envelope) and how optional node fields decode, so that every graph valid under the Graphos graph-json contract loads.

## ADDED Requirements

### Requirement: Optional node source file

The studio SHALL accept a graph node whose `source_file` is absent or `null`, in both the flat contract shape and the JGF envelope (`metadata.source_file`), and SHALL treat it as an empty location. A string `source_file` SHALL decode unchanged.

#### Scenario: Node without a source file loads

- **WHEN** a graph contains a node with no `source_file` field
- **THEN** the graph loads and the node's location is empty

#### Scenario: Node with a null source file loads

- **WHEN** a graph contains a node with `"source_file": null` (for example a synthetic external package node)
- **THEN** the graph loads and the node's location is empty

#### Scenario: Node with a source file keeps it

- **WHEN** a graph contains a node with `"source_file": "src/Auth.hs"`
- **THEN** the graph loads and the node's location is `src/Auth.hs`

#### Scenario: JGF envelope node without a source file loads

- **WHEN** a JGF envelope graph contains a node whose `metadata` has no `source_file`, or a `null` one
- **THEN** the graph loads and the node's location is empty
