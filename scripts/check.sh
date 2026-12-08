#!/bin/zsh
# Runs the annotation round-trip check (ROUNDTRIP_OK) and the tools check (OPS_OK).
set -euo pipefail
cd "$(dirname "$0")/.."
T="${TMPDIR:-/tmp}/pdfanalyst-checks"
mkdir -p "$T/ops"

echo "== Round-trip check…"
swiftc -suppress-warnings Tests/make_test_pdf.swift -o "$T/make-test-pdf"
"$T/make-test-pdf" "$T/roundtrip-in.pdf"
swiftc -suppress-warnings Tests/roundtrip.swift -o "$T/roundtrip"
"$T/roundtrip" "$T/roundtrip-in.pdf" "$T/roundtrip-out.pdf"

echo "== Tools check…"
cp Tests/ops_check.swift "$T/ops/main.swift"
swiftc -suppress-warnings "$T/ops/main.swift" Sources/PDFAnalyst/PDFOps.swift \
  "Sources/PDFAnalyst/PDFOps+Text.swift" "Sources/PDFAnalyst/PDFOps+Office.swift" \
  "Sources/PDFAnalyst/PDFOps+Forms.swift" Sources/PDFAnalyst/SignatureStore.swift \
  Sources/PDFAnalyst/AIService.swift Sources/PDFAnalyst/AIAssistant.swift -o "$T/ops-check"
"$T/ops-check" "$T/roundtrip-in.pdf"
