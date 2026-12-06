#!/usr/bin/env bash
# Builds the static site and runs Lighthouse CI on every page in lighthouserc.json.
# Thresholds and URLs live there. Reports go to .lighthouse/reports.
#
# Set BASE_PATH when the site is served under a sub-path, as on a GitHub
# Pages project site: BASE_PATH=/my-repo/ npm run lighthouse
# The URLs in lighthouserc.json must include the same path.
set -euo pipefail

cd "$(dirname "$0")/.."

base_path="${BASE_PATH:-/}"
NUXT_APP_BASE_URL="$base_path" npm run build

# Serve the build under its base path, like the real host does.
rm -rf .lighthouse
site_dir=".lighthouse/site${base_path%/}"
mkdir -p "$site_dir"
cp -R .output/public/. "$site_dir/"

status=0
npx lhci autorun || status=$?

if [[ -f .lighthouse/reports/manifest.json ]]; then
  node scripts/lighthouse-summary.mjs
else
  echo "No Lighthouse reports were written; see the lhci output above." >&2
fi
exit "$status"
