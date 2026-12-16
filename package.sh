#!/bin/bash
# Add the licence, checksums and build information to the two templates, ready for a release.
# Run build.sh for standard and mono first.
#
#   ./package.sh 4.7.2

set -euo pipefail
cd "$(dirname "$0")"

version=${1:?"usage: ./package.sh <version>"}
commit=$(git rev-parse "origin/$version-simulator")
out=$PWD/work/out/$version-$(git rev-parse --short=9 "$commit")

cp LICENSE.txt "$out/"

cat > "$out/build-info.txt" <<INFO
godot: $version
commit: $commit
xcode: $(xcodebuild -version | tr '\n' ' ')
date: $(date -u +%Y-%m-%d)
INFO

# This fails if one of the templates isn't there
cd "$out"
shasum -a 256 ios.simulator.zip ios.simulator.mono.zip LICENSE.txt build-info.txt > SHA256SUMS
cat SHA256SUMS
