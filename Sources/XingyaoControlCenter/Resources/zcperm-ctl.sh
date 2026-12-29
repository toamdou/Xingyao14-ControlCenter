#!/bin/bash
# Run as root: disable legacy persistent zero-copy daemon (enable is retired).
set -euo pipefail
G=/Users/Shared/gpu
PLIST=/Library/LaunchDaemons/local.xingyao.zcperm.plist
LABEL=local.xingyao.zcperm
case "${1:-}" in
  enable)
    echo "永久零拷贝已停用：R11 上出现画面卡死，当前固定 SSE 送显" >&2
    exit 1
    ;;
  disable)
    touch "$G/zcperm-disable"
    printf '0\n' > "$G/ctl/zerocopy"
    chown root:wheel "$G/ctl/zerocopy" 2>/dev/null || true
    chmod 644 "$G/ctl/zerocopy"
    touch "$G/zerocopy-off"
    launchctl bootout system/$LABEL 2>/dev/null || true
    pkill -f '^/bin/bash /Users/Shared/gpu/zcperm\.sh$' 2>/dev/null || true
    sysctl -w debug.phxfb_zerocopy=0 >/dev/null 2>&1 || true
    rm -f /var/run/xy101.trial "$PLIST"
    printf 'off %s\n' "$(date +%s)" > "$G/zcperm-status"
    chown root:wheel "$G/zcperm-status" 2>/dev/null || true
    chmod 644 "$G/zcperm-status"
    echo "persistent zero-copy disabled, SSE restored"
    ;;
  *) echo "usage: zcperm-ctl.sh disable" >&2; exit 2;;
esac
