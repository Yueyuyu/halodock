#!/bin/bash
set -euo pipefail

if [[ "$(uname -s)" != Darwin || $# != 1 || -z "$1" ]]; then
  echo '用法（macOS/Xcode）: bash macos/build-dmg.sh <输出目录>' >&2
  exit 64
fi
src="$(cd "$(dirname "$0")" && pwd -P)"
root="$(cd "$src/.." && pwd -P)"
version="$(tr -d '\r\n' < "$root/VERSION")"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'VERSION 不是三段数字' >&2; exit 1; }
mkdir -p "$1"
dest="$(cd "$1" && pwd -P)"
name="HaloDock-${version}-macOS-universal.dmg"
[[ ! -e "$dest/$name" ]] || { echo '输出文件已存在，不覆盖' >&2; exit 1; }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/halodock-build.XXXXXXXX")"
mount="$tmp/mounted"
attached=0
detach_owned_volume() {
  [[ "$attached" == 1 ]] || return 0
  local attempt status
  for attempt in {1..8}; do
    if hdiutil detach "$mount"; then attached=0; return 0; else status=$?; fi
    # 刚退出卷内的 AppKit 进程时，macOS 可能暂时返回 EBUSY；不强制卸载。
    if [[ "$status" != 16 || "$attempt" == 8 ]]; then
      echo "无法卸载本次验证卷（退出码 $status）: $mount" >&2; return "$status"
    fi
    sleep 1
  done
}
cleanup() {
  # 若卷仍挂载，绝不递归清理挂载点，以免触及卷或 Applications 链接。
  if ! detach_owned_volume; then echo "卸载失败，保留临时目录: $tmp" >&2; return 1; fi
  rm -rf -- "$tmp"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
app="$tmp/stage/HaloDock.app"
res="$app/Contents/Resources"
exe="$app/Contents/MacOS/HaloDock"
mkdir -p "$app/Contents/MacOS" "$res" "$tmp/HaloDock.iconset" "$mount"
cp "$src/Info.plist" "$app/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$version" "$app/Contents/Info.plist"
revision="$(git -C "$root" rev-parse --short HEAD 2>/dev/null || echo local)"
if [[ -n "$(git -C "$root" status --porcelain -- macos 2>/dev/null)" ]]; then revision="$revision-dev"; fi
plutil -replace BuildRevision -string "$revision" "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
cp "$src/NOTICE.txt" "$root/docs/licenses/Pulse-Apache-2.0.txt" "$res/"

# 使用 HaloDock 100% 原创 MIT 图标。新 SDK 可直接栅格化 SVG；部分系统 ImageIO 不支持 SVG，
# 此时从同一原创图标的 halodock-app.ico 提取 256px PNG 帧。
if ! sips -s format png "$root/assets/icons/halodock-icon.svg" --out "$tmp/mark.png" >/dev/null 2>&1 || [[ ! -s "$tmp/mark.png" ]]; then
  /usr/bin/python3 - "$root/assets/icons/halodock-app.ico" "$tmp/mark.png" <<'PY'
from pathlib import Path
import struct, sys
data = Path(sys.argv[1]).read_bytes()
count = struct.unpack_from('<H', data, 4)[0]
for index in range(count):
    width, height, _, _, _, _, size, offset = struct.unpack_from('<4B2H2I', data, 6 + 16 * index)
    frame = data[offset:offset + size]
    if width == height == 0 and frame.startswith(b'\x89PNG\r\n\x1a\n'):
        Path(sys.argv[2]).write_bytes(frame)
        break
else:
    raise SystemExit('Missing HaloDock 256px icon frame')
PY
fi
for base in 16 32 128 256 512; do
  sips -z "$base" "$base" "$tmp/mark.png" --out "$tmp/HaloDock.iconset/icon_${base}x${base}.png" >/dev/null
  double=$((base * 2))
  sips -z "$double" "$double" "$tmp/mark.png" --out "$tmp/HaloDock.iconset/icon_${base}x${base}@2x.png" >/dev/null
done
iconutil -c icns "$tmp/HaloDock.iconset" -o "$res/HaloDock.icns"

sdk="$(xcrun --sdk macosx --show-sdk-path)"
for arch in arm64 x86_64; do
  xcrun --sdk macosx swiftc -swift-version 5 -O -parse-as-library -sdk "$sdk" -target "${arch}-apple-macosx13.0" \
    "$src"/Sources/*.swift -o "$tmp/HaloDock-$arch"
done
xcrun lipo -create "$tmp/HaloDock-arm64" "$tmp/HaloDock-x86_64" -output "$exe"
xcrun lipo "$exe" -verify_arch arm64 && xcrun lipo "$exe" -verify_arch x86_64
chmod 755 "$exe"
# 若本机已通过 macos/setup-dev-cert.sh 安装固定开发证书，优先复用以避免重编丢失 AX 权限；
# 否则在 CI 或干净环境自动回退为临时 ad-hoc 签名（不是 Developer ID，不声称已公证）。
sign_id="${HALODOCK_SIGN_IDENTITY:-}"
if [[ -z "$sign_id" && -z "${GITHUB_ACTIONS:-}" ]]; then
  if security find-identity -v -p codesigning 2>/dev/null | grep -q "HaloDock Dev"; then
    sign_id="HaloDock Dev"
  fi
fi
if [[ -n "$sign_id" ]]; then
  codesign --force --sign "$sign_id" --timestamp=none "$app"
else
  codesign --force --sign - --timestamp=none "$app"
fi
codesign --verify --strict --all-architectures "$app"
ln -s /Applications "$tmp/stage/Applications"
stage_kb="$(du -sk "$tmp/stage" | awk '{print $1}')"
dmg_mb=$(( stage_kb / 1024 + 16 ))
hdiutil create -quiet -srcfolder "$tmp/stage" -volname "HaloDock" -fs HFS+ -size "${dmg_mb}m" -format UDRW "$tmp/rw.dmg"
hdiutil convert -quiet "$tmp/rw.dmg" -format UDZO -o "$tmp/package.dmg"
hdiutil verify "$tmp/package.dmg"
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$mount" "$tmp/package.dmg"
attached=1
installed="$mount/HaloDock.app"
mounted_exe="$installed/Contents/MacOS/HaloDock"
[[ -L "$mount/Applications" && "$(readlink "$mount/Applications")" == /Applications ]]
[[ "$(plutil -extract CFBundleShortVersionString raw "$installed/Contents/Info.plist")" == "$version" ]]
[[ -s "$installed/Contents/Resources/HaloDock.icns" && -s "$installed/Contents/Resources/NOTICE.txt" && -s "$installed/Contents/Resources/Pulse-Apache-2.0.txt" ]]
xcrun lipo "$mounted_exe" -verify_arch arm64 && xcrun lipo "$mounted_exe" -verify_arch x86_64
codesign --verify --strict --all-architectures "$installed"
"$mounted_exe" --self-test
detach_owned_volume
cp "$tmp/package.dmg" "$dest/$name"
shasum -a 256 "$dest/$name"
