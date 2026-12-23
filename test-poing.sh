#!/bin/bash
# Does a game with Poing AdMob start on the simulator with this template?
#
#   ./test-poing.sh <version> <standard|mono> <template zip> <output folder>
#
# Fails if the game does not stay open. The C# test uses the C# editor and template, but the game is GDScript.

set -euo pipefail
cd "$(dirname "$0")"

version=$1
variant=$2
template=$3
mkdir -p "$4"
out=$(cd "$4" && pwd)
# This release has files for Godot 4.6.3, 4.7.2 and 4.8.0. For a newer Godot version, use a newer release.
plugin=5.1.0
work=$PWD/work/poing
rm -rf "$work"
mkdir -p "$work"

echo "=== 1. Get Godot and the plugin"
case "$variant" in
  standard) download=macos       app_name=Godot.app ;;
  mono)     download=mono_macos  app_name=Godot_mono.app ;;
esac
case "$version" in
  4.6*|4.7*) cpu=universal ;;
  *)         cpu=arm64 ;;
esac
curl -fsSL -o "$work/godot.zip" "https://github.com/godotengine/godot/releases/download/$version-stable/Godot_v$version-stable_$download.$cpu.zip"
unzip -q "$work/godot.zip" -d "$work"
godot=$work/$app_name/Contents/MacOS/Godot
touch "$work/_sc_"
full_version=$("$godot" --headless --version | tail -1)
templates=$work/editor_data/export_templates/${full_version%%.official*}
mkdir -p "$templates"
cp "$template" "$templates/ios.zip"

game=$work/game
cp -R test/poing "$game"
minor=$(echo "$version" | cut -d. -f1,2)
sed -i '' "s/\"4\.7\"/\"$minor\"/" "$game/project.godot"
case "$version" in
  *.*.*) plugin_godot=$version ;;
  *)     plugin_godot=$version.0 ;;
esac
url=https://github.com/poingstudios/godot-admob-plugin/releases/download/v$plugin
curl -fsSL -o "$work/plugin.zip" "$url/poing-godot-admob-v$plugin.zip"
curl -fsSL -o "$work/plugin-ios.zip" "$url/ios-template-v$plugin_godot.zip"
unzip -q "$work/plugin.zip" -d "$work/plugin"
cp -R "$work/plugin/poing-godot-admob/addons" "$game/addons"
mkdir -p "$game/addons/admob/ios/bin"
unzip -q "$work/plugin-ios.zip" -d "$game/addons/admob/ios/bin"

# On Godot 4.6 the plugin adds Google's package in a deferred call, which a headless export never runs.
# This test is about the template, so run that step directly.
case "$version" in
  4.6*) sed -i '' 's/_apply_spm(_pending_export_path, true)/_apply_spm(_pending_export_path, false)/' \
          "$game/addons/admob/internal/exporters/ios/export_plugin.gd" ;;
esac

echo "=== 2. Export and link with $(xcodebuild -version | tr '\n' ' ')"
"$godot" --headless --path "$game" --import > "$out/import.log" 2>&1 || true
mkdir -p "$work/output"
"$godot" --headless --path "$game" --export-release iOS "$work/output/game.xcodeproj" > "$out/export.log" 2>&1 || { tail -40 "$out/export.log"; exit 1; }
xcodebuild build -project "$work/output/game.xcodeproj" -scheme game -configuration Release \
  -destination "generic/platform=iOS Simulator" -derivedDataPath "$work/build" \
  ARCHS=arm64 CODE_SIGNING_ALLOWED=NO > "$out/xcode.log" 2>&1 ||
  { grep -A 3 -E "error:|^Undefined" "$out/xcode.log" | head -40; exit 1; }
app=$(ls -d "$work"/build/Build/Products/Release-iphonesimulator/*.app | head -1)
# Without the ads library the game always starts, so the test would show nothing
grep -o "GoogleMobileAds.*@ .*" "$out/xcode.log" | sort -u ||
  { echo "Error: Google's ads library is not in the game"; exit 1; }
(cd "$(dirname "$app")" && zip -qry "$out/app.zip" "$(basename "$app")")

echo "=== 3. Start it on the simulator"
bundle=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$app/Info.plist")
device=$(xcrun simctl list devices available | grep -E "iPhone 1[67]" | grep -oE "[0-9A-F-]{36}" | head -1)
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b > /dev/null
xcrun simctl install "$device" "$app"

# Read the full list first: "grep -q" on the pipe stops simctl early, and pipefail makes that a false "closed"
is_open() {
  local list
  list=$(xcrun simctl spawn "$device" launchctl list)
  grep -q "UIKitApplication:$bundle" <<< "$list"
}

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
