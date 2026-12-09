## Context

See proposal.md, *Why*. The bundle has two Elm entries (`src/Main.elm`, `src/Mnemo/Main.elm`),
built by `studio.yml` on `ubuntu-latest`. The homelab is a k3s cluster managed by ArgoCD (one plain
`Application` per workload, no ApplicationSet controller since AVI-1536). Traefik serves
`*.avionix.space` with a wildcard certificate (`certResolver: cloudflare`), `registry.avionix.space`
is the image registry, and self-hosted runners are one Deployment per repository in the
`github-actions` namespace.

## Goals / Non-Goals

**Goals:** a catalogue that cannot fall behind the components; one link per open pull request;
nothing left running after a pull request closes; a CI credential that can only touch previews.

**Non-Goals:** previews with live APIs; screenshot diffs; a generic preview platform for every repo
(the naming and the manifests allow it later).

## Decisions

1. **The catalogue is Elm, in this repository.** It imports the real modules, so it renders exactly
   what the pages render. *Rejected:* Storybook or a separate HTML style guide, because they would
   restate the components in another language and drift.
2. **Coverage by a script on the `exposing` list.** `.scripts/catalogue-coverage-check.sh` reads
   `Components.elm`'s `exposing (...)` and checks that each name has an entry (`entry "<name>"`) in
   `Catalogue.elm`. *Rejected:* an elm-review rule, which is stronger but much more work to write,
   for the same result here.
3. **One Deployment per pull request (as chosen), created by CI with `kubectl apply`.** Manifests in
   `preview/k8s/` are templated with `envsubst` (`PR`, `REPO`, `IMAGE`, `SHA`), and every object is
   labelled `preview.avionix.space/repo` and `/pr`. *Rejected:* an ArgoCD ApplicationSet with a pull
   request generator, which needs the controller that AVI-1536 removed. *Rejected:* one static server
   reading a bucket, which is lighter, but this change uses one Deployment per pull request as chosen.
4. **Image `nginxinc/nginx-unprivileged` (pinned by digest) + the catalogue files**, tagged
   `registry.avionix.space/previews/graphos-studio:pr-<pr>-<sha>`. The Deployment changes on each
   push because the tag changes. Nginx adds `X-Robots-Tag: noindex` and a `/healthz` used by the
   probes.
5. **The job runs on a self-hosted runner** labelled `graphos-studio`, inside the cluster, with a
   ServiceAccount token bound to a Role in `previews`. *Rejected:* a kubeconfig secret on GitHub's
   runners, which would expose the API server to the internet and keep a long-lived credential in
   GitHub.
6. **Fork guard**: the workflow uses `pull_request` (never `pull_request_target`) and has
   `if: github.event.pull_request.head.repo.full_name == github.repository` on every job.
   Self-hosted runners must not run code from forks.
7. **Life cycle**: `preview.yml` on `pull_request: [opened, reopened, synchronize, closed]`;
   `closed` runs `kubectl delete -l preview.avionix.space/pr=<pr>`. `preview-sweep.yml` (cron, daily)
   lists the label values, asks `gh pr view` for each one, and deletes those that are not open.
   Images older than 14 days are removed by a registry garbage-collection step in the sweep.
8. **One comment**, found by a hidden marker `<!-- design-system-preview -->` and edited with
   `gh api`. *Rejected:* a GitHub Deployment environment, which is fine but sends notifications on
   every push and needs extra permissions.
9. **Limits**: the `previews` namespace has a ResourceQuota (10 pods, 1 CPU, 512 Mi) and a
   LimitRange (50m / 32 Mi per container), so a burst of pull requests cannot starve the homelab.

## Risks / Trade-offs

- [A self-hosted runner on a public repository] → fork guard on every job, plus the GitHub setting
  "require approval for all outside collaborators"; the runner's Role is limited to `previews`.
- [Wildcard DNS may not cover the new hosts] → task 1.1 checks resolution before any CI work.
- [Previews are public] → they hold only the catalogue and fixtures, with `noindex`. Putting them
  behind Authentik forward-auth is a one-line middleware if that is wanted later.
- [Quota reached with many open pull requests] → the deploy step fails with a clear message in the
  comment; 10 concurrent previews is well above the usual number of open pull requests.
- [Per-PR objects outside GitOps] → ArgoCD manages the namespace, quota, Role and runner. The
  previews are labelled and swept daily, so they are short-lived by construction.

## Migration Plan

1. Merge the homelab pull request (namespace, quota, Role, runner, registry credential) and let
   ArgoCD sync it.
2. Merge the catalogue (no preview yet), then the preview workflows.
3. Rollback: disable `preview.yml`, then `kubectl delete -n previews -l preview.avionix.space/repo`.
   The catalogue entry stays.

## Open Questions

- Should previews sit behind Authentik? This is deferrable: it is one middleware, with no change to
  the specs or tasks if added later as a follow-up.
