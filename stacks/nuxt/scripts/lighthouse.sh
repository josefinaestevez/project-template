#!/usr/bin/env bash
# Builds the static site and runs Lighthouse CI on every page in lighthouserc.json.
# Thresholds and URLs live there. Reports go to .lighthouse/reports.
#
# Set BASE_PATH when the site is served under a sub-path, as on a GitHub
# Pages project site: BASE_PATH=/my-repo/ npm run lighthouse
# It must start and end with "/", as Nuxt's app.baseURL does.
# The URLs in lighthouserc.json must include the same path.
set -euo pipefail

cd "$(dirname "$0")/.."

base_path="${BASE_PATH:-/}"
# Segments can't start with a dot, so the copy below stays inside .lighthouse.
base_path_pattern='^/([A-Za-z0-9_~-][A-Za-z0-9._~-]*/)*$'
if [[ ! "$base_path" =~ $base_path_pattern ]]; then
  echo "Invalid BASE_PATH '$base_path': it must start and end with '/', for example /my-repo/." >&2
  exit 1
fi
NUXT_APP_BASE_URL="$base_path" npm run build

# Serve the build under its base path, like the real host does.
rm -rf .lighthouse
site_dir=".lighthouse/site${base_path%/}"
mkdir -p "$site_dir"
cp -R .output/public/. "$site_dir/"

status=0
npx lhci autorun || status=$?

if [[ -f .lighthouse/reports/manifest.json ]]; then
  # Kept with the reports, so the summary can be re-run without BASE_PATH.
  printf '%s' "$base_path" >.lighthouse/reports/base-path
  node scripts/lighthouse-summary.mjs
else
  echo "No Lighthouse reports were written; see the lhci output above." >&2
fi
exit "$status"
