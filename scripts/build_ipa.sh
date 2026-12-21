#!/usr/bin/env bash
# 一键生成已签名 IPA（在 macOS + Xcode 上运行）。
#
# 用法：
#   TEAM_ID=XXXXXXXXXX sh scripts/build_ipa.sh
#   TEAM_ID=XXXXXXXXXX METHOD=ad-hoc     DEFAULT_TOKEN=<token> sh scripts/build_ipa.sh
#   TEAM_ID=XXXXXXXXXX METHOD=app-store  sh scripts/build_ipa.sh
#   TEAM_ID=XXXXXXXXXX METHOD=development sh scripts/build_ipa.sh
#
# 环境变量：
#   TEAM_ID        Apple Developer Team ID（必填；Xcode → Settings → Accounts 可查看）
#   METHOD         ad-hoc（默认）| development | app-store | enterprise
#   DEFAULT_TOKEN  可选：构建期内置 token-MAY_ATTENDANCE（写入 Info.plist 的 MAYDefaultToken）
#   SCHEME         默认 MayQuery
#   PROJECT        默认 MayQuery.xcodeproj
#   CONFIGURATION  默认 Release
#   BUILD_DIR      默认 <项目>/build
#   DIST_DIR       默认 <项目>/dist
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SCHEME="${SCHEME:-MayQuery}"
PROJECT="${PROJECT:-MayQuery.xcodeproj}"
CONFIGURATION="${CONFIGURATION:-Release}"
METHOD="${METHOD:-ad-hoc}"
TEAM_ID="${TEAM_ID:-}"
DEFAULT_TOKEN="${DEFAULT_TOKEN:-}"
BUILD_DIR="${BUILD_DIR:-$ROOT/build}"
DIST_DIR="${DIST_DIR:-$ROOT/dist}"
APP_NAME="五月花查询"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "❌ 此脚本需要在 macOS 上运行（需要 Xcode）。当前系统：$(uname -s)" >&2
  exit 1
fi

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "❌ 未找到 xcodebuild。请安装 Xcode，并在 Xcode → Settings → Locations 中选择 Command Line Tools。" >&2
  exit 1
fi

if [[ -z "$TEAM_ID" ]]; then
  cat >&2 <<'EOF'
❌ 未设置 TEAM_ID。签名导出 IPA 需要 Apple Developer Team ID。
   查看方式：Xcode → Settings → Accounts → 选中 Apple ID，右侧 Team 列表中的 10 位 Team ID。
   用法：TEAM_ID=XXXXXXXXXX sh scripts/build_ipa.sh
   如只想生成未签名 IPA（供 Sideloadly / AltStore / 爱思助手自签）：
       sh scripts/make_unsigned_ipa.sh
EOF
  exit 1
fi

case "$METHOD" in
  ad-hoc|development|app-store|enterprise) ;;
  *)
    echo "❌ 未知 METHOD：$METHOD（可选：ad-hoc | development | app-store | enterprise）" >&2
    exit 1
    ;;
esac

XCODE_VERSION="$(xcodebuild -version | awk 'NR==1 {print $2}')"
XCODE_MAJOR="${XCODE_VERSION%%.*}"
EXPORT_METHOD="$METHOD"
if [[ "${XCODE_MAJOR:-0}" -ge 16 ]]; then
  case "$METHOD" in
    ad-hoc) EXPORT_METHOD="release-testing" ;;
    development) EXPORT_METHOD="debugging" ;;
    app-store) EXPORT_METHOD="app-store-connect" ;;
    enterprise) EXPORT_METHOD="enterprise" ;;
  esac
fi

mkdir -p "$BUILD_DIR" "$DIST_DIR"
ARCHIVE_PATH="$BUILD_DIR/MayQuery.xcarchive"
EXPORT_DIR="$BUILD_DIR/export-$METHOD"
EXPORT_PLIST="$BUILD_DIR/ExportOptions-$METHOD.generated.plist"
rm -rf "$ARCHIVE_PATH" "$EXPORT_DIR"

echo "==> Xcode $XCODE_VERSION · scheme=$SCHEME · method=$METHOD（export method: $EXPORT_METHOD）"
echo "[1/3] Archive（Release，自动签名，Team $TEAM_ID）…"
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE_PATH" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  CODE_SIGN_STYLE=Automatic \
  MAY_DEFAULT_TOKEN="$DEFAULT_TOKEN" \
  archive

echo "[2/3] 导出 IPA…"
cat > "$EXPORT_PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>${EXPORT_METHOD}</string>
  <key>teamID</key>
  <string>${TEAM_ID}</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>compileBitcode</key>
  <false/>
  <key>stripSwiftSymbols</key>
  <true/>
  <key>uploadSymbols</key>
  <false/>
  <key>manageAppVersionAndBuildNumber</key>
  <false/>
</dict>
</plist>
EOF

xcodebuild \
  -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportOptionsPlist "$EXPORT_PLIST" \
  -exportPath "$EXPORT_DIR" \
  -allowProvisioningUpdates

IPA_SRC="$(find "$EXPORT_DIR" -maxdepth 1 -name '*.ipa' -print -quit)"
if [[ -z "$IPA_SRC" ]]; then
  echo "❌ 导出失败：$EXPORT_DIR 下未找到 .ipa" >&2
  exit 1
fi

APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleShortVersionString' "$ARCHIVE_PATH/Info.plist" 2>/dev/null || echo 1.0.0)"
APP_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleVersion' "$ARCHIVE_PATH/Info.plist" 2>/dev/null || echo 1)"
IPA_OUT="$DIST_DIR/${APP_NAME}-${APP_VERSION}(${APP_BUILD})-${METHOD}.ipa"
cp "$IPA_SRC" "$IPA_OUT"

echo "[3/3] 完成"
ls -lh "$IPA_OUT"
shasum -a 256 "$IPA_OUT"
echo "IPA 路径：$IPA_OUT"
echo "提示：ad-hoc 包只能安装到 UDID 已包含在描述文件中的设备；development 同理；app-store 用于上传 App Store Connect / TestFlight。"
