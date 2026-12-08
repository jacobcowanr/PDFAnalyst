#!/bin/zsh
# Build, ad-hoc sign, install to /Applications, then run the checks.
# Stops at the first failure so a broken build never replaces the installed app.
set -euo pipefail
cd "$(dirname "$0")"

./scripts/package.sh

echo "== Installing to /Applications…"
osascript -e 'quit app "PDF Analyst"' >/dev/null 2>&1 || true
if [[ -d "/Applications/PDF Analyst.app" ]]; then
  mv "/Applications/PDF Analyst.app" "/tmp/PDF Analyst.previous-$(date +%Y%m%d-%H%M%S).app"
fi
ditto "dist/PDF Analyst.app" "/Applications/PDF Analyst.app"
codesign --verify "/Applications/PDF Analyst.app"
echo "   installed (previous copy moved to /tmp)"

./scripts/check.sh
