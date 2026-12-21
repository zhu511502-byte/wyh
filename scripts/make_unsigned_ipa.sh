#!/usr/bin/env bash
# 生成未签名 IPA（在 macOS + Xcode 上运行）：
#   sh scripts/make_unsigned_ipa.sh
#   DEFAULT_TOKEN=<token> sh scripts/make_unsigned_ipa.sh
#
# 产物：dist/五月花查询-<版本>-unsigned.ipa
# 用途：交给 Sideloadly / AltStore / 爱思助手 等使用你自己的 Apple ID 签名安装；
#       或在 Xcode 中重新签名后安装到真机。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SCHEME="${SCHEME:-MayQuery}"
PROJECT="${PROJECT:-MayQuery.xcodeproj}"
CONFIGURATION="${CONFIGURATION:-Release}"
DEFAULT_TOKEN="${DEFAULT_TOKEN:-}"
BUILD_DIR="${BUILD_DIR:-$ROOT/build/unsigned}"
DIST_DIR="${DIST_DIR:-$ROOT/dist}"
APP_NAME="五月花查询"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "❌ 此脚本需要在 macOS 上运行（需要 Xcode）。当前系统：$(uname -s)" >&2
  exit 1
fi
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "❌ 未找到 xcodebuild。请安装 Xcode 并启用 Command Line Tools。" >&2
  exit 1
fi

mkdir -p "$DIST_DIR"
rm -rf "$BUILD_DIR"

echo "[1/3] 编译（不签名）…"
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -sdk iphoneos \
  -derivedDataPath "$BUILD_DIR/dd" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGN_ENTITLEMENTS="" \
  MAY_DEFAULT_TOKEN="$DEFAULT_TOKEN" \
  build

APP_PATH="$BUILD_DIR/dd/Build/Products/${CONFIGURATION}-iphoneos/MayQuery.app"
if [[ ! -d "$APP_PATH" ]]; then
  echo "❌ 未找到构建产物：$APP_PATH" >&2
  exit 1
fi

echo "[2/3] 打包 Payload…"
rm -rf "$BUILD_DIR/Payload"
mkdir -p "$BUILD_DIR/Payload"
cp -R "$APP_PATH" "$BUILD_DIR/Payload/MayQuery.app"

APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Info.plist" 2>/dev/null || echo 1.0.0)"
APP_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_PATH/Info.plist" 2>/dev/null || echo 1)"
IPA_OUT="$DIST_DIR/${APP_NAME}-${APP_VERSION}(${APP_BUILD})-unsigned.ipa"
rm -f "$IPA_OUT"

echo "[3/3] 生成 IPA…"
(cd "$BUILD_DIR" && zip -qry "$IPA_OUT" Payload)

ls -lh "$IPA_OUT"
shasum -a 256 "$IPA_OUT"
echo "IPA 路径：$IPA_OUT"
echo "下一步：使用 Sideloadly（Windows/macOS）或 AltStore 选择该 IPA，用自己的 Apple ID 签名后安装到设备。"
