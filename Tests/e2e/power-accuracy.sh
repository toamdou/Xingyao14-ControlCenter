#!/bin/bash
# E2E #1: Power accuracy & authority arbitration (pure-function truth table + real EC IORegistry).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
T="$(mktemp -d "${TMPDIR:?}/xy-power-e2e.XXXXXXXX")"
trap 'rm -rf "$T"' EXIT

echo "=== Power accuracy E2E ($(sw_vers -productVersion), $(sysctl -n hw.model)) ==="

# 1) Static audit: Telemetry.liveWatts must be a read-only alias of arbitratedLiveWatts,
#    never Double(apuMw)/1000; apuMw only in P1 collection / apuEstimateWatts / diagnostics.
echo "--- [A] Static audit: liveWatts / apuMw separation ---"
if grep -nE 'var liveWatts.*Double\((apuMw|socketMw)\)' Sources/XingyaoControlCenter/Telemetry.swift; then
  echo "FAIL liveWatts still falls back directly to apuMw/socketMw"
  exit 1
fi
GREP_LIVE="$(grep -nE 'var liveWatts|arbitratedLiveWatts = result.liveWatts|let apuEstimate = ' \
  Sources/XingyaoControlCenter/Telemetry.swift backend/PowerCodec.swift)"
echo "$GREP_LIVE"
echo "$GREP_LIVE" | grep -q 'var liveWatts: Double { arbitratedLiveWatts }'
echo "$GREP_LIVE" | grep -q 'arbitratedLiveWatts = result.liveWatts'
echo "$GREP_LIVE" | grep -q 'let apuEstimate = Double(max(0, apuMw)) / 1000.0'
echo "PASS static audit: liveWatts is arbitration-only; apuMw confined to apuEstimateWatts"

# 2) Compile backend/PowerCodec.swift standalone with a minimal Telemetry stub.
cat backend/PowerCodec.swift > "$T/PowerCodecStub.swift"
cat >> "$T/PowerCodecStub.swift" <<'STUB'

// Minimal stub: UniqueFormatter.powerText(_:) reads only these three fields.
struct Telemetry {
    var powerAuthority: PowerAuthority = .unavailable
    var arbitratedLiveWatts: Double = 0
    var powerIsEstimate: Bool = false
}
STUB
# Swift allows top-level expressions only in main.swift when compiling multiple files.
cp tests/e2e/PowerAccuracyHarness.swift "$T/main.swift"
swiftc -O "$T/PowerCodecStub.swift" "$T/main.swift" -o "$T/powerHarness"
# Ad-hoc sign the temporary test binary so sandboxed macOS runs it without stalling.
codesign --force --sign - "$T/powerHarness"

# 3) Run five-state truth table + real AppleSmartBattery IORegistry cross-check.
"$T/powerHarness"
echo "PASS tests/e2e/power-accuracy.sh"
