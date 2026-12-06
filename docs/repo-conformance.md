# Repo conformance check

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

## Open question for the template

veyra, phase and jochi-portfolio name their CI job `check` and require it by
that name; the template's `ci.yml` and the README say `build`. Either rename the
template's job to `check` (it also covers lint and tests) or accept both. Not
changed here.
