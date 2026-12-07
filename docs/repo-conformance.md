# Repo conformance check

From 2026-12-07, `scripts/check-conformance.sh` runs this check (see the README);
the sections below are the manual checks before it existed.

Checked on 2026-12-06 (read-only): GitHub settings, ruleset, workflow token and
the shared files in `core/`, for each repo against this template. Files that
only differ in a comment or wording are not listed.

## This repo

Follows its own rules: squash-only, branch deleted on merge, `PR_TITLE`, ruleset
on `master`, read-only token, Dependabot, the same `.prettierrc`. Gaps fixed with
this report: PR template and weekly link check added. No `CLAUDE.md` and no
`package.json` (so the shared script names don't apply): intentional.

## Other repos

| Repo            | Settings                                          | Real gaps                                         | Issue                                                                              |
| --------------- | ------------------------------------------------- | ------------------------------------------------- | ---------------------------------------------------------------------------------- |
| veyra           | conforms                                          | Prettier config (`trailingComma`), no `typecheck` | [veyra#122](https://github.com/josefinaestevez/veyra/issues/122)                   |
| phase           | conforms                                          | none                                              | -                                                                                  |
| ui              | conforms, no required checks (intended)           | no `links.yml`                                    | [ui#61](https://github.com/josefinaestevez/ui/issues/61)                           |
| auth            | merge and rebase allowed, no ruleset (plan limit) | many shared files missing                         | [auth#18](https://github.com/josefinaestevez/auth/issues/18)                       |
| jochi-portfolio | conforms                                          | no Prettier config, no root `package.json`        | [jochi-portfolio#59](https://github.com/josefinaestevez/jochi-portfolio/issues/59) |
| work-portfolio  | conforms                                          | old Prettier style, no `ci.yml`, no `test` script | [work-portfolio#45](https://github.com/josefinaestevez/work-portfolio/issues/45)   |

## Resolved

veyra, phase and jochi-portfolio require a CI job named `check`, so the
template's job and default required check were renamed from `build` to `check`
(#14). work-portfolio still requires `build`; see work-portfolio#45.

## Re-check, 2026-12-07

Settings conform in every repo: squash-only with `PR_TITLE`, branches deleted
on merge, read-only workflow token, and a ruleset on the default branch. auth
now has its ruleset. work-portfolio has no `ci.yml` on purpose: its
`pages.yml` runs the required `check` job before deploying.

The shared files differ only where a repo adds to them (CI steps, Dependabot
directories, ignores). `.vscode/settings.json` is not in any repo yet; that is
#18.

Labels `P0`, `P1`, `P2` and `blocked` now exist in every repo, and
`scripts/apply-repo-settings.sh` creates them from now on. The updated commands
(`/codebase-audit` with security and scalability, `/readme`, findings tracked as
issues) went to every repo:
[ui#68](https://github.com/josefinaestevez/ui/pull/68),
[auth#41](https://github.com/josefinaestevez/auth/pull/41),
[jochi-portfolio#65](https://github.com/josefinaestevez/jochi-portfolio/pull/65),
[work-portfolio#54](https://github.com/josefinaestevez/work-portfolio/pull/54),
[veyra#129](https://github.com/josefinaestevez/veyra/pull/129),
[phase#117](https://github.com/josefinaestevez/phase/pull/117).
