#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
pkg='Xingyao14-App-R48-Offline-1.0.zip'
[[ -f "$pkg" ]] || { echo "请将 $pkg 放在脚本旁，或直接双击解压后的 Install.command。"; exit 1; }
echo 'ff172269752bebdc61c97041a19be2f0b3ee859bd8c40d96d1227c7ab3efcc2c  Xingyao14-App-R48-Offline-1.0.zip' | /usr/bin/shasum -a 256 -c -
dir=$(/usr/bin/mktemp -d)
trap 'rm -rf "$dir"' EXIT
/usr/bin/unzip -q "$pkg" -d "$dir"
/bin/bash "$dir/Xingyao14-App-R48-Offline-1.0/Install.command" "$@"
