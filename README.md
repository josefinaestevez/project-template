# project-template

The shared setup for my repositories: Claude Code commands, GitHub workflows,
Dependabot, formatting config and a script that applies the same repository
settings everywhere. Start a new project from it, and every repo behaves the
same way.

It's consistent in **process**, not in stack: the same checks, merge rules and
commands for Nuxt, Next or plain JS. What differs is in `stacks/`.

## What's in it

```
core/                   Every repo gets these
  .claude/commands/       /codebase-audit, /qa-app, /qa-feature, /readme, /seo-audit
  .github/                dependabot.yml, CI, weekly link check, project board status, PR template
  CLAUDE.md               Skeleton to fill in
  SECURITY.md             How to report a vulnerability privately
  .gitignore .prettierrc .prettierignore .nvmrc
stacks/nuxt/            Nuxt (static site): ESLint, tsconfig, Lighthouse CI
stacks/next/            Next: ESLint, tsconfig, Vitest with coverage, Playwright + E2E workflow
scripts/
  apply-repo-settings.sh  GitHub settings, ruleset, Dependabot, security scanning, issue labels
  check-conformance.sh    Read-only check of every repo in repos.txt against the template
bootstrap.sh            Copies core + a stack into a project
```

## Use it for a new project

1. Create the repo from this template ("Use this template" on GitHub, or
   `gh repo create my-app --template josefinaestevez/project-template`), or
   work in an existing folder.
2. Copy the shared files into it:

   ```bash
   ./bootstrap.sh --stack nuxt --target ../my-app   # or --stack next
   ```

   Existing files are skipped, so it's safe to re-run (`--force` overwrites).
   Scripts and `engines.node` missing from `package.json` are added, and the
   dev dependencies the stack needs are printed with their version ranges.

3. Apply the GitHub settings once the repo exists:

   ```bash
   scripts/apply-repo-settings.sh OWNER/REPO                        # CI check "check"
   scripts/apply-repo-settings.sh OWNER/REPO --checks check,lighthouse
   scripts/apply-repo-settings.sh OWNER/REPO --check check --check "e2e (signed in, local)"  # names with commas
   scripts/apply-repo-settings.sh OWNER/REPO --checks none          # no required checks
   scripts/apply-repo-settings.sh OWNER/REPO --allow-actions-prs    # a workflow opens PRs (changesets)
   scripts/apply-repo-settings.sh OWNER/REPO --dry-run              # print only
   ```

   The required check is the job name in `.github/workflows/ci.yml` (`check`). If
   you rename that job, or a repo still requires the old name `build`, run the
   script again with the new names in the same change as the workflow.

## Keep existing repos in step

After a change here, check every repo and bring each one up to date:

```bash
scripts/check-conformance.sh                    # every repo in scripts/repos.txt, read-only
./bootstrap.sh --stack next --target ../my-app --update
```

The check fails on what every repo must have (settings, labels, security
scanning, the Claude commands as they are here) and lists the other shared
files that differ, since repos add to those. `--update` replaces the Claude
commands, adds missing files and lists the files that differ, to merge by hand.
Add a new repo to `scripts/repos.txt`.

### The Nuxt stack's Lighthouse job

`stacks/nuxt/lighthouserc.json` checks `/` and `/about/`. Edit the `url` list to
the pages of the new site (a missing page fails the job). For a site served under a
sub-path, set `BASE_PATH` in `.github/workflows/lighthouse.yml` (starting and
ending with `/`, as in `/my-repo/`) and put the same prefix in those URLs.

## The conventions it sets

- **Same script names in every repo:** `lint`, `format:check`, `typecheck`,
  `build`, `test`. The CI workflow and the Claude commands call these names, so
  one workflow fits any stack. Scripts a repo doesn't define are skipped.
- **One Node version:** the current LTS, in `.nvmrc` (26, supported until
  April 2029). CI reads it, and `@types/node` and `engines.node` follow it (both
  stacks set `engines.node` to `26.x`, from which hosts such as Vercel pick the
  runtime; bootstrap adds it and warns when a project's differs). Change all
  three together; Dependabot leaves `@types/node` majors alone for that reason.
- **A GitHub About on every repo:** a one-sentence description, the demo URL
  as website, and topics. `/readme` proposes them from the README and sets them
  once you agree; `check-conformance.sh` fails a repo with no description.
- **Squash-only merges.** The PR title is the commit title, written as a
  conventional commit; the branch commits go in the body, so `Co-Authored-By`
  lines are kept.
- **A ruleset on the default branch:** no deletion, no force-push, PRs
  required, and the CI job `check` (plus `lighthouse` for sites) must pass.
  Repos whose bot-opened PRs get no CI skip the required checks with
  `--checks none`.
- **Issues are the backlog:** findings we keep from the Claude commands become
  issues labelled `P0` (exploitable now or breaks the app), `P1` or `P2`, plus
  `blocked`; `scripts/apply-repo-settings.sh` creates these labels.
- **Issues move on the project board by themselves:** when an issue is
  assigned or an open PR that closes it opens, `.github/workflows/project-status.yml`
  sets its Status to In progress; the board's built-in workflows set Done when
  it closes. Claude sessions can't reach GitHub Projects (no GraphQL), so
  `CLAUDE.md` has them assign the issue instead. Each repo needs a
  `PROJECT_TOKEN` secret, a classic token with the `project` and `repo` scopes
  (`gh secret set PROJECT_TOKEN -R OWNER/REPO`); `check-conformance.sh` lists
  repos without it.
- **Security:** secret scanning with push protection, CodeQL code scanning
  (default setup, no workflow file) and private vulnerability reporting (public
  repos only), which `SECURITY.md` points to. Third-party actions are pinned to a commit SHA, and
  no checkout keeps the token. The scanning and reporting settings are free for
  public repos; the settings script applies them last, reports any refusal, and
  leaves CodeQL alone in a repo with its own CodeQL workflow.
- **Dependabot** for GitHub Actions and npm, monthly, minor and patch updates
  grouped. Version updates wait until a release is 7 days old; security updates
  don't. Dependabot doesn't see the `@lhci/cli` fallback version in
  `core/.claude/commands/seo-audit.md`; bump it by hand.
- **Prettier:** double quotes and semicolons (the TypeScript/React defaults, so
  generated code needs no reformatting), trailing commas (es5), 2 spaces, 120
  columns. Embedded code in `*.md` (fenced blocks) is left as written
  (`embeddedLanguageFormatting: off`), so documentation snippets such as a JSX
  fragment keep their form. There are no `.mdx` files in the template.
- **Least privilege:** the default workflow token is read-only; each workflow
  asks for what it needs.

## Adding a stack

Create `stacks/<name>/` with the files that only that stack needs, and a
`stack.json` listing its `scripts`, `engines` and `devDependencies` (not copied, only
read by `bootstrap.sh`). Add a stack when a real project needs it, so every
stack in here has been used at least once. Plain JS isn't here yet
for that reason. `next` came from veyra and marea: what both repos share is in
it, while Supabase/pgTAP jobs, signed-in e2e and the `@` path alias (`./src/*`
in one, `./*` in the other) stay in each repo. The stack assumes `src/`; without it,
change `paths` in `tsconfig.json`, the alias and `coverage.include` in
`vitest.config.mts` together. Next-only ignores (`.next`, `next-env.d.ts`, ...) are in
`core/.gitignore` because bootstrap skips a stack `.gitignore` that would clash with it.

Playwright smoke tests and the built-site link check from my portfolio aren't
extracted yet: they depend on the site's base path and routes. They move here
once a second project needs them.

## Patterns from repos that don't fit a stack

**Publishing an npm package with Changesets** (from `josefinaestevez/ui`, a
React component library). Not a stack, since it depends on the build tool:

- Contributors add a changeset (`npm run changeset`) to every PR that changes
  the package; the PR template has a checkbox for it.
- A release workflow on `main` runs the Changesets action. It opens a "Version
  Packages" PR, and merging that PR publishes to npm.
- Publish with npm trusted publishing (OIDC, `id-token: write`), so no npm
  token is stored. Run the package checks in a separate read-only job that the
  publishing job needs.
- The bot-opened Version Packages PR gets no CI, so the repo uses
  `--checks none` and `--allow-actions-prs` with `scripts/apply-repo-settings.sh`.

## Checks on this repo

`.github/workflows/validate.yml` runs ShellCheck on the scripts, Prettier, and a
bootstrap into an empty folder for every stack (twice, to prove it's
idempotent).

## Licence

MIT, see [LICENSE](LICENSE).
