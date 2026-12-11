#!/bin/bash
# 抓取 LCL OHOS 桥接日志（最近若干行）。参数：device|emulator
# 注意：hilog 的 -t/--type 是日志类型（app/core/init/kmsg），tag 过滤要用 -T/--tag。
# 早先写成 -t LclBridge 会被判为非法类型：Invalid log type ... [CODE: -3]。
set -u
. "$(dirname "$0")/config.sh"

TARGET="${1:-}"
HDC_ARGS=()
if [ "$TARGET" = "emulator" ]; then
  T=$("$HDC" list targets 2>/dev/null | grep '127.0.0.1:' | head -1 | tr -d ' \r')
  if [ -z "$T" ]; then T="$HDC_TARGET"; fi
  if [ -n "$T" ]; then HDC_ARGS=(-t "$T"); fi
elif [ -n "$HDC_TARGET" ]; then
  HDC_ARGS=(-t "$HDC_TARGET")
fi

if [ -z "$("$HDC" "${HDC_ARGS[@]}" list targets 2>/dev/null | tr -d '\r' | grep -v '^\[Empty\]' | grep -v '^[[:space:]]*$')" ]; then
  echo "NO_DEVICE hdc 未检测到任何设备（list targets 为空）"
  exit 2
fi

# -T 按 tag 过滤（桥接 tag 固定为 LclBridge）；-x 读完缓冲区即返回，不会挂住。
# 不能用 -x 与 -z 组合，hilog 会报 "Mutlti commands can't be used in combination [CODE: -31]"。
"$HDC" "${HDC_ARGS[@]}" shell hilog -T LclBridge -x 2>&1 | tr -d '\r' | tail -120
