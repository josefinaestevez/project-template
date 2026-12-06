# Codebase audit

Scope (issue #4): `core/`, `stacks/nuxt/`, `scripts/apply-repo-settings.sh`, `bootstrap.sh`, `README.md`.
Run on 2026-12-06.

## Snapshot

A small, consistent template: one CI workflow for any stack, a settings script
that is idempotent and supports `--dry-run`, and a validate workflow that
bootstraps every stack twice. Comments explain the _why_. The weak spots are at
the seams between template and consumer repo: paths that only work inside this
repo, and a few paths in `bootstrap.sh` that exit quietly.

Top 3 things a reader would notice:

1. (good) The conventions are enforced by tooling, not prose: script names, required check, squash-only ruleset.
2. (good) `validate.yml` proves bootstrap is idempotent.
3. (bad) A freshly bootstrapped Nuxt repo failed its own `format:check` (A1).

## Findings

| ID  | Area        | Finding                                                                             | Location                                                                | Severity | Effort | Status                  |
| --- | ----------- | ----------------------------------------------------------------------------------- | ----------------------------------------------------------------------- | -------- | ------ | ----------------------- |
| A1  | Correctness | `.prettierignore` entry `stacks/*/scripts/...` does not match in a consumer repo    | `stacks/nuxt/scripts/lighthouse-summary.mjs` (core ignore has no entry) | High     | S      | Fixed                   |
| A2  | Correctness | `bootstrap.sh` exits 0 before "Done" when npm is missing                            | `bootstrap.sh` (scripts block)                                          | Med      | S      | Fixed                   |
| A3  | Correctness | `sed` replacement breaks when the folder name has `&`, `\` or `\|`                  | `bootstrap.sh` (placeholder fill)                                       | Low      | S      | Fixed                   |
| A4  | Docs        | Core dependabot comment names Nuxt                                                  | `core/.github/dependabot.yml:12`                                        | Low      | S      | Fixed                   |
| A5  | Config      | The template repo itself has no Dependabot for its workflow actions                 | `.github/`                                                              | Med      | S      | Fixed (#7)              |
| A6  | Robustness  | `--checks "build, lighthouse"` (with a space) creates a check named `" lighthouse"` | `scripts/apply-repo-settings.sh` (`split`)                              | Low      | S      | Fixed (#8)              |
| A7  | Portability | `lighthouserc.json` hard-codes `/` and `/about/`                                    | `stacks/nuxt/lighthouserc.json:5`                                       | Low      | S      | Documented (#9)         |
| A8  | Design      | `/qa-*` and `/codebase-audit` prompts assume "portfolio / interviews" framing       | `core/.claude/commands/*.md`                                            | Low      | M      | Intentional (see below) |
| A9  | Design      | `--if-present` hides a mistyped or missing script name                              | `core/.github/workflows/ci.yml`                                         | Low      | -      | Intentional (README)    |

## Details

**A1.** `.prettierignore` listed `stacks/*/scripts/lighthouse-summary.mjs`. That
path only exists in this repo; after bootstrap the file is `scripts/lighthouse-summary.mjs`,
so `npm run format:check` failed in every Nuxt repo (single quotes, no
semicolons). Fix: format the file with the shared Prettier config and drop the
ignore line. Verified by bootstrapping Nuxt into a temp folder and running
`prettier --check scripts`.

**A2.** `command -v npm || { ...; exit 0; }` ended the script before the final
`Done: N copied` line, which `validate.yml` greps for. Fix: the script now prints `Partial: ...` with the reason before exiting 0, so it no longer looks like a full success.

**A3.** The project name came from the folder; `a&b` produced garbage in `CLAUDE.md`.
Fix: escape `&`, `|` and `\` and use `|` as the delimiter. Verified with a folder called `a&b|c`.

**A4.** Wording only.

**A5.** Actions in `validate.yml` (`checkout`, `setup-node`) never get update PRs here.
Fix: add `.github/dependabot.yml` with the `github-actions` ecosystem.

**A6.** Trim each entry: `split(",") | map(gsub("^\\s+|\\s+$"; ""))`.

**A7.** Placeholder URLs are fine for a template, but nothing says to edit them.
Add a line to the README Nuxt section, or read the pages from an env var.

**A8, A9.** Intentional. The prompts are written for this owner's repos, and the
README says scripts a repo does not define are skipped on purpose.

## Quick wins

A1–A7, all done (A7 is documented, not made configurable).

## Strengths

- Idempotent bootstrap, proven twice in CI.
- `apply-repo-settings.sh` has `--dry-run`, clear usage, and least-privilege defaults.
- One workflow fits every stack through shared script names.
- Comments say why (`links.yml`, `ci.yml`, `apply-repo-settings.sh`).

## Proposed plan

1. Batch 1 (done): A1-A4, one `fix:` commit.
2. Batch 2 (done): A5, A6 and A7, issues #7, #8 and #9.
