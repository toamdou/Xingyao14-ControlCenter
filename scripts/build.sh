#!/bin/bash
# Build and install 星耀 14 控制中心 (native SwiftUI dashboard, system light/dark adaptive, macOS 26 Tahoe).
set -euo pipefail
cd "$(dirname "$0")/.."

APP="/Applications/XingyaoControlCenter.app"
IDENT="local.xingyao.controlcenter"
AGENT="$HOME/Library/LaunchAgents/${IDENT}.plist"

need_toolchain() {
  if ! /usr/bin/xcrun --find swiftc >/dev/null 2>&1; then
    echo "未找到 Swift 工具链。请先执行：xcode-select --install" >&2
    echo "安装窗口已调出时，点「安装」并等待完成，再重新运行本脚本。" >&2
    exit 1
  fi
}

case "${1:-}" in
  --uninstall)
    launchctl bootout "gui/$(id -u)/${IDENT}" 2>/dev/null || true
    pkill -x XingyaoControlCenter 2>/dev/null || true
    rm -f "$AGENT"
    rm -rf "$APP"
    echo "已卸载控制中心"
    exit 0
    ;;
esac

need_toolchain
swift build -c release
BIN="$(swift build -c release --show-bin-path)/XingyaoControlCenter"
ICC="Sources/XingyaoControlCenter/Resources/SDC4203-EDID.icc"

echo "组装 $APP"
pkill -x XingyaoControlCenter 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
install -m 755 "$BIN" "$APP/Contents/MacOS/XingyaoControlCenter"
install -m 644 "$ICC" "$APP/Contents/Resources/SDC4203-EDID.icc"
install -m 644 "Assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
for res in zcperm.sh zcperm-ctl.sh local.xingyao.zcperm.plist P916F.f32; do
  install -m 755 "Sources/XingyaoControlCenter/Resources/$res" "$APP/Contents/Resources/$res"
done

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>XingyaoControlCenter</string>
  <key>CFBundleDisplayName</key><string>星耀 14 控制中心</string>
  <key>CFBundleIdentifier</key><string>local.xingyao.controlcenter</string>
  <key>CFBundleExecutable</key><string>XingyaoControlCenter</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAudioCaptureUsageDescription</key><string>用原生音效处理内置扬声器正在播放的声音。音频只在内存中处理，不录制或上传。</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP"
codesign --verify --strict "$APP"
# amfi=0x80 下 tccd 不会弹出音频捕获授权窗口；ad-hoc 签名每次重建 cdhash 都会变，
# 因此同步刷新用户 TCC 中 kTCCServiceAudioCapture 的允许记录（失败不阻断构建）。
bash scripts/refresh-audio-tcc.sh "$APP" || echo "警告：未能刷新 Nahimic 音频捕获 TCC 记录，开启音效可能失败" >&2
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" || true

if [[ "${1:-}" = "--install" ]]; then
  mkdir -p "$(dirname "$AGENT")"
  cat > "$AGENT" <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>${IDENT}</string>
  <key>ProgramArguments</key>
  <array><string>${APP}/Contents/MacOS/XingyaoControlCenter</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><false/>
</dict>
</plist>
PLISTEOF
  plutil -lint "$AGENT"
  launchctl bootout "gui/$(id -u)/${IDENT}" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$AGENT" 2>/dev/null || true
  echo "已安装并设为登录自启，Finder 栏应出现控制中心图标"
else
  echo "已构建：${APP}（运行 open -a XingyaoControlCenter 启动；加 --install 可自启）"
fi
