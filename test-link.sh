#!/bin/bash
# Export a small game with a built template and link it with Xcode for the arm64 simulator, debug and release.
# libgodot.a is static, so a missing symbol only shows here and not in the build.
#
# usage: test-link.sh <version> <variant> <template zip>
#
# Needs macOS with Xcode, and the .NET SDK for mono. Downloads the official Godot editor to $WORK/editor.
set -euo pipefail

die() { echo "Error: $*" >&2; exit 1; }
[ $# -eq 3 ] || die "usage: test-link.sh <version> <standard|mono> <template zip>"
version=$1 variant=$2 template=$3
here=$(cd "$(dirname "$0")" && pwd)
WORK=$(mkdir -p "${WORK:-$PWD/work}" && cd "${WORK:-$PWD/work}" && pwd)
[ -f "$template" ] || die "no template at $template"
case "$variant" in
  standard) infix="" app=Godot.app ;;
  mono) infix="mono_" app=Godot_mono.app ;;
  *) die "unknown variant $variant" ;;
esac

# the editor: one universal zip up to 4.7, one zip for each CPU since 4.8
url="https://github.com/godotengine/godot/releases/download/$version-stable"
editor="$WORK/editor/$version-$variant"
if [ ! -d "$editor/$app" ]; then
  mkdir -p "$editor"
  curl -fsSL -o "$editor/SHA512-SUMS.txt" "$url/SHA512-SUMS.txt"
  name=$(awk '{print $2}' "$editor/SHA512-SUMS.txt" | grep -E "^\*?Godot_v$version-stable_${infix}macos\.(universal|arm64)\.zip$" | tr -d '*' | head -1)
  [ -n "$name" ] || die "no macOS editor for $version $variant"
  curl -fsSL -o "$editor/$name" "$url/$name"
  (cd "$editor" && grep -F "$name" SHA512-SUMS.txt | shasum -a 512 -c - && unzip -q "$name")
fi
# self-contained, so that nothing goes to ~/Library
touch "$editor/._sc_" "$editor/_sc_"
godot="$editor/$app/Contents/MacOS/Godot"
# e.g. 4.7.2.stable.mono.official.ed1daf0bf: the templates folder is the part before .official
full=$("$godot" --headless --version | tail -1)
templates="$editor/editor_data/export_templates/${full%%.official*}"
mkdir -p "$templates"
cp "$template" "$templates/ios.zip"
echo "editor $full, templates in $templates"

run=$(mktemp -d "$WORK/link-$version-$variant.XXXXXX")
cp -R "$here/test" "$run/game"
cd "$run/game"
if [ "$variant" = mono ]; then
  cat > LinkTest.csproj <<XML
<Project Sdk="Godot.NET.Sdk/$version">
  <PropertyGroup>
    <TargetFramework>net8.0</TargetFramework>
    <EnableDynamicLoading>true</EnableDynamicLoading>
  </PropertyGroup>
</Project>
XML
  # the exporter only publishes the C# code if the project has a solution
  id="{37665D7D-B685-472E-A0F3-35CFA698977E}"
  {
    echo "Microsoft Visual Studio Solution File, Format Version 12.00"
    echo "Project(\"{FAE04EC0-301F-11D3-BF4B-00C04F79EFBC}\") = \"LinkTest\", \"LinkTest.csproj\", \"$id\""
    echo "EndProject"
    echo "Global"
    echo "	GlobalSection(SolutionConfigurationPlatforms) = preSolution"
    for c in Debug ExportDebug ExportRelease; do echo "		$c|Any CPU = $c|Any CPU"; done
    echo "	EndGlobalSection"
    echo "	GlobalSection(ProjectConfigurationPlatforms) = postSolution"
    for c in Debug ExportDebug ExportRelease; do
      echo "		$id.$c|Any CPU.ActiveCfg = $c|Any CPU"
      echo "		$id.$c|Any CPU.Build.0 = $c|Any CPU"
    done
    echo "	EndGlobalSection"
    echo "EndGlobal"
  } > LinkTest.sln
  printf '\n[dotnet]\n\nproject/assembly_name="LinkTest"\n' >> project.godot
  python3 - <<'PY'
p = "main.tscn"
s = open(p).read()
s = s.replace('[gd_scene format=3]\n', '[gd_scene load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://Main.cs" id="1"]\n')
open(p, "w").write(s + 'script = ExtResource("1")\n')
PY
  "$godot" --headless --path . --build-solutions --quit
else
  mv Main.cs "$run/"
fi
"$godot" --headless --path . --import

for config in Debug Release; do
  flag=--export-$(echo "$config" | tr '[:upper:]' '[:lower:]')
  out="$run/$config"; mkdir -p "$out"
  "$godot" --headless --path . "$flag" iOS "$out/game.xcodeproj"
  [ -d "$out/game.xcodeproj" ] || die "the $config export made no Xcode project"
  if ! xcodebuild -project "$out/game.xcodeproj" -scheme game -configuration "$config" -sdk iphonesimulator \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "$out/dd" \
    ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build > "$out/xcode.log" 2>&1; then
    grep -E -A3 'error:|^Undefined|", referenced from' "$out/xcode.log" | tail -60 || tail -60 "$out/xcode.log"
    die "$version $variant $config does not link, see $out/xcode.log"
  fi
  bin="$out/dd/Build/Products/$config-iphonesimulator/game.app/game"
  [ "$(lipo -archs "$bin")" = arm64 ] || die "$bin is not arm64"
  echo "=== $version $variant $config links"
done
