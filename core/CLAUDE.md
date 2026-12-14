# CLAUDE.md

{{PROJECT_NAME}}: <one line on what it is and where it runs>. See `README.md`.

## Stack

- <framework and version>
- <styling, lint, format>
- Deployed by <workflow> from the default branch.

## Run, test, build

```sh
npm install
npm run dev
npm run lint
npm run format:check
npm run typecheck
npm run build
npm test
```

Every repo exposes these script names so CI (`.github/workflows/ci.yml`) and the
Claude commands work the same everywhere. Scripts a repo doesn't need can be
left out.

## Structure

```
<folder>/   <what lives there>
```

## Conventions

- Prettier: double quotes, semicolons, trailing commas (es5), 2 spaces, 120 columns; embedded code in `*.md` (fenced blocks) is left as written.
- Commits and PR titles are conventional commits (`feat:`, `fix:`, `chore:`, ...). PRs are squash-merged, so the PR title becomes the commit title.
- Documentation, commit messages and issues are in English.
- Never commit secrets; keep an `.env.example` for templates.

## Workflow

When the user reports bugs or change requests, don't start fixing them right
away. File each one as a GitHub issue first. Once they're collected, decide
together with the user how to tackle them.

Claude Code commands live in `.claude/commands/`, except `/code-review`, which is built into Claude Code:

- `/qa-feature <description>`: run before every deploy.
- `/qa-app`: full QA pass before releases or sharing the project.
- `/codebase-audit [path]`: periodic review of code quality, security and scalability.
- `/readme [focus]`: check the README against the code and rewrite it.
- `/seo-audit [pages]`: check crawlability, metadata, canonical URLs and structured data; run it again when pages or routes change.
- `/code-review high <PR>`: run after opening a PR, and fix what it finds before calling the PR ready.

Findings we keep from the other commands become GitHub issues labelled `P0`
(exploitable now or breaks the app), `P1` or `P2`; fixes close them (`Closes #N`).
`/code-review` findings are fixed in the PR itself, not filed as issues.

When you start work on an issue, assign it to the person who asked, before the
first commit (`gh api -X POST repos/{owner}/{repo}/issues/{n}/assignees -f 'assignees[]=<login>'`),
and put `Closes #N` in the PR body. `.github/workflows/project-status.yml` then
moves the issue to In progress on the project board, and the board moves it to
Done when the PR merges. Don't try to set the board's Status yourself: Claude
sessions can't reach GitHub Projects.

Reports are saved in `docs/codebase-audit.md`, `docs/seo-audit.md` and `docs/qa/`.
