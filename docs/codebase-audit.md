# Codebase audit

Scope (#23): the whole repo, with the updated `/codebase-audit` (security and
scalability). Run on 2026-12-07. Replaces the 2026-12-06 report, whose findings
A1–A7 are all fixed and A8–A9 are intentional.

## Snapshot

A small template (about 1,400 lines: shell, YAML, Markdown, two stacks) that
keeps seven repos consistent in process. The code is in good shape: the
settings script is idempotent with `--dry-run`, bootstrap is proven idempotent
in CI, every workflow has a read-only token, and comments explain the why.

The gaps are in what the template _doesn't_ set yet, and they show up in the
repos it serves. Secret scanning is off in two public repos, no repo has code
scanning, and `.env` files other than `.env` and `.env.local` would be
committed. On scale: keeping seven repos in step is manual, and today's command
update took six PRs.

Top 3 things a reader would notice:

1. (good) Conventions are enforced by tooling (script names, required check, ruleset), not by prose.
2. (good) Least privilege by default: read-only workflow token, no `pull_request_target`, no untrusted input in `run:`.
3. (bad) Secret scanning and push protection are off in `auth` and `phase` (F1), because the settings script doesn't set them.

## Findings

| ID  | Area        | Finding                                                                                                          | Location                                                  | Severity | Effort |
| --- | ----------- | ---------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------- | -------- | ------ |
| F1  | Security    | Secret scanning and push protection aren't set by the settings script; they're off in `auth` and `phase`         | `scripts/apply-repo-settings.sh`                          | Med      | S      |
| F2  | Security    | No code scanning (CodeQL) in any repo, though it's free for public repos                                         | `scripts/apply-repo-settings.sh`                          | Med      | S      |
| F3  | Security    | The only third-party action, `lycheeverse/lychee-action@v2`, is pinned to a movable tag                          | `core/.github/workflows/links.yml:19`, same in this repo  | Med      | S      |
| F4  | Security    | `.gitignore` covers `.env` and `.env.local` only; `.env.production`, `.env.development.local` would be committed | `core/.gitignore:3-4`                                     | Med      | S      |
| F5  | Security    | `actions/checkout` leaves the token in `.git/config`; no workflow needs it                                       | every workflow in `core/`, `stacks/`, `.github/`          | Low      | S      |
| F6  | Scalability | Node 22 in `.nvmrc` and `@types/node ^22`: maintenance LTS, end of life 2027-04-30                               | `core/.nvmrc`, `.nvmrc`, `stacks/next/stack.json:16`      | Med      | S      |
| F7  | Scalability | Shared files and settings are synced and checked by hand                                                         | `bootstrap.sh`, `docs/repo-conformance.md`                | Med      | M      |
| F8  | Testing     | The check-name parsing (trim, dedupe, `none`) had two bugs but only the usage error is tested in CI              | `scripts/apply-repo-settings.sh:53-75`, `validate.yml:49` | Low      | M      |
| F9  | Readability | Next ignores sit under the "Claude Code" comment                                                                 | `core/.gitignore:9-17`                                    | Low      | S      |
| F10 | Consistency | TypeScript `^5` in the Next stack, `^6` in the Nuxt stack, with no reason given                                  | `stacks/next/stack.json:23`, `stacks/nuxt/stack.json:18`  | Low      | S      |
| F11 | Security    | No `SECURITY.md` in `core/`; `ui` and `auth` publish npm packages without one (`veyra` and `phase` have one)     | `core/`                                                   | Low      | S      |

## Details

**F1. Secret scanning and push protection.** The script turns on Dependabot
alerts but not secret scanning. Checked with
`gh api repos/OWNER/REPO --jq .security_and_analysis`: enabled in five repos,
disabled in `auth` and `phase`, both public, and `auth` handles sign-in. Push
protection stops a commit with a known secret pattern before it reaches GitHub.

```bash
echo "Secret scanning and push protection"
api -X PATCH "repos/$repo" --input - <<<'{"security_and_analysis":{
  "secret_scanning":{"status":"enabled"},
  "secret_scanning_push_protection":{"status":"enabled"}}}'
```

**F2. Code scanning.** CodeQL default setup needs no workflow file and finds
injection, XSS and unsafe-redirect patterns in JS/TS. One call per repo:
`api -X PATCH "repos/$repo/code-scanning/default-setup" -f state=configured`.
It runs on PRs and weekly; its alerts feed `/codebase-audit` item 9.

**F3. Third-party action on a tag.** A tag can be moved to other code; a commit
SHA can't. GitHub's hardening guide recommends full SHAs for third-party actions.
The `actions/*` ones are GitHub's own and fine on major tags. Dependabot updates
SHA pins and keeps the comment current:

```yaml
- uses: lycheeverse/lychee-action@<full-sha> # v2.x.y
```

**F4. `.env` variants.** Next loads `.env.production`, `.env.development` and
`.env*.local`, and Nuxt reads `.env.*`. Ignore all of them except the template:

```gitignore
.env*
!.env.example
```

Repos that commit a non-secret `.env.development` would need a `!` line; none
do today.

**F5. `persist-credentials`.** `actions/checkout` writes the token into
`.git/config`, where later steps (including `npm ci` install scripts) can read
it. The token is read-only, so the risk is small. Add
`with: { persist-credentials: false }` to every checkout; nothing pushes.

**F6. Node version.** Under Node's release schedule, 22 has been in maintenance
since October 2025 and reaches end of life on 2027-04-30. 24 is in maintenance
until April 2028 and 26 is the active LTS. `auth` already uses 26. Pick one
(26 for the longest support), and change `.nvmrc`, `@types/node` and
`engines` together. Every repo's CI follows `.nvmrc`, so this is one PR per repo.

**F7. Sync by hand.** The 2026-12-07 update meant diffing four commands in six
repos, a `CLAUDE.md` edit and six PRs. The conformance check was also by hand.
Two small scripts would make both one command:

- `scripts/check-conformance.sh [REPO...]`: settings, ruleset, labels, security
  settings and the diff of each `core/` file. It prints the table in
  `docs/repo-conformance.md`.
- `bootstrap.sh --update`: overwrites only the files the template owns outright
  (`.claude/commands/*`), leaves the rest and lists what differs.

**F8. Untested parsing.** Bugs #5 and #8 were both in check-name parsing. A
`--print-checks` flag that prints the parsed list and exits before any `gh` call
would let `validate.yml` test `"unit, e2e"`, duplicates and `none,x` without a
token.

**F9.** Add a `# Next (stacks/next)` heading before `/.next`, like the Nuxt and
Lighthouse groups.

**F10.** If Next 16 or `eslint-config-next` doesn't support TypeScript 6 yet,
say so in a comment; otherwise use `^6` in both stacks.

**F11.** A short `SECURITY.md` says how to report a vulnerability privately
(GitHub private vulnerability reporting) and is shown on the repo's Security
tab. It matters most for the npm packages.

## Security summary

| Point                          | Status | Note                                                                               |
| ------------------------------ | ------ | ---------------------------------------------------------------------------------- |
| Secrets & config               | 🟡     | F1, F4. No secrets in the repo; `.env.example` convention in `core/CLAUDE.md`      |
| Dependencies & Actions         | 🟡     | F2, F3, F5. Dependabot on, read-only token, `permissions` set per workflow         |
| Authentication & authorization | ➖     | No app. The settings script uses the caller's `gh` login, which needs admin rights |
| Untrusted input                | 🟢     | Project name escaped in `bootstrap.sh`; no `github.event` text in `run:`           |
| Browser hardening              | ➖     | The stacks ship no app config (headers, CSP); each app's audit covers it           |
| Errors & data exposure         | 🟢     | Workflows print no secrets; artifacts hold Lighthouse reports and traces only      |

## Quick wins

1. F1 and F2: two calls in the settings script, then run them on every repo.
2. F4 and F9: `.gitignore`, one change.
3. F3 and F5: action pinning and `persist-credentials`.
4. F11: `SECURITY.md` in `core/`.

## Strengths

- Idempotent bootstrap and settings script, both safe to re-run; bootstrap is proven in CI.
- One CI workflow for every stack, through shared script names.
- Least privilege throughout: read-only token, per-workflow `permissions`, Actions can't approve PRs unless a repo opts in.
- Every decision is written down where it's used (comments in workflows, README sections).
- Findings and work are tracked as labelled issues, and the labels come from the script.

## Proposed plan

1. **Repo security settings** (F1, F2): extend `apply-repo-settings.sh`, then enable them on every repo. #28, #29
2. **Shared files hardening** (F3, F4, F5, F9, F11): one template PR, then synced to the repos. #30, #31, #35
3. **Node version** (F6, F10): template, then one PR per repo. #32
4. **Tooling** (F7, F8): conformance script and `bootstrap.sh --update`, then the parsing test. #33, #34
