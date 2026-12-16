#!/bin/bash
# Build one iOS simulator template.
#
#   ./build.sh 4.7.2 standard
#   ./build.sh 4.7.2 mono        (C#)
#
# Needs a Mac with Xcode and scons. The template goes to work/out/<version>-<commit>/

set -euo pipefail
cd "$(dirname "$0")"

version=${1:?"usage: ./build.sh <version> <standard|mono>"}
variant=${2:?"usage: ./build.sh <version> <standard|mono>"}

fail() {
  echo "Error: $*" >&2
  exit 1
}

case "$variant" in
  standard) template_name=ios.simulator.zip ;;
  mono)     template_name=ios.simulator.mono.zip ;;
  *)        fail "the variant must be standard or mono" ;;
esac

commit=$(git rev-parse --short=9 "origin/$version-simulator")
work=$PWD/work
source=$work/source/$version-$variant
out=$work/out/$version-$commit


echo "=== 1. Get the Godot source ($version, commit $commit)"

if [ ! -d "$source" ]; then
  git worktree add --detach "$source" "$commit"
else
  git -C "$source" checkout --detach "$commit"
fi

# Start clean, so that an old library can't end up in the new template
rm -rf "${source:?}/bin"


echo "=== 2. Get MoltenVK"

# The engine doesn't use it, but Godot 4.6 and 4.7 always add it to the Xcode project, so it has to be in the template.
moltenvk_url=https://github.com/KhronosGroup/MoltenVK/releases/download/v1.2.6/MoltenVK-all.tar
moltenvk_sha256=4252fdd71d511b47a12bc859fe3a9f43e20e77006e5d7eeb9c3732447de1b7b5

if [ ! -d "$work/MoltenVK" ]; then
  curl -fsSL -o "$work/MoltenVK.tar" "$moltenvk_url"
  echo "$moltenvk_sha256  $work/MoltenVK.tar" | shasum -a 256 -c -
  tar -xf "$work/MoltenVK.tar" -C "$work"
fi


echo "=== 3. Build"

options=(
  platform=ios
  simulator=yes
  arch=arm64
  metal=yes
  vulkan=no
  "vulkan_sdk_path=$work/MoltenVK"
)

if [ "$variant" = mono ]; then
  options+=(module_mono_enabled=yes)
fi

# Godot 4.8 added a screen reader library. The simulator doesn't need it.
if grep -q accesskit "$source/platform/ios/detect.py"; then
  options+=(accesskit=no)
fi

cd "$source"
scons "${options[@]}" target=template_debug
scons "${options[@]}" target=template_release generate_bundle=yes
cd - > /dev/null


echo "=== 4. Check the libraries"

# A missing symbol doesn't fail the build. It only fails later, when Xcode links a game.
# test.sh does that for real. These checks are quicker and give a clearer error.
for target in debug release; do
  library=$source/bin/libgodot.ios.template_$target.arm64.simulator.a
  symbols=$work/symbols-$variant-$target.txt
  nm "$library" > "$symbols" 2> /dev/null || true

  grep -q " T .*RenderingDeviceDriverMetal" "$symbols" ||
    fail "the $target library has no Metal driver"

  if grep -E " U .*(MFXSpatial|MFXTemporal|MTLFX|MTLIOErrorDomain|MTLTensorDomain)" "$symbols"; then
    fail "the $target library needs the symbols above, which the simulator doesn't have"
  fi

  if [ "$variant" = mono ]; then
    grep -q " T .*CSharpLanguage" "$symbols" ||
      fail "the $target library has no C#"
  fi
done


echo "=== 5. Copy the template"

mkdir -p "$out"
cp "$source/bin/godot_ios.zip" "$out/$template_name"
echo "Done: $out/$template_name"
