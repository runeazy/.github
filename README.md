# runeazy/.github

[RunEazy OSS](./OSS.md) · [Reusable CI](./OSS-CI.md)

The RunEazy organisation's defaults, shared by every repository:

| Path                                                                 | What it is                                                              |
| -------------------------------------------------------------------- | ----------------------------------------------------------------------- |
| `profile/README.md`                                                  | The organisation's profile page                                         |
| `CODE_OF_CONDUCT.md`, `SECURITY.md`, `SUPPORT.md`, `CONTRIBUTING.md` | Community health files, used by any repository that has none of its own |
| `.github/ISSUE_TEMPLATE/`                                            | Issue forms: bug report and feature request                             |
| `.github/pull_request_template.md`                                   | The PR template, with the portability checklist                         |
| `.github/workflows/`                                                 | Reusable workflows: the golden path's CI jobs (below)                   |
| `template/`                                                          | The skeleton a new repository starts from                               |

## Reusable workflows

A repository's CI is a few lines that call these by tag, so a change to a check is one PR here
and a Renovate bump everywhere else:

```yaml
# .github/workflows/ci.yml in a repository
name: CI
on:
  pull_request:
  push:
    branches: [main]
permissions:
  contents: read
jobs:
  checks:
    uses: runeazy/.github/.github/workflows/checks.yml@v1
  dco:
    if: github.event_name == 'pull_request'
    uses: runeazy/.github/.github/workflows/dco.yml@v1
  node:
    permissions:
      contents: read
      packages: read
    uses: runeazy/.github/.github/workflows/node.yml@v1
```

| Workflow     | Jobs                                                                                                                   |
| ------------ | ---------------------------------------------------------------------------------------------------------------------- |
| `checks.yml` | `security` (gitleaks, and dependency review on PRs when enabled), `markdown`, `commits` (commitlint on a PR's commits) |
| `dco.yml`    | `dco`: every commit in a PR carries a `Signed-off-by:` line matching its author                                        |
| `node.yml`   | `lint`, `typecheck`, `test`, `build`: the repository's npm scripts of those names, skipped when absent                 |
| `image.yml`  | `image`: builds a container image; with `push`, publishes it to GHCR and tells runeazy-infra its digest                |

Keep package writes and deployment credentials in a separate job on protected main.
Use a reviewed workflow revision that declares the named key before switching the caller.
The reusable image job skips fork PRs, `pull_request_target` and PRs requesting publication.
Verify the build separately when the job is skipped.

```yaml
images:
  if: github.event_name == 'push' && github.ref == 'refs/heads/main'
  needs: node
  permissions:
    contents: read
    packages: write
  strategy:
    matrix:
      service: [links, scheduler]
  uses: runeazy/.github/.github/workflows/image.yml@v1
  with:
    image: ghcr.io/runeazy/runeazy-${{ matrix.service }}
    build-args: SERVICE=${{ matrix.service }}
    push: true
  secrets:
    AUTOMATION_APP_PRIVATE_KEY: ${{ secrets.AUTOMATION_APP_PRIVATE_KEY }}
```

The workflows stay thin: checks that need logic (cloud terms, the dependency rule, boundaries) are
commands in `@runeazy/devkit-checks`, so CI could leave GitHub without rewriting them.

## Testing contributor isolation

From a reviewed checkout of this repository, run the following with Ruby and Docker Buildx.

```sh
ruby tests/contributor-isolation.rb
ruby tests/contributor-isolation.rb --build
```

The first command checks the shared workflow permissions and guards, then runs the
image build shell with a stand-in for Docker. It accepts only the expected local build
arguments. The second also builds a temporary image from scratch, inspects it and removes
its tag. Neither command needs a registry login or deployment credentials.

The [fixture workflow](.github/workflows/contributor-isolation.yml) runs the first command
on PRs. Its second job runs only on a push to main. Both use read-only permissions.
On a disposable repository with no secrets or deployment integrations, open a fork PR and
verify that `policy` passes and `trusted-build` is skipped. After a reviewed merge, verify
both pass on main. Keep fork write tokens and secrets disabled. Local tests check workflow
definitions and build arguments. They cannot verify repository settings or a hosted run.

## Releasing

Tag `vX.Y.Z` and move the major tag (`v1`) to it. A breaking change to a workflow's inputs or job
names is a new major tag.
