## Purpose

Gives every open pull request of this repository its own link to the design-system catalogue built
from that pull request, and removes it when the pull request closes.

## ADDED Requirements

### Requirement: Every open pull request has a catalogue preview

For each open pull request whose head branch is in this repository, CI SHALL build the catalogue of
the head commit and serve it at `https://<repo>-<pr>-design-system.avionix.space`, with `<repo>` the
repository name (`graphos-studio`) and `<pr>` the pull request number. The host SHALL use the
homelab's TLS certificate. The preview SHALL be created when the pull request is opened or reopened,
and SHALL be updated to the new head commit on each push. The page SHALL show the commit it was
built from.

#### Scenario: Pull request opened

- **WHEN** pull request 12 is opened from a branch of `jeremiepas/graphos-studio`
- **THEN** within 10 minutes `https://graphos-studio-12-design-system.avionix.space` answers `200`
  over HTTPS with the catalogue of the head commit

#### Scenario: New commit

- **WHEN** a commit is pushed to the branch of pull request 12
- **THEN** the preview serves the catalogue of the new commit and shows its short SHA

### Requirement: The pull request links its preview

CI SHALL post one comment on the pull request with the preview link and the commit it serves, and
SHALL update that comment, not add a new one, on each deployment. A failed deployment SHALL update
the comment with the failure and a link to the CI run, and SHALL fail the preview check.

#### Scenario: Second push

- **WHEN** the preview of pull request 12 is deployed for the second time
- **THEN** the pull request still has exactly one preview comment, naming the new commit

#### Scenario: Deployment fails

- **WHEN** the image push or the apply fails
- **THEN** the preview comment says the deployment failed with the CI run link, and the check is red

### Requirement: A preview does not outlive its pull request

Closing or merging a pull request SHALL delete its preview objects. A scheduled job SHALL run at
least daily and delete every preview whose pull request is not open. A deleted preview's host
SHALL no longer answer with the catalogue.

#### Scenario: Merge

- **WHEN** pull request 12 is merged
- **THEN** its preview is deleted and the comment says the preview was removed

#### Scenario: A missed close event

- **WHEN** a preview exists for a pull request that is closed and the close job did not run
- **THEN** the next scheduled sweep deletes it

### Requirement: Previews are confined

Pull requests from forks MUST NOT trigger a preview job on the self-hosted runner. The CI
credential SHALL be able to create, update and delete only Deployments, Services and IngressRoutes
in the `previews` namespace, and push only to the preview image repository. A preview container
SHALL run without root, with a read-only root filesystem, with CPU and memory limits, and without
any secret mounted. Preview responses SHALL carry `X-Robots-Tag: noindex`.

#### Scenario: Fork pull request

- **WHEN** a pull request is opened from a fork
- **THEN** no preview job runs and no preview object is created

#### Scenario: Out-of-namespace write

- **WHEN** the CI credential tries to create an object outside `previews`
- **THEN** the cluster refuses it
