#!/bin/bash
# Start a C# 3D game (Forward+) with this template: ./test-squash.sh <version> <template zip>
set -euo pipefail
version=$1 template=$2 work=$PWD/work out=$PWD/out bundle=com.shipthis.simsquashtest
mkdir -p "$work" "$out"
shasum -a 256 "$template"
curl -fsSL -o "$work/godot.zip" "https://github.com/godotengine/godot/releases/download/$version-stable/Godot_v$version-stable_mono_macos.universal.zip"
unzip -q "$work/godot.zip" -d "$work"
godot=$work/Godot_mono.app/Contents/MacOS/Godot; touch "$work/_sc_"
templates=$work/editor_data/export_templates/$version.stable.mono; mkdir -p "$templates"; cp "$template" "$templates/ios.zip"
game=$work/game; cp -R test/squash "$game"
sed -i '' "s|Godot.NET.Sdk/[0-9.]*|Godot.NET.Sdk/$version|" "$game"/*.csproj
"$godot" --headless --path "$game" --build-solutions --quit
"$godot" --headless --path "$game" --import > "$out/import.log" 2>&1 || true
mkdir "$work/output"
"$godot" --headless --path "$game" --export-release iOS "$work/output/game.xcodeproj" > "$out/export.log" 2>&1 || { tail -40 "$out/export.log"; exit 1; }
xcodebuild build -project "$work/output/game.xcodeproj" -scheme game -configuration Release -destination "generic/platform=iOS Simulator" \
  -derivedDataPath "$work/build" ARCHS=arm64 CODE_SIGNING_ALLOWED=NO > "$out/xcode.log" 2>&1 || { grep -A3 -E "error:|^Undefined" "$out/xcode.log" | head -40; exit 1; }
device=$(xcrun simctl list devices available | grep -E "iPhone 1[67]" | grep -oE "[0-9A-F-]{36}" | head -1)
xcrun simctl list runtimes; xcrun simctl boot "$device"; xcrun simctl bootstatus "$device" -b > /dev/null
xcrun simctl install "$device" "$work/build/Build/Products/Release-iphonesimulator/game.app"
result=0
for try in 1 2; do
  xcrun simctl launch --stdout="$out/stdout-$try.log" --stderr="$out/stderr-$try.log" "$device" "$bundle"
  for t in 3 8 20; do sleep $((t == 3 ? 3 : t == 8 ? 5 : 12)); xcrun simctl io "$device" screenshot "$out/screen-$try-${t}s.png" > /dev/null 2>&1 || true; done
  list=$(xcrun simctl spawn "$device" launchctl list)
  if grep -q "UIKitApplication:$bundle" <<< "$list"; then echo "RESULT try $try: open"; xcrun simctl terminate "$device" "$bundle"; else echo "RESULT try $try: CLOSED"; result=1; fi
done
sleep 5; cp ~/Library/Logs/DiagnosticReports/*.ips "$out/" 2>/dev/null || true
exit $result
