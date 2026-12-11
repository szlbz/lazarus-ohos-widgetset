#!/bin/bash
# 安装并启动当前 HAP。参数：device|emulator（可选，覆盖 config.sh 的 HDC_TARGET）。
set -u
. "$(dirname "$0")/config.sh"

TARGET="${1:-}"
ONLINE=$("$HDC" list targets 2>/dev/null | tr -d '\r' | grep -v '^\[Empty\]' | grep -v '^[[:space:]]*$' || true)

if [ "$TARGET" = "device" ]; then
  # 真机：不指定 -t，让 hdc 自动选择唯一在线设备
  HDC_TARGET=''
elif [ "$TARGET" = "emulator" ]; then
  # 模拟器：优先用配置里的 target，否则取 hdc 列表里的第一个 127.0.0.1:*
  if [ -z "$HDC_TARGET" ]; then
    HDC_TARGET=$(echo "$ONLINE" | grep '127.0.0.1:' | head -1 | tr -d ' \r')
  fi
fi

# 没有在线设备时直接给出可执行提示，不要再让 hdc 抛两行原始失败
if [ -z "$ONLINE" ]; then
  echo "NO_DEVICE hdc 未检测到任何设备（list targets 为空）"
  if [ "$TARGET" = "emulator" ]; then
    echo "  模拟器：先在 DevEco Studio 启动模拟器，或在配置里填 HdcTarget=127.0.0.1:<端口>"
  else
    echo "  1) 设备端打开 USB 调试，并在弹窗中允许本机调试"
    echo "  2) 换一根能传数据的线，去掉扩展坞/转换头直连机身 USB 口"
    echo "  3) 设备供电不足会反复重连：给设备与扩展坞各自接电源"
    echo "  4) 插好后运行 \"$HDC\" list targets 确认能看到序列号"
  fi
  exit 2
fi

HDC_ARGS=()
if [ -n "$HDC_TARGET" ]; then HDC_ARGS=(-t "$HDC_TARGET"); fi

HAP="$PROJECT_DIR_UNIX/hap/entry/build/default/outputs/default/entry-default-signed.hap"
[ -f "$HAP" ] || HAP="$PROJECT_DIR_UNIX/hap/entry/build/default/outputs/default/entry-default-unsigned.hap"
[ -f "$HAP" ] || { echo "HAP_NOT_FOUND"; exit 1; }

cd "$(dirname "$HAP")" || exit 1
echo "TARGET=$TARGET HDC_TARGET=${HDC_TARGET:-auto} HAP=$(basename "$HAP")"
case "$HAP" in
  *-signed.hap) ;;
  *) echo "WARN 当前是未签名 HAP，真机安装会因签名校验失败；请在「配置工具路径/包名/签名」填入签名材料" ;;
esac
"$HDC" "${HDC_ARGS[@]}" install -r "$(basename "$HAP")" 2>&1 | tail -3 || exit 1
"$HDC" "${HDC_ARGS[@]}" shell aa force-stop "$BUNDLE_NAME" > /dev/null 2>&1 || true
"$HDC" "${HDC_ARGS[@]}" shell aa start -a EntryAbility -b "$BUNDLE_NAME" 2>&1 | tail -3
