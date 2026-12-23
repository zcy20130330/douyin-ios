#!/usr/bin/env bash
# 一键构建未签名 IPA（需要 macOS + Xcode，含 iOS SDK）
set -euo pipefail
cd "$(dirname "$0")"

PROJECT="QinglanChat.xcodeproj"
SCHEME="QinglanChat"
CONFIGURATION="${CONFIGURATION:-Release}"
BUILD_DIR="${BUILD_DIR:-$(pwd)/build}"
DERIVED="${DERIVED_DATA:-$BUILD_DIR/DerivedData}"
APP="$DERIVED/Build/Products/${CONFIGURATION}-iphoneos/QinglanChat.app"
IPA="${IPA_PATH:-$BUILD_DIR/QinglanChat-unsigned.ipa}"

command -v xcodebuild >/dev/null 2>&1 || { echo "错误：找不到 xcodebuild，请在安装了 Xcode 的 macOS 上运行本脚本"; exit 1; }
echo "== Xcode =="
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version | awk '{print "iOS SDK: "$0}'

rm -rf "$BUILD_DIR/Payload" "$IPA"
mkdir -p "$BUILD_DIR"

TARGET_SETTING=""
if [ -n "${DEPLOYMENT_TARGET:-}" ]; then
  TARGET_SETTING="IPHONEOS_DEPLOYMENT_TARGET=$DEPLOYMENT_TARGET"
fi

echo "== 构建 $SCHEME ($CONFIGURATION${DEPLOYMENT_TARGET:+, iOS $DEPLOYMENT_TARGET+}）=="
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED" \
  COMPILER_INDEX_STORE_ENABLE=NO \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  $TARGET_SETTING \
  build

if [ ! -d "$APP" ]; then
  echo "错误：未找到构建产物 $APP"
  exit 1
fi

mkdir -p "$BUILD_DIR/Payload"
cp -R "$APP" "$BUILD_DIR/Payload/QinglanChat.app"
(cd "$BUILD_DIR" && zip -qry "$IPA" Payload)
rm -rf "$BUILD_DIR/Payload"
echo "✅ 已生成未签名 IPA：$IPA"
ls -lh "$IPA"
