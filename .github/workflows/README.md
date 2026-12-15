# Decidim GitHub Actions workflows

We use GitHub Actions as CI with two key optimizations: **workflow splitting** and **composite actions**.

## Architecture

### Composite Actions

- `test_app.yml`: [Reusable workflow](https://docs.github.com/en/actions/using-workflows/reusing-workflows) that provides all common CI setup (Ruby, Node.js, database, Chrome, etc.)
- All `ci_*.yml` workflows use this composite action via `uses: ./.github/workflows/test_app.yml`
- Reduces duplication and simplifies maintenance

### Workflow Splitting

Large test suites are split into [parallel workflows](https://docs.github.com/en/actions/using-jobs/using-jobs-in-a-workflow) to reduce execution time:

## Core Workflows

- `lint_code.yml`: Lints Ruby, JS, and ERB files
- `ci_main.yml`: Tests for main folder
- `ci_core.yml`: Base template for module testing using `test_app.yml`

## Special Cases

- `ci_generators.yml`: No test app needed, uses custom gem path setup
- `ci_javascript.yml`: Runs JS tests from project root with Node.js setup

## Split Workflows (Parallel Execution)

Modules with large test suites are split across multiple workflows:

- Proposals: `ci_proposals_system_admin.yml`, `ci_proposals_system_public.yml`, `ci_proposals_unit_tests.yml`
- Similar patterns for other large modules

## Performance Monitoring

- `ci_performance_metrics_monitoring.yml`: Lighthouse CI with budgets:
  - [First Contentful Paint](https://web.dev/first-contentful-paint/): 2s
  - [Speed Index](https://web.dev/speed-index/): 4s
  - [Time to Interactive](https://web.dev/interactive/): 5s
  - [Largest Contentful Paint](https://web.dev/lcp/): 2.5s

## Workflows that need the `pull_request_target` exception

GitHub's default Actions event policy blocks `pull_request_target` on public
repositories (enforced from 2 December 2026). Only these two workflows use the event,
and each needs an exception in the Actions event policy because it must write to the base
repository from a fork-triggered run, which `pull_request` cannot do:

- `ci_backporter.yml` — creates the backport PR and pushes the backport branch with
  `ACTION_BACKPORTER_PAT`.
- `lint_pr_format.yml` — adds and checks PR labels on pull requests opened from forks.

Neither workflow may check out or execute code from the pull request: checkouts are
pinned to the base branch and repository files are only read as data. If a new workflow
needs the event, add the justification in its `on:` block and list it here. Everything
else should use `pull_request` — see `lint_pr_title.yml`.
