#!/bin/zsh
# Builds a release binary and wraps it in an ad-hoc signed "PDF Analyst.app" under dist/.
# With --zip, also writes dist/PDF-Analyst-<version>-macOS.zip for a GitHub release.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== Building (release)…"
LOG="${TMPDIR:-/tmp}/pdfanalyst-build.log"
if ! swift build -c release > "$LOG" 2>&1; then
  echo "BUILD FAILED. Errors:"
  grep -E "error:" -A6 "$LOG" | grep -v "Failed frontend command" | head -80
  echo "(full log: $LOG)"
  exit 1
fi
BIN="$(swift build -c release --show-bin-path)/PDFAnalyst"
[[ -x "$BIN" ]] || { echo "Build reported success but $BIN is missing"; exit 1; }

echo "== Bundling and signing…"
APP="dist/PDF Analyst.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/PDF Analyst"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --deep -s - "$APP"
codesign --verify "$APP"
echo "   $APP"

if [[ "${1:-}" == "--zip" ]]; then
  VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
  ZIP="dist/PDF-Analyst-$VERSION-macOS.zip"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "   $ZIP"
fi
