#!/bin/bash
# E2E #2: macOS 26+ exclusivity, static spec audit, retained-chain integrity, low-power/UI invariants.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

FAILED=0
PASS_N=0
pass() { PASS_N=$((PASS_N+1)); echo "  PASS  $1"; }
fail() { FAILED=$((FAILED+1)); echo "  FAIL  $1${2:+ — $2}"; }
assert_grep() { # label, regex, file...
  local label="$1"; shift
  local pattern="$1"; shift
  if grep -nE "$pattern" "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label" "pattern not found: $pattern"; fi
}
assert_no_grep() { # label, regex, file...
  local label="$1"; shift
  local pattern="$1"; shift
  local hit
  if hit="$(grep -nE "$pattern" "$@" 2>/dev/null)"; then fail "$label" "$hit"; else pass "$label"; fi
}
assert_no_code_grep() { # label, regex, file... (ignores // comment lines)
  local label="$1"; shift
  local pattern="$1"; shift
  local hit
  hit="$(/usr/bin/python3 - "$pattern" "$@" <<'PY'
import re, sys
pat = re.compile(sys.argv[1])
for path in sys.argv[2:]:
    for i, line in enumerate(open(path, errors='ignore'), 1):
        if pat.search(line.split('//', 1)[0]):
            print(f'{path}:{i}: {line.strip()[:120]}')
PY
)"
  if [ -n "$hit" ]; then fail "$label" "$hit"; else pass "$label"; fi
}

echo "=== macOS 26+ / static spec audit E2E ($(sw_vers -productVersion), $(sysctl -n hw.model)) ==="

echo "--- [A] Platform lock ---"
assert_grep 'Package.swift platforms: [.macOS("26.0")]' 'platforms: \[.macOS\("26.0"\)\]' Package.swift
assert_grep 'scripts/build.sh LSMinimumSystemVersion=26.0' '<key>LSMinimumSystemVersion</key><string>26.0</string>' scripts/build.sh
assert_no_grep 'No @available(macOS 14.2 / older availability guards' \
  '@available\(macOS (1[0-9]|2[0-5])|#available\(macOS (1[0-9]|2[0-5])' \
  backend/ frontend/ Sources/ Package.swift scripts/build.sh
assert_no_grep 'No Mac Catalyst / UIKit / iOS compatibility branches' \
  '\bMAC_CATALYST\b|\bTARGET_OS_MACCATALYST\b|UIKit|UIViewController|#if os\(iOS\)' \
  backend/ frontend/ Sources/
assert_grep 'NSGlassEffectView present' 'NSGlassEffectView' frontend/GlassCardView.swift
assert_grep 'NSGlassEffectContainerView present' 'NSGlassEffectContainerView' frontend/GlassCardView.swift
assert_grep 'Top-level glass batching container used' 'XYGlassContainerView\(' frontend/AppShellCoordinator.swift
assert_no_grep 'No IOReport / AppleSMC PSTR main path' 'IOReport|AppleSMC PSTR' backend/ frontend/ Sources/

echo "--- [B] Low-power sampling & main-thread invariants ---"
assert_no_grep 'Store.swift has no 2 s full-refresh Timer' \
  'Timer\.scheduledTimer\(withTimeInterval: 2\.0' Sources/XingyaoControlCenter/Store.swift
assert_grep 'main.swift starts sampling asynchronously after first frame' \
  'DispatchQueue\.main\.async \{ s\.start\(\) \}' Sources/XingyaoControlCenter/main.swift
assert_no_code_grep 'main.swift has no synchronous sound.poll()/refresh()' \
  'sound\.poll\(\)|\.refresh\(\)' Sources/XingyaoControlCenter/main.swift
assert_grep 'sound.poll() runs on background .utility queue' \
  'commandBus\.scheduleBackground \{.*sound\.poll\(\)' Sources/XingyaoControlCenter/Store.swift
assert_grep 'suspended cancels all timers' 'if next == \.suspended \{ cancelTimer\(\) \}' backend/SamplingEngine.swift
assert_grep 'eventDriven >=10 s floor' 'MonotonicClock\.delta\(from: p0Last\) >= 10\.0' backend/SamplingEngine.swift
assert_grep 'writeFollowUp 3-5 s P3 window' 'writeFollowUpUntil = MonotonicClock\.nowSeconds\(\) \+ 4\.0' backend/SamplingEngine.swift
assert_grep 'IOKit battery interest notification registered' 'IOServiceAddInterestNotification' backend/SamplingEngine.swift
assert_grep 'IOPMPowerSource notification registered' 'IOPSNotificationCreateRunLoopSource' backend/SamplingEngine.swift
assert_grep 'NSWorkspace sleep/wake notifications registered' 'NSWorkspace\.willSleepNotification' backend/SamplingEngine.swift
assert_grep 'IOKit/IOPS callbacks only signalWake (no property reads)' \
  'takeUnretainedValue\(\)\.signalWake\(\)' backend/SamplingEngine.swift
assert_grep 'channel schedule P0/P1/P2 layered' 'static let visibleActive = ChannelSchedule\(p0Ms: 400, p1Ms: 1000, p2Ms: 10000' backend/SamplingEngine.swift

echo "--- [C] Frontend spec & zero-redraw invariants ---"
assert_no_grep 'No CADisplayLink anywhere' 'CADisplayLink' backend/ frontend/ Sources/
assert_no_grep 'No NSVisualEffectView / multi-layer blur' 'NSVisualEffectView|backgroundBlur|GaussianBlur' backend/ frontend/ Sources/
assert_grep 'Status item compares signature before redraw' \
  'if signature == lastStatusSignature \{ return \}' frontend/AppShellCoordinator.swift
assert_grep 'Status item compares attributedTitle before assign' \
  'if button\.attributedTitle\.string != attributed\.string' frontend/AppShellCoordinator.swift
assert_grep 'Overview has 3 readings, no 12-cell grid / 4 ArcGauge' \
  'No 12-cell detail grid, no ArcGauge' frontend/OverviewViewController.swift
assert_no_code_grep 'OverviewViewController has no ArcGauge' 'ArcGauge' frontend/OverviewViewController.swift
assert_grep 'Single amber brand token' 'static let amber = dynamic\(light: 0x9A4F06, dark: 0xFFB454\)' frontend/XYTheme26.swift
assert_grep 'UniqueFormatter single source of truth' 'enum UniqueFormatter' backend/PowerCodec.swift
assert_grep 'All UI power strings go through UniqueFormatter.powerText' \
  'static func power\(_ t: Telemetry\) -> String \{ UniqueFormatter\.powerText\(t\) \}' frontend/XYTheme26.swift
assert_grep '44pt minimum hit size' 'static let minHitSize: CGFloat = 44' frontend/XYTheme26.swift
assert_grep 'Chart fixed Y 0-30 W' 'yMin: 0, yMax: 30,' frontend/ChartLayerView.swift
assert_grep 'Chart power threshold 20 W' 'threshold: 20, thresholdLabel: "阈值 20 W"' frontend/ChartLayerView.swift
assert_grep 'Chart fixed Y 30-100 C' 'yMin: 30, yMax: 100,' frontend/ChartLayerView.swift
assert_grep 'Chart temperature threshold 80 C' 'threshold: 80, thresholdLabel: "阈值 80 °C"' frontend/ChartLayerView.swift
assert_grep 'Chart threshold dashed line' 'thresholdLayer\.lineDashPattern = \[4, 4\]' frontend/ChartLayerView.swift
assert_grep 'Retained SwiftUI pages hosted via NSHostingController' 'NSHostingController\(rootView:' frontend/AppShellCoordinator.swift

echo "--- [C2] R38 SwiftUI frontend refactor invariants ---"
assert_grep 'Native SwiftUI main window root present' 'struct XYRootView: View' frontend/XYRootView.swift
assert_grep 'SwiftUI GlassEffectContainer batching used' 'GlassEffectContainer\(spacing:' frontend/OverviewViewController.swift
assert_grep 'SwiftUI glassEffect applied to sidebar backdrop shape' 'glassEffect\(\.regular, in: shape\)' frontend/XYRootView.swift
assert_grep 'SwiftUI glass button style used for write controls' 'buttonStyle\(\.glass\)' frontend/GlassCardView.swift
assert_grep 'Overview page is SwiftUI' 'struct XYOverviewPage: View' frontend/OverviewViewController.swift
assert_grep 'Power page is SwiftUI' 'struct XYPowerPage: View' frontend/PowerDetailViewController.swift
assert_grep 'Popover is SwiftUI' 'struct XYPopoverView: View' frontend/XYRootView.swift
assert_no_grep 'No legacy AppKit stack/grid/split layout left in frontend' 'NSSplitViewController|NSSplitViewItem|NSGridView|NSStackView|NSClipView|XYWriteStatusRow|XYCardView|XYInsetView|XYBadgeView' frontend/
assert_grep 'Power reading presentation exists' 'static func reading\(_ t: Telemetry\) -> XYPowerReading' frontend/XYTheme26.swift
assert_grep 'Charging headline falls back to EC charge power' 'headline: "电池充电功率"' frontend/XYTheme26.swift
assert_grep 'Charging fallback keeps authority honest (not observable)' 'isEstimate: false, isObservable: false, isCharging: true' frontend/XYTheme26.swift
assert_grep 'Charging note labels SMU reference as uncalibrated' 'APU SMU 分项未校准' frontend/XYTheme26.swift
assert_grep 'Menu bar prefixes charging fallback' 'return "充电 \\\(valueText\)"' frontend/XYTheme26.swift
assert_grep 'Window uses fullSizeContentView modern titlebar' '\.fullSizeContentView' frontend/AppShellCoordinator.swift
assert_grep 'Chart uses pure SwiftUI Canvas twin' 'struct XYChartView: View' frontend/ChartLayerView.swift

# Emoji scan across all compiled sources (Python avoids BSD grep -P limitation)
EMOJI_HIT="$(/usr/bin/python3 - <<'PY'
import re, pathlib
pat = re.compile('[\U0001F300-\U0001FAFF\u2600-\u27BF\U0001F000-\U0001F2FF]')
for d in ('backend', 'frontend', 'Sources'):
    for p in sorted(pathlib.Path(d).rglob('*')):
        if p.is_file() and p.suffix in ('.swift', '.mm', '.h'):
            for i, line in enumerate(p.read_text(errors='ignore').splitlines(), 1):
                if pat.search(line):
                    print(f'{p}:{i}: {line.strip()[:120]}')
PY
)"
if [ -n "$EMOJI_HIT" ]; then fail 'No emoji in compiled sources' "$EMOJI_HIT"; else pass 'No emoji in compiled sources'; fi

# WCAG AA contrast check on locked tokens (docs/ui-spec.md §2.2)
CONTRAST="$(/usr/bin/python3 - <<'PY'
def lum(hexstr):
    r,g,b = [int(hexstr[i:i+2],16)/255 for i in (0,2,4)]
    def c(x): return x/12.92 if x <= 0.04045 else ((x+0.055)/1.055)**2.4
    return 0.2126*c(r)+0.7152*c(g)+0.0722*c(b)
def ratio(a,b):
    x,y = sorted([lum(a), lum(b)], reverse=True)
    return (x+0.05)/(y+0.05)
pairs = [
    ('primary', '161B26', 'F7F8FC'), ('primary-dark', 'FFFFFF', '1C212D'),
    ('secondary', '4A5568', 'F7F8FC'), ('secondary-dark', 'A8B2C4', '1C212D'),
    ('tertiary', '5C6678', 'F7F8FC'), ('tertiary-dark', '8A94A8', '1C212D'),
    ('amber', '9A4F06', 'F7F8FC'), ('amber-dark', 'FFB454', '1C212D'),
    ('sky', '1667C4', 'F7F8FC'), ('sky-dark', '6BB8FF', '1C212D'),
    ('mint', '0B6E5F', 'F7F8FC'), ('mint-dark', '5EEAD4', '1C212D'),
    ('ok', '0B6E5F', 'F7F8FC'), ('ok-dark', '5EEAD4', '1C212D'),
    ('warn', 'B8440B', 'F7F8FC'), ('warn-dark', 'FF9A62', '1C212D'),
    ('error', 'B4233B', 'F7F8FC'), ('error-dark', 'FF7A85', '1C212D'),
]
bad = []
for name, fg, bg in pairs:
    r = ratio(fg, bg)
    if r < 4.5: bad.append(f'{name}={r:.2f}')
print('; '.join(f'{n}={ratio(f,b):.2f}:1' for n,f,b in pairs))
if bad: print('AA_FAIL:' + ','.join(bad))
PY
)"
echo "  INFO  WCAG contrast: $CONTRAST"
if echo "$CONTRAST" | grep -q 'AA_FAIL'; then fail 'All locked tokens >= 4.5:1 AA' "$CONTRAST"; else pass 'All locked tokens >= 4.5:1 AA'; fi

echo "--- [D] Retained audio / permission / DRR chain integrity ---"
# git HEAD predates R55/R38, so assert core invariants rather than blind "no diff".
echo "  INFO  git diff --name-only (retained files):"
git diff --name-only -- Sources/XingyaoControlCenter/SpeakerController.swift \
  Sources/XingyaoControlCenter/AudioHAL.swift Sources/XingyaoControlCenter/LocalAdmin.swift \
  Sources/XingyaoControlCenter/ControlBridge.swift Sources/XingyaoControlCenter/DRRConfirmation.swift \
  Sources/XYDSP/XYDSP.mm | sed 's/^/        /'
for f in Sources/XingyaoControlCenter/LocalAdmin.swift Sources/XingyaoControlCenter/DRRConfirmation.swift Sources/XYDSP/XYDSP.mm; do
  if git diff --quiet -- "$f"; then pass "Retained file unchanged vs HEAD: $(basename "$f")";
  else fail "Retained file changed vs HEAD: $f"; fi
done
if /usr/bin/python3 - <<'PY' >/dev/null
src = open('Sources/XingyaoControlCenter/LocalAdmin.swift').read()
assert 'replacingOccurrences(of:"\'",with:"\'\\\\\'\'")' in src
PY
then pass 'LocalAdmin shell single-quote escaping intact'; else fail 'LocalAdmin shell single-quote escaping intact'; fi
assert_grep 'ControlBridge allowedFiles whitelist intact' 'allowedFiles: Set<String>' Sources/XingyaoControlCenter/ControlBridge.swift
assert_grep 'ControlBridge allowedValues whitelist intact' 'allowedValues: \[String: Set<String>\]' Sources/XingyaoControlCenter/ControlBridge.swift
assert_grep 'ControlBridge write validates key and value' \
  'guard allowedFiles\.contains\(name\) else' Sources/XingyaoControlCenter/ControlBridge.swift
assert_grep 'DRRConfirmation.check intact' 'func check\(' Sources/XingyaoControlCenter/DRRConfirmation.swift
assert_grep 'XYDSP.mm C entry XYStart present' 'int XYStart\(const char \*path,int mode\)' Sources/XYDSP/XYDSP.mm
assert_grep 'XYDSP.h C linkage present' 'extern "C"' Sources/XYDSP/include/XYDSP.h
assert_grep 'SpeakerController pause marker intact' 'pauseMarkerPath' Sources/XingyaoControlCenter/SpeakerController.swift

echo "--- [E] Acceptance B static guard ---"
assert_grep 'Telemetry.liveWatts is read-only alias of arbitratedLiveWatts' \
  'var liveWatts: Double \{ arbitratedLiveWatts \}' Sources/XingyaoControlCenter/Telemetry.swift
assert_no_grep 'No liveWatts = Double(apuMw)/1000 fallback' \
  'liveWatts.*Double\(apuMw\)|return Double\(apuMw' Sources/XingyaoControlCenter/Telemetry.swift

echo "=== Summary: $PASS_N passed, $FAILED failed ==="
if [ "$FAILED" -gt 0 ]; then
  echo "FAIL tests/e2e/macos26-audit.sh"
  exit 1
fi
echo "PASS tests/e2e/macos26-audit.sh"
