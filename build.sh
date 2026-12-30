#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
A="build/Color Fill.app"; rm -rf build; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources" build/i.iconset
swiftc -O -swift-version 5 main.swift -o "$A/Contents/MacOS/ColorFill"
swift icon.swift build/icon.png
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon.png --out build/i.iconset/icon_${s}x$s.png >/dev/null
  sips -z $((s*2)) $((s*2)) build/icon.png --out build/i.iconset/icon_${s}x$s@2x.png >/dev/null
done
iconutil -c icns build/i.iconset -o "$A/Contents/Resources/icon.icns"
cat > "$A/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Color Fill</string>
<key>CFBundleIdentifier</key><string>local.colorfill</string>
<key>CFBundleExecutable</key><string>ColorFill</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
codesign --force -s - "$A"
