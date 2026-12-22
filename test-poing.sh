#!/bin/bash
# Does a game with Poing AdMob start on the simulator with this template?
#
#   LINK_XCODE=/Applications/Xcode_26.4.1.app ./test-poing.sh <ios.simulator.zip> <output folder>
#
# Links with the Xcode of the ShipThis workers. Exits with 1 if the game does not stay open.

set -euo pipefail
cd "$(dirname "$0")"

template=$1
mkdir -p "$2"
out=$(cd "$2" && pwd)
version=4.7.2
plugin=5.1.0
work=$PWD/work/poing
export DEVELOPER_DIR=$LINK_XCODE/Contents/Developer
mkdir -p "$work"

echo "=== 1. Get Godot and the plugin"
curl -fsSL -o "$work/godot.zip" "https://github.com/godotengine/godot/releases/download/$version-stable/Godot_v$version-stable_macos.universal.zip"
unzip -q "$work/godot.zip" -d "$work"
godot=$work/Godot.app/Contents/MacOS/Godot
touch "$work/_sc_"
templates=$work/editor_data/export_templates/$version.stable
mkdir -p "$templates"
cp "$template" "$templates/ios.zip"

game=$work/game
cp -R test/poing "$game"
url=https://github.com/poingstudios/godot-admob-plugin/releases/download/v$plugin
curl -fsSL -o "$work/plugin.zip" "$url/poing-godot-admob-v$plugin.zip"
curl -fsSL -o "$work/plugin-ios.zip" "$url/ios-template-v$version.zip"
unzip -q "$work/plugin.zip" -d "$work/plugin"
cp -R "$work/plugin/poing-godot-admob/addons" "$game/addons"
mkdir -p "$game/addons/admob/ios/bin"
unzip -q "$work/plugin-ios.zip" -d "$game/addons/admob/ios/bin"

echo "=== 2. Export and link with $(xcodebuild -version | tr '\n' ' ')"
"$godot" --headless --path "$game" --import > "$out/import.log" 2>&1 || true
mkdir -p "$work/output"
"$godot" --headless --path "$game" --export-release iOS "$work/output/game.xcodeproj" > "$out/export.log" 2>&1 || { tail -40 "$out/export.log"; exit 1; }
xcodebuild build -project "$work/output/game.xcodeproj" -scheme game -configuration Release \
  -destination "generic/platform=iOS Simulator" -derivedDataPath "$work/build" \
  ARCHS=arm64 CODE_SIGNING_ALLOWED=NO > "$out/xcode.log" 2>&1 ||
  { grep -A 3 -E "error:|^Undefined" "$out/xcode.log" | head -40; exit 1; }
app=$(ls -d "$work"/build/Build/Products/Release-iphonesimulator/*.app | head -1)
grep -o "GoogleMobileAds.*@ .*" "$out/xcode.log" | sort -u | head -3 || true
(cd "$(dirname "$app")" && zip -qry "$out/app.zip" "$(basename "$app")")

echo "=== 3. Start it on the simulator"
bundle=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$app/Info.plist")
device=$(xcrun simctl list devices available | grep -E "iPhone 1[67]" | grep -oE "[0-9A-F-]{36}" | head -1)
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b > /dev/null
xcrun simctl install "$device" "$app"

is_open() { xcrun simctl spawn "$device" launchctl list | grep -q "UIKitApplication:$bundle"; }

result=0
for try in 1 2; do
  xcrun simctl launch --stdout="$out/stdout-$try.log" --stderr="$out/stderr-$try.log" "$device" "$bundle"
  sleep 25
  xcrun simctl io "$device" screenshot "$out/screen-$try.png" > /dev/null 2>&1 || true
  if is_open; then
    echo "RESULT try $try: still open after 25 s"
    xcrun simctl terminate "$device" "$bundle" || true
  else
    echo "RESULT try $try: CLOSED"
    result=1
  fi
done
grep -h "plugin-test" "$out"/std*.log | head -20 || true
sleep 5
cp ~/Library/Logs/DiagnosticReports/*.ips "$out/" 2>/dev/null || true
exit $result
