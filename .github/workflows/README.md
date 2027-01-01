# Decidim GitHub Actions workflows

We use GitHub Actions as CI with two key optimizations: **workflow splitting** and **composite actions**.

## Architecture

### Composite Actions

- `test_app.yml`: [Reusable workflow](https://docs.github.com/en/actions/using-workflows/reusing-workflows) that provides all common CI setup (Ruby, Node.js, database, Chrome, etc.)
- All `ci_*.yml` workflows use this composite action via `uses: ./.github/workflows/test_app.yml`
- Reduces duplication and simplifies maintenance

### Workflow Splitting

Large test suites are split into [parallel workflows](https://docs.github.com/en/actions/using-jobs/using-jobs-in-a-workflow) to reduce execution time:

### Dependency Caching

`test_app.yml` caches the pinned Chrome `.deb` (keyed by `chrome_version`) and installs the system libraries (`libvips`, `libvips-tools`, `libu2f-udev`) with `awalsh128/cache-apt-pkgs-action`. On a cache hit the Chrome download and the `apt-get` install are skipped; the cached `.deb` is still installed locally with `dpkg` because runners start clean.

### Shard Flags

`test_app.yml` exposes three shard-related inputs:

- `system_specs`: starts the accessibility validator container (`docker run -d -p 8888:8888 ghcr.io/validator/validator`) only for shards that run system specs.
- `upload_coverage`: uploads coverage to Qlty and Codecov. It defaults to `true`, so every shard reports the coverage it collects; set it to `false` only for jobs that should not report coverage (for example `ci_api_types.yml`).
- `coverage_parts`: number of shards that upload coverage for a module. Matrix workflows pass `${{ strategy.job-total }}`; single-job workflows keep the default of `1`.

Each shard uploads its own `coverage/coverage.json`; the CI service merges them:

- **Codecov** merges every upload for the same commit and flag, so each module uses its working directory as the flag and all of its shards combine into one report.
- **Qlty** keeps one report per tag and does not merge separate complete uploads. The working directory is passed as the `tag` and the shard count as `total-parts-count`, so Qlty merges the partial uploads server-side into a single report per module.

## Core Workflows

- `lint_code.yml`: Lints Ruby, JS, and ERB files
- `ci_main.yml`: Tests for main folder
- `ci_core.yml`: Base template for module testing using `test_app.yml`
- `ci_api_types.yml`: Runs the `spec/types` suites of the modules affected by a change

### API Type Specs

The `spec/types` suites run only in `ci_api_types.yml`, which builds a dynamic matrix from the changed paths:

- Changes to root-level files (matched by `*`, such as `Gemfile` or `Gemfile.lock`) or to `.github/**` run the type specs of all 17 modules that have a `spec/types` directory.
- Changes to `decidim-admin`, `decidim-api`, `decidim-core`, `decidim-comments`, `decidim-dev`, `decidim-participatory_processes`, or `decidim-verifications` also run the type specs of all 17 modules.
- A change to only one module runs that module's type specs together with those of its runtime dependents. For example, a change under `decidim-forms` runs the type specs of `decidim-forms`, `decidim-meetings`, `decidim-surveys`, and `decidim-conferences`, while a change under `decidim-meetings` runs those of `decidim-meetings`, `decidim-conferences`, and `decidim-proposals`.

Pull-request runs cancel superseded runs on the same pull request, while push runs are keyed by commit so every push keeps its type-spec coverage.

The module workflows exclude `spec/types` (`--exclude-pattern spec/types` or `'spec/(system|types)'`) so these tests run exactly once.

## Special Cases

- `ci_generators.yml`: No test app needed, uses custom gem path setup
- `ci_javascript.yml`: Runs JS tests from project root with Node.js setup

## Split Workflows (Parallel Execution)

Modules with large test suites are split across multiple workflows:

- Proposals: `ci_proposals_system_admin.yml`, `ci_proposals_system_public.yml`, `ci_proposals_unit_tests.yml`
- Similar patterns for other large modules

### Runtime-Balanced Tests

Every parallel test shard records per-file runtimes with `ParallelTests::RSpec::RuntimeLogger` into `tmp/parallel_runtime_<shard>.log`. The log is cached per module and shard, restored from the current branch, and read back with `--runtime-log`.

Grouping uses parallel_tests' default behavior: recorded runtimes when the log has enough data, filesize otherwise. A missing or stale cache therefore never blocks a run.

Note: with parallel_tests 5.9.x, do not pass the literal `--group-by default` value; it raises an unsupported option error. Omitting `--group-by` already selects this fallback behavior.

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
