#!/bin/zsh
# Build, ad-hoc sign, install to /Applications, and run the annotation round-trip check.
# Stops at the first failure so a broken build never replaces the installed app.
set -euo pipefail
cd "$(dirname "$0")"

echo "== Building (release)…"
if ! swift build -c release > /tmp/pdfanalyst-build.log 2>&1; then
  echo "BUILD FAILED. Errors:"
  grep -E "error:" -A6 /tmp/pdfanalyst-build.log | grep -v "Failed frontend command" | head -80
  echo "(full log: /tmp/pdfanalyst-build.log)"
  exit 1
fi
BIN="$(swift build -c release --show-bin-path)/PDFAnalyst"
[[ -x "$BIN" ]] || { echo "Build reported success but $BIN is missing"; exit 1; }
echo "   built $BIN"

echo "== Bundling and signing…"
STAGE="$(mktemp -d)/PDF Analyst.app"
mkdir -p "$STAGE/Contents/MacOS" "$STAGE/Contents/Resources"
cp "$BIN" "$STAGE/Contents/MacOS/PDF Analyst"
cp Resources/Info.plist "$STAGE/Contents/"
cp Resources/AppIcon.icns "$STAGE/Contents/Resources/"
codesign --force --deep -s - "$STAGE"
codesign --verify "$STAGE"

echo "== Installing to /Applications…"
osascript -e 'quit app "PDF Analyst"' >/dev/null 2>&1 || true
if [[ -d "/Applications/PDF Analyst.app" ]]; then
  mv "/Applications/PDF Analyst.app" "/tmp/PDF Analyst.previous-$(date +%Y%m%d-%H%M%S).app"
fi
ditto "$STAGE" "/Applications/PDF Analyst.app"
codesign --verify "/Applications/PDF Analyst.app"
echo "   installed (previous copy moved to /tmp)"

echo "== Round-trip check…"
swiftc -suppress-warnings Tests/make_test_pdf.swift -o /tmp/pa-make-test-pdf
/tmp/pa-make-test-pdf /tmp/pa-roundtrip-in.pdf
swiftc -suppress-warnings Tests/roundtrip.swift -o /tmp/pa-roundtrip
/tmp/pa-roundtrip /tmp/pa-roundtrip-in.pdf /tmp/pa-roundtrip-out.pdf

echo "== Tools check…"
mkdir -p /tmp/pa-ops-build && cp Tests/ops_check.swift /tmp/pa-ops-build/main.swift
swiftc -suppress-warnings /tmp/pa-ops-build/main.swift Sources/PDFAnalyst/PDFOps.swift "Sources/PDFAnalyst/PDFOps+Text.swift" "Sources/PDFAnalyst/PDFOps+Office.swift" Sources/PDFAnalyst/SignatureStore.swift -o /tmp/pa-ops-check
/tmp/pa-ops-check /tmp/pa-roundtrip-in.pdf
