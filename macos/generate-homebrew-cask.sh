#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd -P)"
VERSION_FILE="${ROOT_DIR}/VERSION"
DEFAULT_VERSION="$(tr -d '[:space:]' < "${VERSION_FILE}")"
VERSION="${1:-${HALODOCK_VERSION:-${DEFAULT_VERSION}}}"
VERSION="${VERSION#v}"
SHA256="${2:-${HALODOCK_DMG_SHA256:-:no_check}}"
OUT_PATH="${3:-${ROOT_DIR}/packaging/homebrew/Casks/halodock.rb}"

mkdir -p "$(dirname "${OUT_PATH}")"

if [[ "${SHA256}" == ":no_check" ]]; then
  SHA_LINE="  sha256 :no_check"
else
  SHA_LINE="  sha256 \"${SHA256}\""
fi

cat > "${OUT_PATH}" <<EOF
cask "halodock" do
  version "${VERSION}"
${SHA_LINE}

  url "https://github.com/Yueyuyu/halodock/releases/download/v#{version}/HaloDock-#{version}-macOS-universal.dmg"
  name "HaloDock"
  desc "Lightweight read-only multi-AI quota, billing, and telemetry floating rail"
  homepage "https://github.com/Yueyuyu/halodock"

  depends_on macos: ">= :ventura"

  app "HaloDock.app"

  zap trash: [
    "~/Library/Application Support/HaloDock",
    "~/Library/Preferences/io.github.yueyuyu.halodock.plist",
  ]

  caveats <<~EOS
    Because indie open-source builds of HaloDock are not yet Apple Developer notarized,
    if macOS Gatekeeper blocks the first launch, run:
      xattr -cr /Applications/HaloDock.app
  EOS
end
EOF

echo "==> Generated Homebrew Cask at ${OUT_PATH} (v${VERSION})"
