#!/bin/bash
# 用 DevEco 的 hvigor 把当前工程打包成未签名 HAP。
set -u
. "$(dirname "$0")/config.sh"
export DEVECO_SDK_HOME="$DEVECO_DIR\\sdk"
export JAVA_HOME="$DEVECO_DIR\\jbr"
export PATH="$DEVECO_DIR_UNIX/jbr/bin:$DEVECO_DIR_UNIX/tools/node:$PATH"
HVIGOR="$DEVECO_DIR_UNIX/tools/hvigor/bin/hvigorw.bat"
LOG="$PROJECT_DIR_UNIX/hapbuild.log"
BP="$PROJECT_DIR_UNIX/hap/entry/build-profile.json5"

# hvigor 会为 build-profile.json5 里列出的每个 ABI 链接一份 liblclapp.so，
# 缺任何一个都直接 BUILD FAILED。而一键流程只会编当前目标那一种架构
# （真机 arm64-v8a / 模拟器 x86_64），所以这里按实际产物裁剪 ABI 列表，
# 打包完成后恢复原文件。
ABIS=""
for a in arm64-v8a x86_64; do
  if [ -f "$PROJECT_DIR_UNIX/hap/entry/libs/$a/liblclapp.so" ]; then
    ABIS="$ABIS\"$a\", "
  fi
done
if [ -z "$ABIS" ]; then
  echo "NO_LCLAPP_SO 没有找到 liblclapp.so，请先执行 Pascal 编译。"
  exit 2
fi
ABIS="[${ABIS%, }]"

BP_BAK=""
if [ -f "$BP" ]; then
  BP_BAK="$BP.ohosidebak"
  cp -f "$BP" "$BP_BAK"
  sed -i "s/\"abiFilters\"[^]]*]/\"abiFilters\": $ABIS/" "$BP"
  echo "ABI_FILTERS=$ABIS"
fi

cd "$PROJECT_DIR_UNIX/hap" || exit 1
rm -rf entry/.cxx entry/build
MSYS2_ARG_CONV_EXCL='*' "$HVIGOR" --stop-daemon > /dev/null 2>&1 || true
MSYS2_ARG_CONV_EXCL='*' "$HVIGOR" --mode module -p module=entry@default assembleHap > "$LOG" 2>&1
RC=$?
if [ -n "$BP_BAK" ] && [ -f "$BP_BAK" ]; then
  mv -f "$BP_BAK" "$BP"
fi
grep -a "BUILD SUCCESSFUL\|BUILD FAILED\|hvigor ERROR" "$LOG" | tail -8 || true
exit "$RC"
