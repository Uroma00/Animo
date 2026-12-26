#!/bin/zsh
# Draws every state of the island, without opening a window. Usage: Tools/snapshots.sh [folder]
set -e
here="${0:A:h}"; root="${here:h}"
out="${1:-$root/build/snapshots}"; bin="${TMPDIR:-/tmp}/animo-snapshots"
mkdir -p "$out" "$bin"
sources=("${(@f)$(find "$root/Animo" -name '*.swift' ! -path "$root/Animo/App/*")}")
xcrun swiftc -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target arm64-apple-macos26.0 \
  -swift-version 5 -default-isolation MainActor -parse-as-library -Onone \
  "${sources[@]}" "$here/Snapshots.swift" -o "$bin/snapshots"
"$bin/snapshots" "$out" -AppleLanguages "(en)" -AppleLocale en_US
