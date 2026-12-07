#!/usr/bin/env bash
# Copies the shared setup into a project. Safe to re-run: files that already
# exist are left alone unless you pass --force or, for the Claude commands only,
# --update.
#
# --update is for a project that already uses the template: files the template
# owns outright (.claude/commands/) are replaced, new files are added, and every
# other file that differs from the template is listed for you to merge by hand,
# as is a command the template no longer has.
#
#   ./bootstrap.sh --stack nuxt [--target DIR] [--force | --update]
#   ./bootstrap.sh --list
#
# Then, for GitHub settings (rulesets, squash-only, Dependabot, secret scanning, CodeQL,
# private vulnerability reporting, issue labels):
#   scripts/apply-repo-settings.sh OWNER/REPO [--checks check,lighthouse]
set -euo pipefail

root="$(cd "$(dirname "$0")" && pwd)"
stack=""
target="."
force=false
update=false
updated=""  # a count only with --update
differs=()

usage() {
  echo "Usage: $0 --stack <name> [--target DIR] [--force | --update] | --list" >&2
  exit 2
}

list_stacks() {
  find "$root/stacks" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --stack) [[ $# -ge 2 ]] || usage; stack="$2"; shift 2 ;;
    --target) [[ $# -ge 2 ]] || usage; target="$2"; shift 2 ;;
    --force) force=true; shift ;;
    --update) update=true; shift ;;
    --list) list_stacks; exit 0 ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1" >&2; usage ;;
  esac
done

[[ -n "$stack" ]] || usage
! { $force && $update; } || { echo "--force and --update can't be combined." >&2; usage; }
! $update || updated=0
[[ -d "$root/stacks/$stack" ]] || {
  echo "Unknown stack '$stack'. Available: $(list_stacks | tr '\n' ' ')" >&2
  exit 1
}

mkdir -p "$target"
target="$(cd "$target" && pwd)"
project_name="$(basename "$target")"
# Escape what sed treats specially in a replacement (same result on bash 3.2 and 5.x).
escaped_name="$(printf '%s' "$project_name" | sed 's/[&|\\]/\\&/g')"
copied=0
skipped=0

# Copies every file under $1 into the target, keeping relative paths.
copy_tree() {
  local src="$1" file rel dest
  while IFS= read -r -d '' file; do
    rel="${file#"$src"/}"
    dest="$target/$rel"
    if [[ -e "$dest" && "$force" == false ]]; then
      if ! $update || [[ "$rel" == "CLAUDE.md" || "$rel" == "README.md" ]]; then
        # Filled-in templates always differ from the template; never compared.
        echo "  skip   $rel (exists)"
        skipped=$((skipped + 1))
        continue
      fi
      if cmp -s "$file" "$dest"; then
        skipped=$((skipped + 1))
        continue
      fi
      if [[ "$rel" != .claude/commands/* ]]; then
        echo "  differ $rel"
        differs+=("$rel")
        skipped=$((skipped + 1))
        continue
      fi
      cp -p "$file" "$dest"
      echo "  update $rel"
      updated=$((updated + 1))
      continue
    fi
    mkdir -p "$(dirname "$dest")"
    cp -p "$file" "$dest"
    # Fill the placeholder in text templates.
    if [[ "$rel" == "CLAUDE.md" || "$rel" == "README.md" ]]; then
      # Write back into the same file so its mode bits are kept.
      sed "s|{{PROJECT_NAME}}|$escaped_name|g" "$dest" >"$dest.tmp" && cat "$dest.tmp" >"$dest" && rm "$dest.tmp"
    fi
    echo "  copy   $rel"
    copied=$((copied + 1))
  done < <(find "$src" -type f ! -name .DS_Store ! -name stack.json -print0 | sort -z)
}

echo "Core files -> $target"
copy_tree "$root/core"
echo "Stack '$stack' -> $target"
copy_tree "$root/stacks/$stack"

# With --update: commands the template no longer has (removed or renamed).
if $update && [[ -d "$target/.claude/commands" ]]; then
  for file in "$target"/.claude/commands/*; do
    [[ -e "$file" && ! -e "$root/core/.claude/commands/${file##*/}" ]] &&
      differs+=(".claude/commands/${file##*/} (not in the template; delete it if it was removed there)")
  done
fi

# Lists what --update left for a manual merge. Called before every exit.
summary() {
  if $update && [[ ${#differs[@]} -gt 0 ]]; then
    echo "These differ from the template; merge what applies by hand (diff against $root/core or the stack):"
    printf '  %s\n' "${differs[@]}"
  fi
}

# Stack scripts, engines and dependencies are declared in stacks/<stack>/stack.json.
# Scripts and engines.node are added to the target's package.json only when missing; the
# dependencies are printed, not installed.
stack_pkg="$root/stacks/$stack/stack.json"
if [[ -f "$stack_pkg" && -f "$target/package.json" ]]; then
  if ! command -v npm >/dev/null; then
    echo "npm not found: add the scripts, engines and devDependencies from stacks/$stack/stack.json by hand." >&2
    summary
    echo "Partial: $copied copied, ${updated:+$updated updated, }$skipped skipped; package.json was not updated."
    exit 0
  fi
  echo "Scripts -> package.json"
  while IFS=$'\t' read -r name cmd; do
    current="$(cd "$target" && npm pkg get "scripts.$name" | tr -d '{}"')"
    if [[ -z "$current" || "$force" == true ]]; then
      (cd "$target" && npm pkg set "scripts.$name=$cmd")
      echo "  set    scripts.$name"
    else
      echo "  skip   scripts.$name (exists)"
    fi
  done < <(node -e '
    const s = require(process.argv[1]).scripts || {}
    for (const [k, v] of Object.entries(s)) console.log(k + "\t" + v)
  ' "$stack_pkg")
  engines="$(node -e 'console.log((require(process.argv[1]).engines || {}).node || "")' "$stack_pkg")"
  if [[ -n "$engines" ]]; then
    current="$(cd "$target" && npm pkg get engines.node | tr -d '{}"')"
    if [[ -z "$current" || "$force" == true ]]; then
      (cd "$target" && npm pkg set "engines.node=$engines")
      echo "  set    engines.node ($engines)"
    elif [[ "$current" == "$engines" ]]; then
      echo "  skip   engines.node (exists)"
    else
      echo "  keep   engines.node $current; the stack uses $engines with .nvmrc $(cat "$root/core/.nvmrc"). Align them, or re-run with --force." >&2
    fi
  fi
  # With their ranges, so npm doesn't pick newer versions than the stack was tested
  # with (typescript is ~6.0: typescript-eslint and eslint-config-next accept <6.1).
  deps="$(node -e 'console.log(Object.entries(require(process.argv[1]).devDependencies || {}).map(([k, v]) => JSON.stringify(k + "@" + v)).join(" "))' "$stack_pkg")"
  [[ -z "$deps" ]] || echo "Install the dev dependencies: npm install -D $deps"
elif [[ -f "$stack_pkg" ]]; then
  echo "No package.json in $target: add the scripts, engines and devDependencies from stacks/$stack/stack.json by hand."
fi

summary
echo "Done: $copied copied, ${updated:+$updated updated, }$skipped skipped."
