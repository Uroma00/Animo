#!/bin/zsh
# Builds the film studio and runs it. On its own, it lists what it can do.
set -e
here="${0:A:h}"; root="${here:h}"
bin="${TMPDIR:-/tmp}/animo-film"
mkdir -p "$bin"
sources=("${(@f)$(find "$root/Animo" -name '*.swift' ! -path "$root/Animo/App/*")}")
xcrun swiftc -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target arm64-apple-macos26.0 \
  -swift-version 5 -default-isolation MainActor -parse-as-library ${=FILM_FLAGS:--O} \
  "${sources[@]}" "$here"/Film/*.swift -o "$bin/film"
export FILM_SHADERS="$here/Film"
[[ "$1" == build ]] || "$bin/film" "$@" -AppleLanguages "(en)" -AppleLocale en_US
