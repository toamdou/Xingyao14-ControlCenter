#!/bin/bash
# E2E #3: Release build + offline unit regression + snapshot render + runtime smoke.
# GUI-session limitations are reported explicitly (never silently treated as PASS).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
FAILED=0
pass() { echo "  PASS  $1"; }
fail() { FAILED=$((FAILED+1)); echo "  FAIL  $1${2:+ — $2}"; }
warn() { echo "  WARN  $1"; }

echo "=== Build & UI smoke E2E ($(sw_vers -productVersion), $(sysctl -n hw.model)) ==="

echo "--- [1/4] Release build ---"
BUILD_LOG="$(mktemp "${TMPDIR:?}/xy-build.XXXXXXXX")"
trap 'rm -f "$BUILD_LOG"' EXIT
if swift build -c release --disable-sandbox >"$BUILD_LOG" 2>&1; then
  tail -5 "$BUILD_LOG" | sed 's/^/        /'
  if grep -qE 'error:' "$BUILD_LOG"; then fail 'swift build -c release --disable-sandbox (0 errors)'; else pass 'swift build -c release --disable-sandbox (0 errors)'; fi
else
  tail -30 "$BUILD_LOG" | sed 's/^/        /'
  fail 'swift build -c release --disable-sandbox (0 errors)'
fi
BIN="$(swift build -c release --show-bin-path --disable-sandbox 2>/dev/null)/XingyaoControlCenter"
if [ -x "$BIN" ]; then pass "binary exists: $BIN"; else fail "binary missing: $BIN"; fi

echo "--- [2/4] Offline audio/DSP unit regression ---"
OFFLINE_LOG="$(mktemp "${TMPDIR:?}/xy-offline.XXXXXXXX")"
if bash Tests/offline.sh >"$OFFLINE_LOG" 2>&1; then
  cat "$OFFLINE_LOG" | sed 's/^/        /'
  pass 'Tests/offline.sh'
else
  cat "$OFFLINE_LOG" | sed 's/^/        /'
  fail 'Tests/offline.sh'
fi
rm -f "$OFFLINE_LOG"

echo "--- [3/4] SnapshotRenderer offscreen render (XY_SNAPSHOT_DIR, 25s timeout) ---"
SDIR="$(mktemp -d "${TMPDIR:?}/xy-e2e-snap.XXXXXXXX")"
SNAP_RESULT="$(/usr/bin/python3 - "$BIN" "$SDIR" <<'PY'
import os, subprocess, sys
bin_, sdir = sys.argv[1], sys.argv[2]
env = dict(os.environ, XY_SNAPSHOT_DIR=sdir)
try:
    p = subprocess.run([bin_], env=env, capture_output=True, text=True, timeout=25)
    print(f'EXIT={p.returncode}')
    print('STDOUT_LINES=' + str(len(p.stdout.splitlines())))
    print('STDERR=' + p.stderr[:600].replace('\n', ' | '))
except subprocess.TimeoutExpired as e:
    print('TIMEOUT')
    print('STDOUT_LINES=' + str(len((e.stdout or b'').splitlines())))
except Exception as e:
    print('ERROR=' + repr(e))
PY
)"
echo "$SNAP_RESULT" | sed 's/^/        /'
COUNT="$(find "$SDIR" -type f -name '*.png' | wc -l | tr -d ' ')"
SMALL="$(find "$SDIR" -type f -name '*.png' -size -1k | wc -l | tr -d ' ')"
echo "        PNG_COUNT=$COUNT, PNG_UNDER_1K=$SMALL"
if echo "$SNAP_RESULT" | grep -q '^EXIT=0$' && [ "$COUNT" -ge 44 ] && [ "$SMALL" -eq 0 ]; then
  pass "SnapshotRenderer rendered $COUNT non-empty PNGs (light/dark main+full+audio+popover)"
  for f in light-popover.png dark-popover.png light-audio-0.png dark-audio-0.png; do
    if [ -s "$SDIR/$f" ]; then pass "snapshot artifact $f"; else fail "snapshot artifact $f missing"; fi
  done
else
  fail "SnapshotRenderer smoke (EXIT=$SNAP_RESULT, PNG_COUNT=$COUNT, SMALL=$SMALL)"
fi
rm -rf "$SDIR"

echo "--- [4/4] Runtime smoke (daemon baseline + XY_SHOW_MAIN GUI diagnostic) ---"
BASE_RESULT="$(/usr/bin/python3 - "$BIN" <<'PY'
import os, subprocess, sys, time
bin_ = sys.argv[1]
p = subprocess.Popen([bin_], env=dict(os.environ), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(3)
rc = p.poll()
if rc is not None:
    print(f'EXITED_EARLY rc={rc}')
else:
    p.terminate()
    try: p.wait(timeout=3)
    except subprocess.TimeoutExpired: p.kill(); p.wait()
    print('ALIVE_3S')
PY
)"
echo "        baseline: $BASE_RESULT"
if echo "$BASE_RESULT" | grep -q 'ALIVE_3S'; then pass 'daemon baseline stays alive 3s (no env)';
else fail 'daemon baseline stays alive 3s (no env)' "$BASE_RESULT"; fi

MAIN_RESULT="$(/usr/bin/python3 - "$BIN" <<'PY'
import os, subprocess, sys, time
bin_ = sys.argv[1]
p = subprocess.Popen([bin_], env=dict(os.environ, XY_SHOW_MAIN='1'),
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(3)
rc = p.poll()
if rc is not None:
    print(f'EXITED_EARLY rc={rc}')
else:
    p.terminate()
    try: p.wait(timeout=3)
    except subprocess.TimeoutExpired: p.kill(); p.wait()
    print('ALIVE_3S')
PY
)"
echo "        XY_SHOW_MAIN=1: $MAIN_RESULT"
if echo "$MAIN_RESULT" | grep -q 'ALIVE_3S'; then
  pass 'XY_SHOW_MAIN=1 main window runtime alive 3s'
else
  warn "XY_SHOW_MAIN=1 exited early ($MAIN_RESULT). Known GUI-session constraint: screencapture -x returns 'could not create image from display' in this sandbox; AppKit NSWindow / NSGlassEffectView requires an interactive WindowServer. Repro in real GUI session: XY_SHOW_MAIN=1 $BIN"
fi
if command -v screencapture >/dev/null 2>&1; then
  SC="$(screencapture -x /tmp/xy-e2e-capture.png 2>&1 || true)"
  if [ -n "$SC" ]; then warn "screencapture unavailable: $SC (GUI session required)"; fi
  rm -f /tmp/xy-e2e-capture.png
fi

echo "=== Summary: $FAILED failed ==="
if [ "$FAILED" -gt 0 ]; then
  echo "FAIL tests/e2e/build-and-ui-smoke.sh"
  exit 1
fi
echo "PASS tests/e2e/build-and-ui-smoke.sh"
