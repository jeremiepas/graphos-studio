## 1. Format and gate

- [x] 1.1 `elm-format --yes src tests`, formatting only. Verify: sha256 of `public/studio.js` and `public/mnemo/mnemo.js` unchanged, `elm-test`.
- [x] 1.2 CI step, `studio:ci`, `studio:format-check`, README. Verify: `.scripts/check-workflow-pinning.sh`, actionlint, `openspec validate elm-format-gate --strict`.
