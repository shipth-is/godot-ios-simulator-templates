#!/bin/bash
# Test a template: export a small game with it, and link the game with Xcode for the simulator.
# Run build.sh first.
#
#   ./test.sh 4.7.2 standard
#   ./test.sh 4.7.2 mono        (C#, needs the .NET SDK)

set -euo pipefail
cd "$(dirname "$0")"

version=${1:?"usage: ./test.sh <version> <standard|mono>"}
variant=${2:?"usage: ./test.sh <version> <standard|mono>"}

fail() {
  echo "Error: $*" >&2
  exit 1
}

case "$variant" in
  standard) template_name=ios.simulator.zip       download=macos       app=Godot.app ;;
  mono)     template_name=ios.simulator.mono.zip  download=mono_macos  app=Godot_mono.app ;;
  *)        fail "the variant must be standard or mono" ;;
esac

# Since 4.8 there is one download for each CPU, and C# needs .NET 10
case "$version" in
  4.6*|4.7*) cpu=universal  dotnet=net8.0 ;;
  *)         cpu=arm64      dotnet=net10.0 ;;
esac

commit=$(git rev-parse --short=9 "origin/$version-simulator")
work=$PWD/work
template=$work/out/$version-$commit/$template_name
editor=$work/editor/$version-$variant
godot=$editor/$app/Contents/MacOS/Godot

[ -f "$template" ] || fail "there is no $template, run build.sh first"


echo "=== 1. Get the Godot editor"

if [ ! -d "$editor" ]; then
  mkdir -p "$editor"
  url=https://github.com/godotengine/godot/releases/download/$version-stable
  curl -fsSL -o "$editor/godot.zip" "$url/Godot_v$version-stable_${download}.$cpu.zip"
  unzip -q "$editor/godot.zip" -d "$editor"
fi

# With this file, the editor keeps its settings and templates in its own folder
touch "$editor/_sc_"


echo "=== 2. Install the template"

# 4.7.2.stable.mono.official.ed1daf0bf -> 4.7.2.stable.mono
full_version=$("$godot" --headless --version | tail -1)
templates=$editor/editor_data/export_templates/${full_version%%.official*}

mkdir -p "$templates"
cp "$template" "$templates/ios.zip"


echo "=== 3. Make the test game"

mkdir -p "$work/test"
test_dir=$(mktemp -d "$work/test/$version-$variant.XXXXXX")
game=$test_dir/game
cp -R test/game "$game"

if [ "$variant" = mono ]; then
  cp -R test/game-csharp/. "$game/"

  # The C# packages have three numbers in the version: 4.8 -> 4.8.0
  case "$version" in
    *.*.*) package_version=$version ;;
    *)     package_version=$version.0 ;;
  esac
  sed -e "s/GODOT_VERSION/$package_version/" -e "s/DOTNET_VERSION/$dotnet/" \
    test/game-csharp/LinkTest.csproj > "$game/LinkTest.csproj"

  "$godot" --headless --path "$game" --build-solutions --quit
fi

"$godot" --headless --path "$game" --import


# $1 is Debug or Release, $2 is the Godot export option
export_and_link() {
  local output=$test_dir/$1

  echo "=== 4. Export and link: $1"
  mkdir "$output"
  "$godot" --headless --path "$game" "$2" iOS "$output/game.xcodeproj"

  xcodebuild build \
    -project "$output/game.xcodeproj" \
    -scheme game \
    -configuration "$1" \
    -destination "generic/platform=iOS Simulator" \
    -derivedDataPath "$output/build" \
    ARCHS=arm64 \
    CODE_SIGNING_ALLOWED=NO \
    > "$output/xcode.log" 2>&1 ||
    {
      grep -A 3 -E "error:|^Undefined|referenced from" "$output/xcode.log" || tail -50 "$output/xcode.log"
      fail "the $1 game doesn't link, the full log is $output/xcode.log"
    }
}

export_and_link Debug --export-debug
export_and_link Release --export-release

echo "Done: the $variant template for $version links"
