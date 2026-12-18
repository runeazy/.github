# RunEazy OSS

RunEazy OSS is the contributor guide for RunEazy's public projects. Start with a problem you can
reproduce, agree on the smallest change that addresses it and show a reviewer how you checked it.

## Choose a project

| I want to… | Start here | A useful first contribution |
| --- | --- | --- |
| Explain how a system works | [RunEazy Learn](https://github.com/runeazy/runeazy-learn) | Correct a lesson with a source or reproduce an animation bug |
| Improve developer tooling | [RunEazy Devkit](https://github.com/runeazy/runeazy-devkit) | Add a small fixture for a check that misses a case |
| Improve the contribution process | [Shared workflows](./.github/workflows) | Test a fork-safe CI change or clarify a confusing step |

For the Learn pilot, [choose an open task](https://github.com/runeazy/runeazy-learn/issues/99)
or [find introductory work](https://github.com/runeazy/runeazy-learn/issues?q=is%3Aissue%20is%3Aopen%20label%3A%22good%20first%20issue%22).
Check the issue discussion and linked PRs before starting. A small correction can go straight to a PR.
Discuss a new feature or an API change first.

## How a change reaches users

1. Describe what breaks or what the learner should understand. Give an example and an acceptance test.
2. Fork the public repository. Follow its local setup and licence. Use synthetic examples and your own words.
3. Sign each commit with `git commit -s`. Keep the scope small enough to review in one sitting.
4. Explain the result, how to reproduce it and what remains untested. Remove personal details from screenshots.
5. Respond to CI and review comments. If a suggestion is wrong, explain why with a test or a reference.
   Maintainers decide scope, approve changes and manage releases.

Read [contribution rules](./CONTRIBUTING.md) and the [code of conduct](./CODE_OF_CONDUCT.md).
Report vulnerabilities [privately](./SECURITY.md). Never include keys, real customer data or private system details.

## Maintainer checklist

- Before inviting contributions, write the expected outcome, files to inspect, dependencies and how to verify it.
  Label approachable issues `good first issue` and available work `help wanted`. Keep issue status current.
- Look at changes to workflows, package scripts, lockfiles and test configuration before allowing a new
  contributor's workflow to run. Keep fork approval separate from approval to merge.
- Review the code and test evidence. Treat automated comments as advice. Explain the decision and credit
  contributors in the merged PR. Follow the repository's release process.
- Keep community builds on standard public runners. Avoid paid dependencies, hosted previews, publication
  credentials and self-hosted runners in PR jobs. Separate AI integrations and private jobs have their own costs.
- Use the [CI adoption guide](./OSS-CI.md) to opt in one repository at a time.
