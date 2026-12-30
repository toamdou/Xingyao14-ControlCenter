#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
curl --proto '=https' --proto-redir '=https' --retry 2 -fsSL 'https://github.com/toamdou/Xingyao14-ControlCenter/releases/download/1.0/Xingyao14-App-1.0.zip' -o "$dir/package.zip"
echo 'f080c0adead3ca5f54c2f9d1cd2067523bcd4c4f56577a9aa64f0584cb99f2a6  package.zip' | (cd "$dir" && shasum -a 256 -c -)
unzip -q "$dir/package.zip" -d "$dir"
bash "$dir/Xingyao14-App-1.0/Install.command" "$@"
