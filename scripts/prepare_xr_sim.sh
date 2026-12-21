#!/usr/bin/env bash
# 选择可用的 iOS 18.7（否则最高 18.x / 最高可用）运行时并创建 iPhone XR 模拟器
set -euo pipefail
xcrun simctl list runtimes -j > /tmp/runtimes.json
SELECT_LINE="$(python3 - <<'PY'
import json
d=json.load(open('/tmp/runtimes.json'))
rts=[r for r in d.get('runtimes',[]) if r.get('isAvailable', True)]
def pick(pred):
    for r in rts:
        v=str(r.get('version',''))
        n=str(r.get('name',''))
        if pred(v,n): return r
    return None
def key(r):
    try: return [int(x) for x in str(r.get('version','0')).split('.')]
    except Exception: return [0]
r=pick(lambda v,n: v=='18.7' or v.startswith('18.7.') or '18.7' in n)
note=''
if not r:
    cands=[x for x in rts if str(x.get('version','')).startswith('18.') or str(x.get('name','')).startswith('iOS 18.')]
    r=max(cands,key=key) if cands else None
    note='fallback-from-18.7'
if not r:
    rts_sorted=sorted(rts,key=key)
    r=rts_sorted[-1] if rts_sorted else None
    note='fallback-to-latest'
if r:
    print('|'.join([str(r.get('version','')), str(r.get('identifier','')), str(r.get('name','')), note]))
PY
)"
SELECTED_IOS="$(echo "$SELECT_LINE" | cut -d'|' -f1)"
RUNTIME_ID="$(echo "$SELECT_LINE" | cut -d'|' -f2)"
RUNTIME_NAME="$(echo "$SELECT_LINE" | cut -d'|' -f3)"
NOTE="$(echo "$SELECT_LINE" | cut -d'|' -f4)"
echo "Selected runtime: $SELECTED_IOS $RUNTIME_ID $RUNTIME_NAME note=$NOTE"
if [ -z "$RUNTIME_ID" ]; then echo "ERROR: 没有可用 iOS 运行时"; exit 1; fi
if [ "$SELECTED_IOS" != "18.7" ]; then
  echo "::warning title=iOS 18.7 runtime unavailable::未获取到 iOS 18.7 运行器，使用 iOS $SELECTED_IOS $RUNTIME_NAME"
fi
xcrun simctl list devicetypes > /tmp/devicetypes.txt
if ! grep -qE '\(com\.apple\.CoreSimulator\.SimDeviceType\.iPhone-XR\)' /tmp/devicetypes.txt; then
  echo "::error title=iPhone XR device type missing::$(grep -i 'iPhone-XR\|Xʀ' /tmp/devicetypes.txt | head -n 5 | tr '\n' ' ')"
  echo "Available devicetypes sample:"
  head -n 40 /tmp/devicetypes.txt
  exit 1
fi
DEVICE_TYPE="com.apple.CoreSimulator.SimDeviceType.iPhone-XR"
UDID="$(xcrun simctl create "Qinglan iPhone XR" "$DEVICE_TYPE" "$RUNTIME_ID")"
echo "iPhone XR simulator: $UDID / iOS $SELECTED_IOS"
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "udid=$UDID" >> "$GITHUB_OUTPUT"
fi
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### iPhone XR 旧系统测试"
    echo "- 目标运行时: iOS 18.7"
    echo "- 实际运行时: iOS $SELECTED_IOS ($RUNTIME_NAME) $NOTE"
    echo "- 模拟器: $UDID"
    echo "- 安装包: 由 Xcode 16 旧 SDK 编译的模拟器 App"
  } >> "$GITHUB_STEP_SUMMARY"
fi
