#!/usr/bin/env bash
# 对指定已启动/可启动的模拟器安装应用并截取全部页面
set -euo pipefail
UDID="${1:?usage: capture_screenshots.sh <udid> <outdir> [filename-prefix] [app-path]}"
OUT="${2:?usage: capture_screenshots.sh <udid> <outdir> [filename-prefix] [app-path]}"
PREFIX="${3:-}"
APP="${4:-build/SimDerived/Build/Products/Debug-iphonesimulator/QinglanChat.app}"

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl install "$UDID" "$APP"
xcrun simctl status_bar "$UDID" override --time "09:41" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 2>/dev/null || true
xcrun simctl spawn "$UDID" defaults write com.apple.Preferences DidShowContinuousPathIntroduction -bool true 2>/dev/null || true
xcrun simctl spawn "$UDID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true 2>/dev/null || true
BUNDLE="com.qinglan.chat"
mkdir -p "$OUT"
shoot() {
  name="$1"; shift
  file="${PREFIX}${name}"
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  sleep 0.3
  xcrun simctl launch "$UDID" "$BUNDLE" "$@" >/dev/null
  sleep 2.5
  xcrun simctl io "$UDID" screenshot "$OUT/${file}.png"
  echo "captured $file"
}
shoot 01-messages -QLPreview messages -QLPreviewDemo YES
shoot 02-profile -QLPreview profile -QLPreviewDemo YES
shoot 03-chat-group -QLPreview chat-group -QLPreviewDemo YES
shoot 03b-chat-sticky -QLPreview chat-sticky -QLPreviewDemo YES
shoot 03c-chat-cards -QLPreview chat-cards -QLPreviewDemo YES
shoot 04-chat-friend -QLPreview chat-friend -QLPreviewDemo YES
shoot 04b-chat-menu -QLPreview chat-menu -QLPreviewDemo YES
shoot 04c-chat-menu-group -QLPreview chat-menu-group -QLPreviewDemo YES
shoot 04d-chat-menu-member -QLPreview chat-menu-member -QLPreviewDemo YES
shoot 04e-chat-menu-admin-blocked -QLPreview chat-menu-admin -QLPreviewDemo YES
shoot 05-contacts -QLPreview contacts -QLPreviewDemo YES
shoot 06-search -QLPreview search -QLPreviewDemo YES -QLPreviewQuery a
shoot 06b-search-more-contacts -QLPreview search-more-contacts -QLPreviewDemo YES -QLPreviewQuery a
shoot 06c-search-more-groups -QLPreview search-more-groups -QLPreviewDemo YES -QLPreviewQuery a
shoot 06d-search-more-messages -QLPreview search-more-messages -QLPreviewDemo YES -QLPreviewQuery a
shoot 06e-search-thread-detail -QLPreview search-thread-detail -QLPreviewDemo YES -QLPreviewQuery 晚
shoot 06f-chat-locate -QLPreview chat-locate -QLPreviewDemo YES
shoot 07-transfer-file -QLPreview transfer-file -QLPreviewDemo YES
shoot 08-group-manage -QLPreview group-manage -QLPreviewDemo YES
shoot 09-friend-manage -QLPreview friend-manage -QLPreviewDemo YES
shoot 10-group-admin -QLPreview group-admin -QLPreviewDemo YES
shoot 15-group-join-requests -QLPreview group-join-requests -QLPreviewDemo YES
shoot 16-friend-requests -QLPreview friend-requests -QLPreviewDemo YES
shoot 13-astrabot-config -QLPreview astrabot-config -QLPreviewDemo YES
shoot 14-astrabot-plugins -QLPreview astrabot-plugins -QLPreviewDemo YES
shoot 11-group-notice -QLPreview group-notice -QLPreviewDemo YES
shoot 12-group-essence -QLPreview group-essence -QLPreviewDemo YES
ls -lh "$OUT"
