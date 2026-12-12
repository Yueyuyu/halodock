#!/bin/bash
set -euo pipefail
src="$(cd "$(dirname "$0")" && pwd -P)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/halodock-test.XXXXXXXX")"
trap 'rm -rf -- "$tmp"' EXIT
if [[ "$(uname -s)" == Darwin ]]; then
  swiftc=(xcrun --sdk macosx swiftc)
  sqlite_flags=(-lsqlite3)
else
  command -v swiftc >/dev/null || { echo '核心测试需要 Swift 5.7+；完整 .app/DMG 验收须 macOS。' >&2; exit 1; }
  swiftc=(swiftc)
  sqlite_flags=()
fi
"${swiftc[@]}" -swift-version 5 -parse-as-library "$src/Tests/StdioFixture.swift" -o "$tmp/stdio-fixture"
"${swiftc[@]}" -swift-version 5 -parse-as-library "${sqlite_flags[@]}" "$src/Sources/CompanionModel.swift" "$src/Sources/CodexLifecycle.swift" \
  "$src/Sources/CodexRPC.swift" "$src/Sources/FloatingPlacement.swift" "$src/Sources/FloatingTheme.swift" \
  "$src/Sources/PulseApplications.swift" "$src/Sources/NetworkHealthModel.swift" \
  "$src/Sources/NetworkHistoryStore.swift" "$src/Sources/NetworkRecovery.swift" \
  "$src/Sources/UsageBillingModel.swift" "$src/Sources/UsageBillingCollector.swift" \
  "$src/Sources/HaloPlatformModel.swift" "$src/Sources/CompanionInsights.swift" \
  "$src/Tests/CoreTests.swift" -o "$tmp/core-tests"
"$tmp/core-tests" "$tmp/stdio-fixture"
