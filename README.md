<!--
SPDX-FileCopyrightText: The renovate-config Authors
SPDX-License-Identifier: 0BSD
-->

# renovate-config

Organization-wide [Renovate](https://docs.renovatebot.com/) configuration preset for all `metio`
repositories. It exists so dependency-update policy lives in **one place** instead of being copied into
every repo's `renovate.json`.

## Using the preset

In any repository's `renovate.json`, extend this preset:

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["github>metio/renovate-config"]
}
```

`github>` references this preset on GitHub explicitly — the metio repositories all live there, and the
explicit host reads clearly. The reference points at [`default.json`](default.json) on this repo's
default branch — that is the file Renovate reads. (`local>metio/renovate-config` is an equivalent,
platform-agnostic alternative that resolves through whatever platform Renovate is running on.)

## What the preset does

[`default.json`](default.json):

- **`config:recommended`** — Renovate's recommended baseline (dependency dashboard, sensible
  scheduling, auto-detected managers: Maven, GitHub Actions, Dockerfile/Containerfile, npm, …).
- **`automerge: true`** with **`major.automerge: true`** — every update, including major-version bumps,
  is auto-merged once required status checks pass. Auto-merge uses the platform's native mechanism
  (`platformAutomerge`), so a repo's branch protection still gates the merge.
- **`rebaseWhen: "auto"`** — on a branch with a merge queue, Renovate rebases a PR
  only when it conflicts, since the queue already tests each PR against the head of
  the base branch before it merges. Elsewhere, with auto-merge on, it rebases any PR
  that falls behind its base branch, so the siblings of a merged PR come up to date
  on the next run.
- **`assignees: ["sebhoss"]`** — update PRs are assigned to the maintainer.
- **`labels: ["dependencies"]`** — every update PR is labelled, security PRs included, so they can be
  filtered/automated uniformly. Note: Renovate does **not** create labels — the
  `dependencies` label must exist in each repo (and `security`, below). Set them
  once via the GitHub org's *Repository defaults → Labels* (applies to new repos)
  or sync them across existing repos with a label-management action.
- **`:semanticCommits`** — Conventional-Commits-style commit messages
  (`chore(deps): …`), uniform across the org.
- **`helpers:pinGitHubActionDigests`** — pins every `uses:` action to its commit
  SHA (`actions/checkout@<sha> # v6`). Supply-chain hardening: a moved tag can't
  silently change a workflow. Renovate keeps the `# vX` comment current and
  auto-merges digest bumps.
- **`docker:pinDigests`** — pins `FROM` base-image digests too. On its own this
  would churn hard (distroless/chainguard rebuild constantly), so the **container
  base images** group below collapses every base-image update into **one weekly
  PR** (`schedule: before 6am on monday`). Digest updates of the same tag skip the
  soak (`minimumReleaseAge: "0 days"`), since the weekly cadence is their control;
  version-tag bumps keep the 3-day soak like any third-party release where the
  registry reports a release time (Docker Hub); tags from other registries
  (ghcr.io, gcr.io, quay.io, registry.k8s.io, …) carry no timestamp and update
  without a soak.
- **`schedule: ["before 6am on monday"]`** — third-party updates are raised once
  a week, so a burst of upstream releases becomes one round of PRs and CI runs
  instead of one per day. Security fixes and first-party metio artifacts keep
  `at any time`, so they still land on the next run.
- **`minimumReleaseAge: "3 days"`** with **`internalChecksFilter: "strict"`** — an
  update PR isn't even raised until the release is 3 days old, so a yanked or
  broken-but-CI-passing release is caught by the ecosystem before it auto-merges.
  **`minimumReleaseAgeBehaviour: "timestamp-optional"`** limits the soak to
  releases whose datasource reports a release time (npm, the Go module proxy,
  github-releases, github-tags, Docker Hub, and `git-tags` for repositories on a
  platform whose tags API Renovate reads, such as GitHub). Container registries
  other than Docker Hub, `git-refs`, and `git-tags` on other hosts report none,
  so their updates pass without a soak; under Renovate's default
  `timestamp-required` they would stay pending on the Dependency Dashboard
  indefinitely.
- **`prHourlyLimit: 0` + `prConcurrentLimit: 10`** — at most ten open update PRs
  per repository. The weekly window raises them together, and the cap keeps one
  repository from occupying every runner the account has while CI clears them.
- **`postUpdateOptions: ["gomodTidy"]`** — after a `go.mod` bump, `go mod tidy`
  runs so `go.sum` stays consistent and the PR merges cleanly (Go repos; a no-op
  elsewhere).
- **`osvVulnerabilityAlerts` + `vulnerabilityAlerts`** — OSV-based vulnerability
  detection; security-fix PRs get a `security` label on top of
  `dependencies` (`addLabels`, so the preset's `labels` stay) and **skip the 3-day soak**
  (`minimumReleaseAge: "0 days"`) and the weekly schedule (`at any time`) so
  fixes land immediately. Renovate forces these settings onto security PRs,
  so a consuming repo's own `addLabels` (top-level or in `packageRules`) are
  dropped there, while its `labels` still apply. Set
  `vulnerabilityAlerts.addLabels` to add further labels to security PRs.
- **Comment-driven custom managers** (`customManagers`): a
  `renovate: datasource=… depName=… [versioning=…] [extractVersion=…]` comment
  makes a hand-pinned version Renovate-owned. Three places read it: the
  `ARG`/`ENV …_VERSION=…` line below a `#` comment in a `Containerfile` or
  `Dockerfile`, the `…_VERSION:` key below a `#` comment in a workflow's `env:`,
  and the quoted `"name@version"` member below a `;;` comment in a breto group
  file (`@NAME.edn`). A breto member whose rebuild-only bumps (`25.0.5+8` to
  `25.0.5+9`) should be proposed sets `versioning=loose`.
- **`timezone: "Europe/Berlin"`** — the dependency dashboard and schedules render
  in the maintainer's local time.
- **Per-ecosystem grouping** (`packageRules`) — updates are grouped by language /
  tooling so each lands as a single PR: `go modules`, `java dependencies`,
  `rust crates`, `javascript dependencies`, `python dependencies`, … plus
  `github actions`, `container base images`, `helm charts`, and `breto groups`
  (every breto group member of a repository, so one lock run covers them). Fewer PRs, and
  fewer same-file conflicts between sibling Renovate PRs. A repo that doesn't use
  an ecosystem simply never sees that group. (Trade-off: a breaking major inside
  a group blocks that group's auto-merge until resolved — restrict a group with
  `matchUpdateTypes` if you'd rather isolate majors.)

The policy is deliberately "pay in tests, not manual review": breaking changes are caught by each
repo's CI gate rather than by holding majors back for hand inspection. The only non-test safeguard is
the short release-age soak above — an automated wait for the ecosystem to flag bad releases, not a
manual gate; security fixes skip it. A consuming repo that wants a stronger safety net should
strengthen its tests, not gate the auto-merge.

## Per-repo overrides

Anything a single repository sets in its own `renovate.json` takes precedence over the preset, so a repo
can opt out of a specific behavior locally without changing the shared default — e.g. disable automerge
for one package:

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["github>metio/renovate-config"],
  "packageRules": [
    { "matchPackageNames": ["some-risky-dep"], "automerge": false }
  ]
}
```

## Validation

[`verify.yml`](.github/workflows/verify.yml) runs `renovate-config-validator --strict` against
`default.json` for every change in the merge queue, so a malformed preset never reaches the repositories
that depend on it. The same job runs the scripts under [`test/`](test): `soak.sh` checks that only digest updates
of container images skip the soak, `release-age.mjs` resolves the preset with the same Renovate version
and checks through Renovate's own package-rule matcher and release-age check which sample updates soak
and which stay pending, `security-labels.sh` checks the labels of security PRs, `workflows.sh` that every
workflow named in the docs exists, and `breto-groups.sh` runs a Renovate `--dry-run=extract` over a
fixture to prove that breto group members are extracted. [REUSE](https://reuse.software/) licensing
compliance is enforced by the `reuse` job of [`baseline.yml`](.github/workflows/baseline.yml), which calls
the reusable baseline workflow of metio/ci and runs `reuse lint`.

A pull request runs only the lint and baseline checks, so run the validator and the scripts locally before
pushing.

## License

[0BSD](LICENSES/0BSD.txt).
