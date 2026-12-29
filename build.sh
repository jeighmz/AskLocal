#!/bin/zsh
set -eu
cd "$(dirname "$0")"
app="Ask Local.app/Contents"
mkdir -p .build
sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk
[[ -d "$sdk" ]] || sdk=$(xcrun --show-sdk-path)
flags=(-sdk "$sdk" -module-cache-path "$PWD/.build/cache" -target arm64-apple-macosx14.0)
if [[ ${1:-} == test ]]; then
    swiftc "${flags[@]}" Documents.swift Checks.swift -o .build/checks
    exec .build/checks
fi
mkdir -p "$app/MacOS" "$app/Resources"
swiftc "${flags[@]}" -O Documents.swift Ollama.swift App.swift -o "$app/MacOS/AskLocal"
cp Info.plist "$app/"
cp Example.txt "$app/Resources/"
codesign --force --sign - "Ask Local.app"
