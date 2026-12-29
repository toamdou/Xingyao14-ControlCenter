#!/bin/bash
# With amfi=0x80 on this machine tccd refuses to prompt for kTCCServiceAudioCapture
# ("Policy disallows prompt"), so no normal consent dialog can appear. We keep a
# user-level TCC allow row for this app instead. Because the app is ad-hoc signed,
# its designated requirement is its cdhash and changes on every rebuild, so
# refresh the stored csreq after each codesign.
set -euo pipefail

APP="${1:-/Applications/XingyaoControlCenter.app}"
IDENT="local.xingyao.controlcenter"
DB="$HOME/Library/Application Support/com.apple.TCC/TCC.db"
REQ="$(/usr/bin/codesign -d -r- "$APP" 2>&1 | sed -n 's/.*=> //p' | head -1)"
if [[ -z "$REQ" ]]; then
  echo "无法读取 $APP 的 designated requirement" >&2
  exit 1
fi
TMP="$(mktemp -t xy-tcc.XXXXXX)"
REQFILE="${TMP}.req"
trap 'rm -f "$TMP" "$REQFILE"' EXIT
printf '%s\n' "$REQ" > "$REQFILE"
/usr/bin/csreq -r "$REQFILE" -b "$TMP"

if [[ ! -f "$DB" ]]; then
  echo "未找到用户 TCC 数据库：$DB" >&2
  exit 1
fi
python3 - "$DB" "$TMP" "$IDENT" <<'PY'
import sqlite3, sys, time
db, blob_path, client = sys.argv[1], sys.argv[2], sys.argv[3]
blob = open(blob_path, 'rb').read()
now = int(time.time())
last = None
for _ in range(8):
    try:
        con = sqlite3.connect(db, timeout=3)
        cur = con.cursor()
        row = cur.execute("SELECT 1 FROM access WHERE service='kTCCServiceAudioCapture' AND client=? AND client_type=0", (client,)).fetchone()
        if row:
            cur.execute("""UPDATE access SET auth_value=2, auth_reason=1, csreq=?,
                           last_modified=?, last_reminded=? WHERE service='kTCCServiceAudioCapture'
                           AND client=? AND client_type=0""", (blob, now, now, client))
        else:
            cur.execute("""INSERT INTO access
                (service, client, client_type, auth_value, auth_reason, auth_version, csreq,
                 policy_id, indirect_object_identifier_type, indirect_object_identifier,
                 indirect_object_code_identity, flags, last_modified, pid, pid_version,
                 boot_uuid, last_reminded)
                VALUES ('kTCCServiceAudioCapture', ?, 0, 2, 1, 1, ?,
                        NULL, 0, 'UNUSED', NULL, 0, ?, NULL, NULL, 'UNUSED', ?)""",
                        (client, blob, now, now))
        con.commit()
        con.close()
        print("TCC AudioCapture csreq refreshed for", client)
        sys.exit(0)
    except sqlite3.OperationalError as e:
        last = e
        time.sleep(0.25)
print("刷新 TCC 失败:", last, file=sys.stderr)
sys.exit(1)
PY
