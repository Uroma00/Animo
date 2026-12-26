#!/bin/zsh
# Builds the app and the disk image people download. Usage: Tools/package.sh [folder]
set -e
here="${0:A:h}"; root="${here:h}"; out="${1:-$root/build/release}"
work="$(mktemp -d "${TMPDIR:-/tmp}/animo-package.XXXXXX")"; disk=""
trap '[[ -z "$disk" ]] || hdiutil detach "$disk" -quiet || true; rm -rf -- "$work"' EXIT
mkdir -p "$out"

"$here/build.sh" Release "$work" &
app=$!
sources=("${(@f)$(find "$root/Animo" -name '*.swift' ! -path "$root/Animo/App/*")}")
xcrun swiftc -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target arm64-apple-macos26.0 \
  -swift-version 5 -default-isolation MainActor -parse-as-library -Onone \
  "${sources[@]}" "$here/DiskImage.swift" -o "$work/diskimage" &
wait $!
wait $app

# A writable disk first: the window's layout has to point at a picture that's already there.
hdiutil create "$work/disk.dmg" -volname Animo -fs APFS -size 64m -quiet
disk="$(hdiutil attach "$work/disk.dmg" -nobrowse -noautoopen 2>/dev/null | awk -F '\t' '/\/Volumes\//{print $NF}')"
ditto "$work/Animo.app" "$disk/Animo.app"
ln -s /Applications "$disk/Applications"
cp "$work/Animo.app/Contents/Resources/AppIcon.icns" "$disk/.VolumeIcon.icns"
xattr -wx com.apple.FinderInfo "0000000000000000040000000000000000000000000000000000000000000000" "$disk"
"$work/diskimage" "$disk"
rm -rf -- "$disk/.fseventsd" 2>/dev/null || true
# What people download must not tell whose Mac it was built on.
if grep -rqaF -e "$HOME" -e "$work" "$disk"; then echo "A local path ended up in the disk image"; exit 1; fi
hdiutil detach "$disk" -quiet; disk=""

hdiutil convert "$work/disk.dmg" -format ULMO -o "$out/Animo.dmg" -ov -quiet
(cd "$out" && shasum -a 256 Animo.dmg > Animo.dmg.sha256)
echo "Packaged $out/Animo.dmg, $(du -h "$out/Animo.dmg" | cut -f1 | tr -d ' ')"
