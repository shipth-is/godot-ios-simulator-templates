#!/bin/bash
# Build Godot iOS simulator export templates (arm64, Metal) from a version branch of this repo.
# Runs on macOS with Xcode, scons and git.
#
# usage:
#   build.sh build   <version> <variant>   build one template, check it, copy it to out/
#   build.sh package <version>             check that both are there, add LICENSE.txt, SHA256SUMS and build-info.txt
#
#   <version>    e.g. 4.7.2 (builds the branch 4.7.2-simulator)
#   <variant>    standard | mono (C#)
#
# env:
#   WORK         work dir (default ./work): sources in src/, MoltenVK in libs/, release files in out/
#   JOBS         scons -j (default: all cores)
#   MOLTENVK_DIR use this MoltenVK SDK and skip the download
set -euo pipefail

MOLTENVK_URL=https://github.com/KhronosGroup/MoltenVK/releases/download/v1.2.6/MoltenVK-all.tar
MOLTENVK_SHA256=4252fdd71d511b47a12bc859fe3a9f43e20e77006e5d7eeb9c3732447de1b7b5
here=$(cd "$(dirname "$0")" && pwd)
WORK=$(mkdir -p "${WORK:-$PWD/work}" && cd "${WORK:-$PWD/work}" && pwd)

die() { echo "Error: $*" >&2; exit 1; }
log() { echo "=== $* ($(date -u +%T))"; }

check_variant() { case "$1" in standard|mono) ;; *) die "unknown variant $1" ;; esac; }
zip_name() { if [ "$1" = mono ]; then echo ios.simulator.mono.zip; else echo ios.simulator.zip; fi; }

# the commit at the tip of the version branch, local or from origin
branch_commit() {
  git -C "$here" rev-parse --verify -q "refs/heads/$1-simulator^{commit}" ||
    git -C "$here" rev-parse --verify -q "refs/remotes/origin/$1-simulator^{commit}" ||
    die "no branch $1-simulator"
}
# one release has one commit, so the commit is in the folder name
out_dir() { echo "$WORK/out/$1-$(echo "$2" | cut -c1-9)"; }

moltenvk_dir() {
  if [ -n "${MOLTENVK_DIR:-}" ]; then echo "$MOLTENVK_DIR"; return; fi
  local libs="$WORK/libs" tar="$WORK/libs/MoltenVK-all.tar"
  if [ ! -d "$libs/MoltenVK" ]; then
    log "download MoltenVK" >&2
    mkdir -p "$libs"
    curl -fsSL -o "$tar" "$MOLTENVK_URL" || die "MoltenVK download failed"
    echo "$MOLTENVK_SHA256  $tar" | shasum -a 256 -c - >&2 || die "MoltenVK checksum does not match"
    tar -xf "$tar" -C "$libs" || die "cannot unpack $tar"
  fi
  echo "$libs/MoltenVK"
}

# libgodot.a is static, so a missing symbol does not fail scons. It only fails when Xcode links a game.
# Look for the likely problems here.
check_lib() {
  local lib=$1 variant=$2 syms="$WORK/symbols.txt"
  [ -f "$lib" ] || die "$lib was not built"
  nm "$lib" > "$syms" 2>/dev/null || true
  grep -q ' T .*RenderingDeviceDriverMetal' "$syms" || die "no Metal driver in $lib"
  if grep -E '^ +U .*(MFXSpatial|MFXTemporal|MTLFX)' "$syms"; then
    die "$lib uses MetalFX, which the simulator does not have"
  fi
  # these are in the device SDK but not in the simulator SDK
  if grep -E '^ +U _(MTLIOErrorDomain|MTLTensorDomain)$' "$syms"; then
    die "$lib needs Metal symbols that the simulator SDK does not have"
  fi
  if [ "$variant" = mono ]; then
    grep -q ' T .*CSharpLanguage' "$syms" || die "no C# in $lib"
  elif grep -q ' T .*CSharpLanguage' "$syms"; then
    die "C# in the standard template $lib"
  fi
}

check_zip() {
  local list f; list=$(unzip -Z1 "$1")
  for f in \
    libgodot.ios.debug.xcframework/ios-arm64_x86_64-simulator/libgodot.a \
    libgodot.ios.release.xcframework/ios-arm64_x86_64-simulator/libgodot.a \
    MoltenVK.xcframework/Info.plist \
    MoltenVK.xcframework/ios-arm64_x86_64-simulator/libMoltenVK.a; do
    grep -qxF "$f" <<< "$list" || die "no $f in $1"
  done
  # since 4.7 the camera module is a library of its own
  if grep -qxF libgodot_camera.ios.release.xcframework/Info.plist <<< "$list"; then
    for f in debug release; do
      f="libgodot_camera.ios.$f.xcframework/ios-arm64_x86_64-simulator/libgodot_camera.a"
      grep -qxF "$f" <<< "$list" || die "no $f in $1"
    done
  fi
}

cmd_build() {
  local version=$1 variant=$2; check_variant "$variant"
  local commit; commit=$(branch_commit "$version")
  local mvk; mvk=$(moltenvk_dir)
  # a separate tree for each variant: both write the same file names to bin/
  local src="$WORK/src/$version-$variant"
  if [ ! -f "$src/SConstruct" ]; then
    git -C "$here" worktree prune
    git -C "$here" worktree add --detach "$src" "$commit"
  else
    git -C "$src" checkout -q --detach "$commit"
  fi
  [ "$(git -C "$src" rev-parse HEAD)" = "$commit" ] || die "$src is not at $commit"
  [ -z "$(git -C "$src" status --porcelain --untracked-files=no)" ] || die "$src has local changes"
  # no old libraries in the new bundle
  rm -rf "${src:?}/bin"

  local flags=(platform=ios arch=arm64 simulator=yes metal=yes vulkan=no)
  # The exporter for 4.6 and 4.7 always adds MoltenVK.xcframework to the Xcode project, so it must be in the bundle.
  # The engine does not use it.
  flags+=("vulkan_sdk_path=$mvk")
  # 4.8 added a screen reader library. A streamed simulator does not need it.
  if grep -q accesskit "$src/platform/ios/detect.py"; then flags+=(accesskit=no); fi
  if [ "$variant" = mono ]; then flags+=(module_mono_enabled=yes); fi
  local jobs=${JOBS:-$(sysctl -n hw.ncpu)}

  local t0=$SECONDS
  log "build $version $variant debug ($commit)"
  (cd "$src" && scons target=template_debug "${flags[@]}" -j"$jobs")
  log "build $version $variant release, and the bundle"
  (cd "$src" && scons target=template_release "${flags[@]}" generate_bundle=yes -j"$jobs")
  log "build done in $(( (SECONDS - t0) / 60 )) min"

  check_lib "$src/bin/libgodot.ios.template_debug.arm64.simulator.a" "$variant"
  check_lib "$src/bin/libgodot.ios.template_release.arm64.simulator.a" "$variant"
  check_zip "$src/bin/godot_ios.zip"

  local out; out=$(out_dir "$version" "$commit")
  mkdir -p "$out"
  cp "$src/bin/godot_ios.zip" "$out/$(zip_name "$variant")"
  log "$out/$(zip_name "$variant")"
}

cmd_package() {
  local version=$1 variant
  local commit; commit=$(branch_commit "$version")
  local out; out=$(out_dir "$version" "$commit")
  for variant in standard mono; do
    [ -f "$out/$(zip_name "$variant")" ] || die "no $(zip_name "$variant") in $out (run build $version $variant)"
    check_zip "$out/$(zip_name "$variant")"
  done
  cp "$here/LICENSE.txt" "$out/"
  {
    echo "godot: $version"
    echo "commit: $commit"
    echo "xcode: $(xcodebuild -version | tr '\n' ' ')"
    echo "simulator sdk: $(xcrun --sdk iphonesimulator --show-sdk-version)"
    echo "date: $(date -u +%FT%TZ)"
  } > "$out/build-info.txt"
  (cd "$out" && shasum -a 256 ios.simulator.zip ios.simulator.mono.zip LICENSE.txt build-info.txt > SHA256SUMS)
  log "release files for tag $(basename "$out") in $out"
  ls -l "$out"
}

case "${1:-}" in
  build) [ $# -eq 3 ] || die "usage: build.sh build <version> <variant>"; cmd_build "$2" "$3" ;;
  package) [ $# -eq 2 ] || die "usage: build.sh package <version>"; cmd_package "$2" ;;
  *) sed -n '2,15p' "$0"; exit 1 ;;
esac
