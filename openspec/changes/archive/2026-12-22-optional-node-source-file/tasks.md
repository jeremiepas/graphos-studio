## 1. Decoders

- [x] 1.1 Decode `source_file` in `nodeDecoder` as optional (absent or `null` → `""`) and verify with the flat-shape decoder tests in `tests/GraphTest.elm`
- [x] 1.2 Decode `metadata.source_file` in `jgfNodeDecoder` the same way and verify with the JGF decoder tests in `tests/GraphTest.elm`
- [x] 1.3 Check every `sourceFile` consumer (search haystack, details panel, edit properties, encoder, slice decoder) treats `""` as no location; verify `elm make src/Main.elm` builds with no model change

## 2. Tests and checks

- [x] 2.1 Add GraphTest cases for absent, `null` and string `source_file` in the flat shape and the JGF envelope; verify `elm-test` passes
- [x] 2.2 Run the studio CI steps (`elm make`, `elm-test`, `elm-review`, fixture checks, viewer checks) and verify they pass
