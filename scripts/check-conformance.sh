#!/usr/bin/env bash
# Checks repositories against this template, read-only. Prints a Markdown
# report and exits 1 if any required item fails.
#
#   scripts/check-conformance.sh [OWNER/REPO...]   (default: scripts/repos.txt)
#
# Required (fails the run):
# - settings: squash-only with PR_TITLE, branches deleted on merge, read-only
#   workflow token, a ruleset on the default branch
# - issue labels P0, P1, P2 and blocked
# - secret scanning with push protection, CodeQL (default setup or the repo's
#   own workflow), and private vulnerability reporting on public repos
# - the Claude commands in .claude/commands/ identical to core/ (bootstrap.sh
#   --update replaces them)
# Reported only: every other file in core/ that is missing or differs, since
# repos may add to them (CI steps, ignores). CLAUDE.md is never compared.
#
# Needs the gh CLI, logged in with read access to the repositories.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
command -v gh >/dev/null || { echo "gh CLI not found" >&2; exit 1; }

repos=("$@")
if [[ ${#repos[@]} -eq 0 ]]; then
  while IFS= read -r line; do
    line="${line%%#*}"
    line="${line//[[:space:]]/}"
    [[ -n "$line" ]] && repos+=("$line")
  done <"$root/scripts/repos.txt"
fi

failed=0
fail() { problems+=("$1"); failed=1; }

echo "# Repo conformance, $(date +%F)"
echo
echo "| Repo | Required | Files that differ (reported only) |"
echo "| --- | --- | --- |"

for repo in "${repos[@]}"; do
  problems=()
  info="$(gh api "repos/$repo" --jq '[.default_branch, .private, .allow_squash_merge, .allow_merge_commit, .allow_rebase_merge, .squash_merge_commit_title, .delete_branch_on_merge, (.security_and_analysis.secret_scanning.status // "off"), (.security_and_analysis.secret_scanning_push_protection.status // "off")] | map(tostring) | join(" ")')"
  read -r branch private squash merge rebase title delete secret push <<<"$info"

  [[ "$squash $merge $rebase" == "true false false" ]] || fail "not squash-only"
  [[ "$title" == "PR_TITLE" ]] || fail "squash title is $title"
  [[ "$delete" == "true" ]] || fail "branches kept on merge"
  [[ "$(gh api "repos/$repo/actions/permissions/workflow" --jq .default_workflow_permissions)" == "read" ]] ||
    fail "workflow token not read-only"
  [[ -n "$(gh api "repos/$repo/rulesets" --jq '.[] | select(.enforcement == "active") | .id')" ]] ||
    fail "no active ruleset"

  labels="$(gh api --paginate "repos/$repo/labels?per_page=100" --jq '.[].name')"
  for label in P0 P1 P2 blocked; do
    grep -qx "$label" <<<"$labels" || fail "label $label missing"
  done

  [[ "$secret" == "enabled" ]] || fail "secret scanning off"
  [[ "$push" == "enabled" ]] || fail "push protection off"
  codeql="$(gh api "repos/$repo/code-scanning/default-setup" --jq .state 2>/dev/null || echo unavailable)"
  if [[ "$codeql" != "configured" ]]; then
    own="$(gh api --paginate "repos/$repo/actions/workflows?per_page=100" \
      --jq '.workflows[] | select(.state == "active" and (.path | startswith(".github/")) and (.path | test("codeql"; "i"))) | .path')"
    [[ -n "$own" ]] || fail "no CodeQL"
  fi
  if [[ "$private" == "false" ]]; then
    [[ "$(gh api "repos/$repo/private-vulnerability-reporting" --jq .enabled 2>/dev/null)" == "true" ]] ||
      fail "private vulnerability reporting off"
  fi

  differs=()
  while IFS= read -r -d '' file; do
    rel="${file#"$root/core/"}"
    [[ "$rel" == "CLAUDE.md" ]] && continue
    # The raw media type returns the file as is; a missing file is a 404.
    if ! remote="$(gh api -H "Accept: application/vnd.github.raw" "repos/$repo/contents/$rel?ref=$branch" 2>/dev/null)"; then
      if [[ "$rel" == .claude/commands/* ]]; then fail "$rel missing"; else differs+=("$rel (missing)"); fi
      continue
    fi
    # $(...) drops trailing newlines, so compare both sides the same way.
    if [[ "$remote" != "$(cat "$file")" ]]; then
      if [[ "$rel" == .claude/commands/* ]]; then fail "$rel differs"; else differs+=("$rel"); fi
    fi
  done < <(find "$root/core" -type f ! -name .DS_Store -print0 | sort -z)

  required="ok"
  if [[ ${#problems[@]} -gt 0 ]]; then
    joined="$(IFS=';'; echo "${problems[*]}")"
    required="**${joined//;/; }**"
  fi
  listed="-"
  [[ ${#differs[@]} -eq 0 ]] || listed="$(printf "\`%s\`, " "${differs[@]}" | sed 's/, $//')"
  echo "| $repo | $required | $listed |"
done

exit "$failed"
