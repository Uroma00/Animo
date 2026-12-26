#!/bin/zsh
# Builds Animo.app. Usage: Tools/build.sh [Debug|Release] [folder]
set -e
here="${0:A:h}"; root="${here:h}"
configuration="${1:-Release}"; out="${2:-$root/build}"
work="${TMPDIR:-/tmp}/animo-build"
cd "$root"
xcodebuild -project Animo.xcodeproj -target Animo -configuration "$configuration" -sdk macosx -arch arm64 \
  ONLY_ACTIVE_ARCH=YES SYMROOT="$work" OBJROOT="$work/obj" "${@:3}" build > "$work.log" 2>&1 \
  || { grep -E "error:" "$work.log" | sort -u; echo "Build failed, see $work.log"; exit 1; }
mkdir -p "$out"
rm -rf -- "${out:?}/Animo.app"
ditto "$work/$configuration/Animo.app" "$out/Animo.app"
grep -E "Animo/.*warning:" "$work.log" | sort -u || true
echo "Built $out/Animo.app"
