## 1. Homelab prerequisites (separate pull request in `homelab`)

- [ ] 1.1 Check that `graphos-studio-0-design-system.avionix.space` resolves to the Traefik entry
  (`dig +short`). Add a wildcard record if it does not. Verify: the name resolves.
- [ ] 1.2 Add `manifests/prod/previews/`: Namespace, ResourceQuota, LimitRange, and a Role and
  RoleBinding for the runner's ServiceAccount (`deployments`, `services`,
  `ingressroutes.traefik.io`: get, list, create, update, patch, delete). Verify:
  `kubectl auth can-i create deployments -n default --as=system:serviceaccount:github-actions:graphos-studio-runner`
  answers `no`, and the same check in `previews` answers `yes`.
- [ ] 1.3 Add the `graphos-studio` runner Deployment and PVC in `github-actions` (labels
  `self-hosted,kubernetes,graphos-studio`), and a SealedSecret for pushing to
  `registry.avionix.space/previews/*`. Verify: the runner shows as online in the repository
  settings.
- [ ] 1.4 Add `Application-previews.yaml` to `manifests/prod/apps/`. Verify: ArgoCD shows it Synced
  and Healthy.

## 2. Catalogue page

- [ ] 2.1 Add `src/DesignSystem/Catalogue.elm` and `src/DesignSystem/Main.elm`, and
  `public/design-system/index.html` (with a theme switch). Build to `public/design-system/`. Verify:
  `elm make src/DesignSystem/Main.elm --optimize` builds.
- [ ] 2.2 Token sections: swatches for both themes, contrast pairs with pass or fail, scales, type.
  Verify: an elm-test on the computed contrast list (same function as the polish change's
  `ContrastTest`).
- [ ] 2.3 One entry per exposed component with all its states, keyboard-operable. Verify: a manual
  keyboard pass.
- [ ] 2.4 Mnemo composites from `tests/Mnemo/fixtures` (run row, banner, node in each status,
  legend). Compile the fixtures in through a generated module. Verify: the page shows every status.
- [ ] 2.5 Add `.scripts/catalogue-coverage-check.sh` and run it, with the third build, in
  `studio.yml`. Verify: removing one entry makes the check fail and name the function.
- [ ] 2.6 Check that the page makes no network request (open it from `python -m http.server` with
  the network tab). Verify: only the page's own files are requested.

## 3. Preview image and manifests

- [ ] 3.1 Add `preview/Containerfile` (pinned unprivileged nginx, catalogue files, `noindex` header,
  `/healthz`) and `preview/nginx.conf`. Verify: `podman build` succeeds and `curl -I` shows the
  header.
- [ ] 3.2 Add `preview/k8s/{deployment,service,ingressroute}.yaml` templated by `envsubst`, with
  labels, non-root, read-only root filesystem, limits and probes. Verify: `kubectl apply --dry-run=server`
  succeeds in `previews`.

## 4. Preview workflows

- [ ] 4.1 Add `.github/workflows/preview.yml` (opened, reopened, synchronize: build, push, apply,
  wait for rollout, `curl` the host, update the comment; closed: delete and update the comment),
  with the fork guard on every job and actions pinned by SHA. Verify: a test pull request gets the
  link within 10 minutes, and a second push edits the same comment.
- [ ] 4.2 Add `.github/workflows/preview-sweep.yml` (daily cron and manual dispatch). Verify:
  delete a preview's close event by hand, run the sweep, and the preview is removed.
- [ ] 4.3 Check the fork guard: open a pull request from a fork. Verify: no job runs on the
  self-hosted runner.

## 5. Documentation and gates

- [ ] 5.1 Document the catalogue, the preview link and the rollback in the README. Verify: the
  README section exists.
- [ ] 5.2 Run `elm-test`, `elm-review`, the three optimized builds, the token lint and the coverage
  check. Verify: all pass, and this change's own pull request has a working preview link.
