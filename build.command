#!/bin/zsh
set -eu
cd "${0:A:h}"
APP="${1:-局域网屏幕查看.app}"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
xcrun swiftc -swift-version 5 -O -target arm64-apple-macosx13.0 Source/*.swift -o "$APP/Contents/MacOS/LANScreenViewer" -framework AppKit -framework Network -framework ImageIO
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Assets/AppIcon.png "$APP/Contents/Resources/AppIcon.png"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>LANScreenViewer</string>
<key>CFBundleIdentifier</key><string>net.local.desktopshare.viewer</string>
<key>CFBundleName</key><string>局域网屏幕查看</string>
<key>CFBundleDisplayName</key><string>局域网屏幕查看</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.2.0</string>
<key>CFBundleVersion</key><string>4</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSLocalNetworkUsageDescription</key><string>搜索并观看同一局域网中已开启的 DeskTopShare 屏幕共享。</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "构建完成：${APP:A}"
