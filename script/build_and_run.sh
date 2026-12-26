#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-run}"
config=debug
name=AgentHarbor
id=io.github.creativeevolutionai.AgentHarbor
app="$PWD/dist/$name.app"
if [[ "$mode" == --release ]]; then
  config=release
else
  pkill -x "$name" >/dev/null 2>&1 || true
fi
swift build -c "$config"
binary="$(swift build -c "$config" --show-bin-path)/$name"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" dist/Icon.iconset
cp "$binary" "$app/Contents/MacOS/$name"
if [[ ! -f dist/Icon.icns || script/Icon.swift -nt dist/Icon.icns ]]; then
  swift script/Icon.swift dist/Icon.iconset
  iconutil -c icns dist/Icon.iconset -o dist/Icon.icns
fi
cp dist/Icon.icns "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleIconFile</key><string>Icon</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSHighResolutionCapable</key><true/>
<key>CFBundleLocalizations</key><array><string>zh-Hans</string><string>en</string></array>
</dict></plist>
PLIST
if [[ "$mode" == --release ]]; then strip -S "$app/Contents/MacOS/$name"; fi
codesign --force -s - "$app"
case "$mode" in
  run) open -n "$app" ;;
  --debug) lldb -- "$app/Contents/MacOS/$name" ;;
  --logs) open -n "$app"; /usr/bin/log stream --predicate "process == \"$name\"" ;;
  --telemetry) open -n "$app"; /usr/bin/log stream --predicate "subsystem == \"$id\"" ;;
  --verify) open -n "$app" --args --sample --render-docs -HarborLanguage zh; sleep 3; pgrep -x "$name" ;;
  --release)
    codesign --verify --strict "$app"
    archive="AgentHarbor-0.1.0-$(uname -m).zip"
    cd dist
    ditto -c -k --keepParent --norsrc "$name.app" "$archive"
    shasum -a 256 "$archive" > SHA256SUMS ;;
  *) exit 2 ;;
esac
