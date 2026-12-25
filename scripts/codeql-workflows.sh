# shellcheck shell=bash
# Sourced by apply-repo-settings.sh and check-conformance.sh.
#
# own_codeql_workflows OWNER/REPO prints the repo's own CodeQL workflows, one
# per line: active workflow files on the default branch that are named after
# CodeQL, run its action, or have uploaded CodeQL analyses. Prints nothing if
# there are none. Fails if none was found and GitHub couldn't be asked about all
# of them, since guessing "none" could break a repo's scanning.
own_codeql_workflows() {
  local repo="$1" paths path content analyses errors found="" present="" incomplete=false
  # gh prints an error body on stdout, so an answer counts only if the call worked.
  paths="$(gh api --paginate "repos/$repo/actions/workflows?per_page=100" \
    --jq '.workflows[] | select(.state == "active" and (.path | startswith(".github/"))) | .path')" || return 1
  errors="$(mktemp)"

  while IFS= read -r path; do
    [[ -n "$path" ]] || continue
    if content="$(gh api -H "Accept: application/vnd.github.raw+json" "repos/$repo/contents/$path" 2>"$errors")"; then
      present+="$path"$'\n'
      if grep -qi codeql <<<"$path" ||
        grep -Eq "^[[:space:]]*(-[[:space:]]+)?uses:[[:space:]]*[\"']?github/codeql-action/(init|analyze)@" <<<"$content"; then
        found+="$path"$'\n'
      fi
    elif ! grep -q "HTTP 404" "$errors"; then # 404: not on the default branch
      cat "$errors" >&2
      incomplete=true
    fi
  done <<<"$paths"

  # Catches a workflow that runs CodeQL some other way, such as a reusable one.
  # Default setup's own key is dynamic/..., and a deleted workflow keeps its key.
  if [[ -z "$found" && -n "$present" ]]; then
    if analyses="$(gh api "repos/$repo/code-scanning/analyses?tool_name=CodeQL&per_page=100" \
      --jq '.[].analysis_key | sub(":.*"; "")' 2>"$errors")"; then
      found="$(sort -u <<<"$analyses" | grep -Fx -f <(printf '%s' "$present") || true)"
    elif ! grep -q "no analysis found" "$errors"; then # what a new repo answers
      cat "$errors" >&2
      incomplete=true
    fi
  fi
  rm -f "$errors"

  if [[ -n "$found" ]]; then
    sort -u <<<"$found" | sed '/^$/d'
  elif $incomplete; then
    return 1
  fi
}
