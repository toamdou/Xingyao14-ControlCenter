#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
t=$(mktemp -d "${TMPDIR:?}/speaker.XXXXXXXX")
trap 'rm -rf "$t"' EXIT
s=Sources/XingyaoControlCenter
sed '/^enum AudioHALClient/,$d' "$s/AudioHAL.swift" > "$t/Params.swift"
swiftc -O "$t/Params.swift" Tests/Offline/main.swift "$s/SpeakerController.swift" -o "$t/xy29Offline"
"$t/xy29Offline"
