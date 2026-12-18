# RunEazy OSS CI

The [reusable workflow](./.github/workflows/oss-ci.yml) provides change detection and parallel test
and build jobs. Keep existing security, Markdown, commit and DCO checks. No hosted previews, artifacts,
shared package caches, deployment environments, AI calls or registry credentials are required by this workflow.

## Adopt in a public repository

Use an ordinary `pull_request` trigger and pushes to `main`. Keep `permissions: { contents: read }`.
Add these jobs alongside the repository's existing checks. Replace `REVIEWED_SHA` with the full
commit ID from a reviewed revision of this repository. Confirm the workflow file exists at that revision.

```yaml
jobs:
  validation:
    uses: runeazy/.github/.github/workflows/oss-ci.yml@REVIEWED_SHA
    with:
      toolchain: pnpm
      docs: |
        README.md
        CONTRIBUTING.md
  node:
    if: always()
    needs: validation
    runs-on: ubuntu-latest
    timeout-minutes: 2
    steps:
      - run: test "$RESULT" = success
        env:
          RESULT: ${{ needs.validation.result }}
```

Use an existing required check name for the final caller job. Learn uses `node`.
Set concurrency to group updates by workflow and PR number and cancel superseded PR runs only.
Do not skip the entire workflow with a path filter. A required check would be left pending.

| Input | Contract |
| --- | --- |
| `toolchain` | `pnpm` (default) or `npm` requires a root lockfile and `.nvmrc`. Pin pnpm in `packageManager`. Use `shell` for other stacks. |
| `test`, `build` | Package script names, defaulting to `test` and `build`. For `shell`, use executable paths such as `ci/test.sh` and `ci/build.sh`. Each runs on a fresh runner. |
| `preflight` | Optional dependency-free Node script or executable for shell projects. Runs on every change with `PR_BASE` set on PRs. |
| `docs` | Exact Markdown paths, one per line. Leave empty for full validation. Never include lessons, generated inputs or documentation that ships in the app. |

The plan compares the tested merge tree against the PR base. Renames count as deletion and addition.
Mixed changes, empty diffs, unknown files and pushes run both phases. A failed comparison blocks CI.
The workflow returns `mode` as `docs` or `full`. Declared documentation changes still run preflight and
the caller's mandatory checks.

## Verification and operations

Run `actionlint`, `ruby tests/oss-ci.rb` and `ruby tests/contributor-isolation.rb` here. In the consumer,
check a documentation-only PR, a code change and a deliberately failing local test. Verify required
check names before merging. Update pins in a reviewable PR and revert the caller change to roll back.

Use standard GitHub-hosted Linux runners for public repositories. Review
[Actions billing](https://docs.github.com/en/actions/concepts/billing-and-usage) before private adoption.
Do not inherit secrets, grant write access, run contributor code on internal runners or call this from
`pull_request_target`. The workflow executes untrusted scripts. Keep release and deployment jobs separate.
