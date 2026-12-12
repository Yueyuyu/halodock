#!/bin/bash
# Standalone AppKit check in an isolated home. Requires a logged-in macOS GUI session.
set -euo pipefail
src="$(cd "$(dirname "$0")" && pwd -P)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/halodock-window.XXXXXXXX")"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/home"
sources=()
for file in "$src"/Sources/*.swift; do
    case "$(basename "$file")" in
        PulseCompanion.swift) sed '/^@main$/d' "$file" > "$tmp/Entry.swift" ;;
        FloatingWindow.swift) cat "$file" "$src/Tests/WindowRouting.swift" > "$tmp/Panel.swift" ;;
        *) sources+=("$file") ;;
    esac
done
xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library "${sources[@]}" "$tmp/Entry.swift" "$tmp/Panel.swift" -o "$tmp/check"
CFFIXED_USER_HOME="$tmp/home" "$tmp/check"
