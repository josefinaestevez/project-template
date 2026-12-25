#!/usr/bin/env bash
# Applies the standard GitHub settings to a repository. Safe to re-run.
#
#   scripts/apply-repo-settings.sh OWNER/REPO [--checks check,lighthouse|none] [--check NAME]... [--allow-actions-prs] [--dry-run]
#   scripts/apply-repo-settings.sh [--checks ...] [--check NAME]... --print-checks   (parsed names only, no GitHub calls)
#
# - squash-only merging; the PR title is the commit title and the branch
#   commits are the body (keeps Co-Authored-By lines)
# - merged branches are deleted; wiki and projects are off
# - Dependabot alerts and security updates on
# - the default workflow token is read-only and Actions can't create or approve
#   PRs (`--allow-actions-prs` keeps that on, for repos where a workflow opens
#   PRs, such as changesets or release-please)
# - a ruleset on the default branch: no deletion, no force-push, PRs required,
#   and the given status checks must pass (`--checks none` skips that rule,
#   for repos whose PRs don't all get CI, such as bot-opened release PRs)
# - the issue labels the Claude commands use: P0, P1, P2 and blocked
# - secret scanning with push protection and CodeQL code scanning (default
#   setup, left alone if the repo has its own CodeQL workflow): free for public
#   repos, private ones need a paid add-on this script doesn't enable
# - private vulnerability reporting (public repos only; skipped on private ones)
# - the security settings run last: a refusal is printed and the script exits
#   1, but the other settings are already applied
#
# Needs the gh CLI, logged in with admin rights on the repository.
set -euo pipefail

usage() {
  echo "Usage: $0 OWNER/REPO [--checks check,lighthouse|none] [--check NAME]... [--allow-actions-prs] [--dry-run]" >&2
  echo "       $0 [--checks ...] [--check NAME]... --print-checks   (print the parsed check names; no GitHub calls)" >&2
  exit 2
}

repo=""
checks="check"      # newline-separated names, so a name may contain commas
checks_given=false
dry_run=false
actions_prs=false
print_checks=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --checks)
      [[ $# -ge 2 ]] || usage
      if $checks_given; then checks+=$'\n'"${2//,/$'\n'}"; else checks="${2//,/$'\n'}"; checks_given=true; fi
      shift 2 ;;
    --check)
      [[ $# -ge 2 ]] || usage
      if $checks_given; then checks+=$'\n'"$2"; else checks="$2"; checks_given=true; fi
      shift 2 ;;
    --allow-actions-prs) actions_prs=true; shift ;;
    --dry-run) dry_run=true; shift ;;
    --print-checks) print_checks=true; shift ;;
    -h|--help) usage ;;
    -*) echo "Unknown option: $1" >&2; usage ;;
    *) [[ -z "$repo" ]] || usage; repo="$1"; shift ;;
  esac
done

[[ "$repo" == */* ]] || $print_checks || usage

# Names are newline-separated here (see above). Trim the whitespace around each
# one, so "unit, e2e" does not create a check named " e2e" that
# never reports and blocks every PR. Spaces and commas inside a name stay.
trimmed=""
count=0
has_none=false
while IFS= read -r name; do
  name="${name#"${name%%[![:space:]]*}"}"
  name="${name%"${name##*[![:space:]]}"}"
  if [[ -z "$name" ]]; then
    echo "Invalid check list: empty check name." >&2
    exit 2
  fi
  # The same name given twice (e.g. --checks unit,e2e --check unit) counts once.
  [[ $'\n'"$trimmed"$'\n' == *$'\n'"$name"$'\n'* ]] && continue
  [[ "$name" == "none" ]] && has_none=true
  trimmed+="${trimmed:+$'\n'}$name"
  count=$((count + 1))
done <<<"$checks"
if $has_none && [[ $count -gt 1 ]]; then
  echo "Invalid check list: 'none' means no required checks and cannot be combined with other names." >&2
  exit 2
fi
checks="$trimmed"
if $print_checks; then
  printf '%s\n' "$checks"
  exit 0
fi
command -v gh >/dev/null || { echo "gh CLI not found" >&2; exit 1; }
command -v jq >/dev/null || { echo "jq not found" >&2; exit 1; }

# Runs a gh api call, or only prints it with --dry-run (with the body, when it
# is read from stdin).
api() {
  if $dry_run; then
    echo "[dry-run] gh api $*"
    if [[ " $* " == *" --input - "* ]]; then cat; fi
  else
    gh api "$@" --silent
  fi
}

repo_info="$(gh api "repos/$repo" --jq '"\(.default_branch) \(.private)"')"
read -r default_branch is_private <<<"$repo_info"
ruleset_name="$default_branch protection"

echo "Repository settings for $repo"
api -X PATCH "repos/$repo" \
  -F allow_squash_merge=true -F allow_merge_commit=false -F allow_rebase_merge=false \
  -f squash_merge_commit_title=PR_TITLE -f squash_merge_commit_message=COMMIT_MESSAGES \
  -F delete_branch_on_merge=true -F has_wiki=false -F has_projects=false

echo "Dependabot alerts and security updates"
api -X PUT "repos/$repo/vulnerability-alerts"
api -X PUT "repos/$repo/automated-security-fixes"

echo "Workflow token: read-only (Actions may open PRs: $actions_prs)"
api -X PUT "repos/$repo/actions/permissions/workflow" \
  -f default_workflow_permissions=read -F can_approve_pull_request_reviews="$actions_prs"

# Before the ruleset, which fails on plans without rulesets for private repos.
echo "Issue labels"
while IFS='|' read -r name color description; do
  if $dry_run; then
    echo "[dry-run] gh label create $name --force"
  else
    gh label create "$name" -R "$repo" --color "$color" --description "$description" --force >/dev/null
  fi
done <<'LABELS'
P0|B60205|Highest priority
P1|D93F0B|High priority
P2|FBCA04|Normal priority
blocked|6A737D|Waiting on something before work can continue
LABELS

echo "Ruleset '$ruleset_name' (required checks: ${checks//$'\n'/, })"
body="$(jq -n --arg name "$ruleset_name" --arg checks "$checks" '{
  name: $name,
  target: "branch",
  enforcement: "active",
  conditions: { ref_name: { include: ["~DEFAULT_BRANCH"], exclude: [] } },
  rules: [
    { type: "deletion" },
    { type: "non_fast_forward" },
    { type: "pull_request", parameters: {
        allowed_merge_methods: ["squash"],
        dismiss_stale_reviews_on_push: false,
        require_code_owner_review: false,
        require_last_push_approval: false,
        required_approving_review_count: 0,
        required_review_thread_resolution: false } }
  ] + (if $checks == "none" then [] else [
    { type: "required_status_checks", parameters: {
        strict_required_status_checks_policy: false,
        required_status_checks: ($checks | split("\n") | map({ context: . })) } }
  ] end)
}')"

existing_id="$(gh api "repos/$repo/rulesets" --jq ".[] | select(.name == \"$ruleset_name\") | .id")"
if [[ -n "$existing_id" ]]; then
  echo "  updating ruleset $existing_id"
  if $dry_run; then
    echo "[dry-run] gh api -X PUT repos/$repo/rulesets/$existing_id"
  else
    gh api -X PUT "repos/$repo/rulesets/$existing_id" --input - --silent <<<"$body"
  fi
else
  echo "  creating ruleset"
  if $dry_run; then
    echo "[dry-run] gh api -X POST repos/$repo/rulesets"
  else
    gh api -X POST "repos/$repo/rulesets" --input - --silent <<<"$body"
  fi
fi

# The security settings come last and never stop the script: they can be refused for reasons
# that don't make the settings above wrong (plan, org policy, a setup already
# running). Each refusal is printed, and the script then exits 1.
warnings=0
optional_api() {
  local out
  if $dry_run; then
    api "$@"
    return
  fi
  if ! out="$(gh api "$@" 2>&1 >/dev/null)"; then
    echo "  not applied: $out" >&2
    warnings=$((warnings + 1))
  fi
}

echo "Secret scanning and push protection"
optional_api -X PATCH "repos/$repo" --input - <<<'{"security_and_analysis":{"secret_scanning":{"status":"enabled"},"secret_scanning_push_protection":{"status":"enabled"}}}'

# Lets people report a vulnerability privately (SECURITY.md points there).
# GitHub offers it on public repos only.
echo "Private vulnerability reporting"
if [[ "$is_private" == "true" ]]; then
  echo "  skipped: public repos only"
else
  optional_api -X PUT "repos/$repo/private-vulnerability-reporting"
fi

# Default setup makes the uploads of a repo's own CodeQL workflow fail, so a
# repo with one is left alone: an active workflow that is named after CodeQL or
# runs its action, or past CodeQL analyses from a workflow file (default setup's
# own key is dynamic/...). Prints those workflows, one per line, and fails if
# GitHub couldn't be asked, since guessing "none" could break a repo's scanning.
own_codeql_workflows() {
  local paths path content analyses errors
  # gh prints an error body on stdout, so an answer counts only if the call worked.
  paths="$(gh api --paginate "repos/$repo/actions/workflows?per_page=100" \
    --jq '.workflows[] | select(.state == "active" and (.path | startswith(".github/"))) | .path')" || return 1
  errors="$(mktemp)"
  while IFS= read -r path; do
    [[ -n "$path" ]] || continue
    if grep -qi codeql <<<"$path"; then
      echo "$path"
    elif content="$(gh api -H "Accept: application/vnd.github.raw+json" "repos/$repo/contents/$path" 2>"$errors")"; then
      if grep -Eq 'github/codeql-action/(init|analyze)@' <<<"$content"; then echo "$path"; fi
    elif ! grep -q "HTTP 404" "$errors"; then # 404: not on the default branch
      cat "$errors" >&2
      rm -f "$errors"
      return 1
    fi
  done <<<"$paths"
  if analyses="$(gh api "repos/$repo/code-scanning/analyses?tool_name=CodeQL&per_page=100" \
    --jq '.[].analysis_key | select(startswith(".github/")) | sub(":.*"; "")' 2>"$errors")"; then
    echo "$analyses"
  elif ! grep -q "no analysis found" "$errors"; then # what a new repo answers
    cat "$errors" >&2
    rm -f "$errors"
    return 1
  fi
  rm -f "$errors"
}

echo "Code scanning (CodeQL default setup)"
if ! own_codeql="$(own_codeql_workflows)"; then
  echo "  not applied: couldn't check whether the repo has its own CodeQL workflow" >&2
  warnings=$((warnings + 1))
else
  own_codeql="$(sort -u <<<"$own_codeql" | sed '/^$/d')"
  if [[ -n "$own_codeql" ]]; then
    echo "  skipped: the repo has its own CodeQL workflow (${own_codeql//$'\n'/, })"
  else
    optional_api -X PATCH "repos/$repo/code-scanning/default-setup" -f state=configured
    $dry_run || echo "  set up in the background; results appear on the repo's Security tab"
  fi
fi

if [[ $warnings -gt 0 ]]; then
  echo "Done, with $warnings setting(s) not applied (see above)." >&2
  exit 1
fi
echo "Done."
