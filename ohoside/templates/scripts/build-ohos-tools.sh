#!/bin/bash
# 重建 ohos-tools 下的工具转发器 exe。
# 原理：用主机 FPC 把 ohostool.pas 编译成 Win64 的 ohostool.exe，
# 再按 FPC -XP 期望的工具名复制成三份（运行时按自身文件名分流）。
# 用法：bash scripts/build-ohos-tools.sh
# 可用环境变量 FPC 指定编译器，默认为 C:\fpc 的 x86_64-win64 FPC。
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
TOOLS="$HERE/ohos-tools"
FPC="${FPC:-/c/fpc/fpc/bin/x86_64-win64/fpc.exe}"

if [ ! -x "$FPC" ]; then
  echo "找不到 FPC: $FPC" >&2
  exit 1
fi
if [ ! -f "$TOOLS/ohostool.pas" ]; then
  echo "找不到源码: $TOOLS/ohostool.pas" >&2
  exit 1
fi

BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
cp "$TOOLS/ohostool.pas" "$BUILD/"

if ! ( cd "$BUILD" && "$FPC" -FU. -oohostool.exe ohostool.pas > build.log 2>&1 ); then
  echo "编译 ohostool.pas 失败：" >&2
  grep -E "Error:|Fatal:" "$BUILD/build.log" >&2 || tail -5 "$BUILD/build.log" >&2
  exit 1
fi

for name in aarch64-ohos-clang.exe aarch64-ohos-ld.exe x86_64-ohos-ld.exe; do
  cp -f "$BUILD/ohostool.exe" "$TOOLS/$name"
done
echo "已生成：$TOOLS/aarch64-ohos-clang.exe、aarch64-ohos-ld.exe、x86_64-ohos-ld.exe"
