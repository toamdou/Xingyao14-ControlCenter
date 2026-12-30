#!/bin/bash
# Run only by explicit opt-in. This changes speaker processing during the test.
set -eu
[[ ${1:-} == --live ]] || { echo 'Pass --live with idle built-in speakers in bypass mode.';exit 2; }
root=$(cd "$(dirname "$0")/.." && pwd -P)
cd "$root"
t=$(mktemp -d "${TMPDIR:?}/speaker.XXXXXXXX")
trap 'rm -rf "$t"' EXIT
s=Sources/XingyaoControlCenter
swiftc -O "$s/AudioHAL.swift" "$s/SpeakerController.swift" Tests/Speaker/main.swift -o "$t/xy29Integration"
"$t/xy29Integration" --live
