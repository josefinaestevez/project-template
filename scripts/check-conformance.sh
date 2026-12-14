#!/usr/bin/env bash
# Checks repositories against this template, read-only. Prints a Markdown
# report and exits 1 if any required item fails.
#
#   scripts/check-conformance.sh [OWNER/REPO...]   (default: scripts/repos.txt)
#
# Required (fails the run):
# - settings: squash-only with PR_TITLE, branches deleted on merge, read-only
#   workflow token, and the default branch protected (PRs, no force-push or
#   deletion), whichever ruleset sets it
# - issue labels P0, P1, P2 and blocked
# - a GitHub About description (/readme proposes one)
# - secret scanning with push protection, CodeQL (default setup or the repo's
#   own workflow), and private vulnerability reporting on public repos
# - the Claude commands in .claude/commands/ identical to core/ (bootstrap.sh
#   --update replaces them)
# Reported only: every other file in core/ that is missing or differs, since
# repos may add to them (CI steps, ignores), and commands the template doesn't
# have, an About with no topics, and a missing PROJECT_TOKEN secret (for
# .github/workflows/project-status.yml). CLAUDE.md is never compared. A repo that
# can't be read gets its own row.
# Private repos skip the scanning checks (public-only for free), and classic
# branch protection is noted rather than failed.
#
# Needs the gh CLI, logged in with admin rights on the repositories: the
# security settings and the workflow token are only visible to admins, and
# without them they are reported as unknown.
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

if [[ ${#repos[@]} -eq 0 ]]; then
  echo "No repositories given, and none in scripts/repos.txt." >&2
  exit 2
fi

failed=0
err="$(mktemp)"
trap 'rm -f "$err"' EXIT
fail() { problems+=("$1"); failed=1; }

echo "# Repo conformance, $(date +%F)"
echo
echo "| Repo | Required | Reported only |"
echo "| --- | --- | --- |"

# Admin-only data (security settings, workflow token, private reporting) comes
# back empty or refused without admin rights; that is reported as unknown.
admin() { problems+=("$1 unknown (needs admin)"); failed=1; }

for repo in "${repos[@]}"; do
  problems=()
  # Any failed call for one repo is reported in its row; the run goes on.
  if ! info="$(gh api "repos/$repo" --jq '[.default_branch, .private, .allow_squash_merge, .allow_merge_commit, .allow_rebase_merge, .squash_merge_commit_title, .delete_branch_on_merge, (.security_and_analysis.secret_scanning.status // "unknown"), (.security_and_analysis.secret_scanning_push_protection.status // "unknown"), ((.description // "") | length), (.topics | length)] | map(tostring) | join(" ")' 2>/dev/null)"; then
    echo "| $repo | **can't read the repository** | - |"
    failed=1
    continue
  fi
  read -r branch private squash merge rebase title delete secret push description topics <<<"$info"
  differs=()

  # The About box: /readme proposes the description, website and topics.
  [[ "$description" -gt 0 ]] || fail "no description"
  [[ "$topics" -gt 0 ]] || differs+=("no topics")

  # Merge settings are left out (null) for users without push or admin rights.
  if [[ "$squash" == "null" ]]; then
    admin "merge settings"
  else
    [[ "$squash $merge $rebase" == "true false false" ]] || fail "not squash-only"
    [[ "$title" == "PR_TITLE" ]] || fail "squash title is $title"
    [[ "$delete" == "true" ]] || fail "branches kept on merge"
  fi
  if token="$(gh api "repos/$repo/actions/permissions/workflow" --jq .default_workflow_permissions 2>/dev/null)"; then
    [[ "$token" == "read" ]] || fail "workflow token not read-only"
  else
    admin "workflow token"
  fi
  # The rules in force on the default branch, whichever ruleset sets them.
  if ! rules="$(gh api "repos/$repo/rules/branches/$branch" --jq '.[].type' 2>/dev/null)"; then
    fail "can't read the default branch rules"
  elif [[ -z "$rules" ]] && gh api "repos/$repo/branches/$branch/protection" --silent 2>/dev/null; then
    # Classic branch protection instead of a ruleset: protected, but not as
    # apply-repo-settings.sh sets it up.
    differs+=("default branch uses classic protection, not a ruleset")
  else
    for rule in pull_request non_fast_forward deletion; do
      grep -qx "$rule" <<<"$rules" || fail "default branch lacks rule $rule"
    done
  fi

  if labels="$(gh api --paginate "repos/$repo/labels?per_page=100" --jq '.[].name' 2>/dev/null)"; then
    for label in P0 P1 P2 blocked; do
      grep -qx "$label" <<<"$labels" || fail "label $label missing"
    done
  else
    fail "can't read labels"
  fi

  # Scanning and private reporting are free on public repos only (see
  # apply-repo-settings.sh), so a private repo is noted, not failed.
  if [[ "$private" == "true" ]]; then
    differs+=("private repo: scanning and private reporting not checked")
  else
    case "$secret" in enabled) ;; unknown) admin "secret scanning" ;; *) fail "secret scanning off" ;; esac
    case "$push" in enabled) ;; unknown) admin "push protection" ;; *) fail "push protection off" ;; esac
    if ! codeql="$(gh api "repos/$repo/code-scanning/default-setup" --jq .state 2>/dev/null)"; then
      codeql="unknown"
    fi
    if [[ "$codeql" != "configured" ]]; then
      own="$(gh api --paginate "repos/$repo/actions/workflows?per_page=100" \
        --jq '.workflows[] | select(.state == "active" and (.path | startswith(".github/")) and (.path | test("codeql"; "i"))) | .path' 2>/dev/null || true)"
      if [[ -z "$own" ]]; then
        if [[ "$codeql" == "unknown" ]]; then admin "CodeQL"; else fail "no CodeQL"; fi
      fi
    fi
  fi
  if [[ "$private" == "false" ]]; then
    if pvr="$(gh api "repos/$repo/private-vulnerability-reporting" --jq .enabled 2>/dev/null)"; then
      [[ "$pvr" == "true" ]] || fail "private vulnerability reporting off"
    else
      admin "private vulnerability reporting"
    fi
  fi

  while IFS= read -r -d '' file; do
    rel="${file#"$root/core/"}"
    [[ "$rel" == "CLAUDE.md" ]] && continue
    # The raw media type returns the file as is. Only a 404 means missing.
    if ! remote="$(gh api -H "Accept: application/vnd.github.raw" "repos/$repo/contents/$rel?ref=$branch" 2>"$err")"; then
      if grep -q "HTTP 404" "$err"; then
        if [[ "$rel" == .claude/commands/* ]]; then fail "$rel missing"; else differs+=("$rel (missing)"); fi
      else
        fail "can't fetch $rel"
      fi
      continue
    fi
    # $(...) drops trailing newlines, so compare both sides the same way.
    if [[ "$remote" != "$(cat "$file")" ]]; then
      if [[ "$rel" == .claude/commands/* ]]; then fail "$rel differs"; else differs+=("$rel"); fi
    fi
  done < <(find "$root/core" -type f ! -name .DS_Store -print0 | sort -z)
  # A command the template no longer has (removed or renamed) is listed, not
  # failed: a repo may also keep a command of its own.
  # gh prints an error body on stdout, so use the names only when the call worked.
  if names="$(gh api "repos/$repo/contents/.claude/commands?ref=$branch" --jq '.[] | select(.type == "file") | .name' 2>/dev/null)"; then
    while IFS= read -r name; do
      [[ -n "$name" && ! -e "$root/core/.claude/commands/$name" ]] && differs+=(".claude/commands/$name (not in the template)")
    done <<<"$names"
  fi

  # The project-status workflow needs this secret; only admins can list secrets.
  if secrets="$(gh api "repos/$repo/actions/secrets?per_page=100" --jq '.secrets[].name' 2>/dev/null)"; then
    grep -qx PROJECT_TOKEN <<<"$secrets" || differs+=("no PROJECT_TOKEN secret (project board isn't updated)")
  else
    differs+=("PROJECT_TOKEN secret unknown (needs admin)")
  fi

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
