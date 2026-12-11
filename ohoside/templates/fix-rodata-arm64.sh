#!/bin/bash
# Convert every .rodata.* section in the aarch64-ohos unit/object files to
# writable data.
#
# FPC emits VMT / RTTI / INIT pointer tables into read-only .rodata.n_* sections.
# Their R_AARCH64_RELATIVE relocations land in a read-only PT_LOAD, which the
# OHOS loader rejects (EACCES) at dlopen time.  Marking the sections as data
# makes lld place them in a writable segment, where a relative relocation is
# allowed and needs no text relocation.
set -u
# NOTE: do NOT export MSYS2_ARG_CONV_EXCL here.  llvm-readelf/llvm-objcopy are
# native Windows binaries: with argument conversion disabled they receive
# "/c/111/..." and fail to open it, which silently produced an empty section
# list.  Letting MSYS convert the path to "C:/..." is what makes this work.
unset MSYS2_ARG_CONV_EXCL
# 路径优先取工程生成的 scripts/config.sh；默认值指向 DevEco 自带 SDK。
CFG="$(dirname "$0")/scripts/config.sh"
if [ -f "$CFG" ] && ! grep -q '@' "$CFG"; then . "$CFG"; fi
NATIVE_DIR="${OHOS_NATIVE_DIR:-/c/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/native}"
OBJCOPY="$NATIVE_DIR/llvm/bin/llvm-objcopy.exe"
RE="$NATIVE_DIR/llvm/bin/llvm-readelf.exe"

LAZ_UNITS="${LAZARUS_DIR_UNIX:-/c/111/lazarus}/lcl/units/aarch64-ohos"
FPC_UNITS="${FPC_UNITS_DIR_UNIX:-/c/111/fpc-ohos/units}/aarch64-ohos"
DIRS=(
  "$LAZ_UNITS"
  "$FPC_UNITS/rtl"
  "$FPC_UNITS/rtl-objpas"
)

# 只处理上次修补之后新生成的 .o：构建时大部分目标文件是复用的，
# 全量扫描 400+ 个 .o 要两分钟。删掉 stamp 文件可强制全量重打。
STAMP="$(dirname "$0")/.rodata-patched.stamp"
if [ -f "$STAMP" ]; then NEWER=( -newer "$STAMP" ); else NEWER=(); fi
count=0
for d in "${DIRS[@]}"; do
  [ -d "$d" ] || continue
  while IFS= read -r -d '' obj; do
    # Section numbers can be printed as "[  12]", so "$2" is the number, not
    # the name.  Extract the name by pattern instead of by column.
    secs=$("$RE" -SW "$obj" 2>/dev/null \
      | awk 'match($0, /\.rodata\.[A-Za-z0-9_.]+/) { print substr($0, RSTART, RLENGTH) }' \
      | sort -u)
    [ -z "$secs" ] && continue
    args=()
    while IFS= read -r s; do
      [ -z "$s" ] && continue
      args+=(--set-section-flags "$s=alloc,load,data,contents")
    done <<< "$secs"
    [ ${#args[@]} -eq 0 ] && continue
    "$OBJCOPY" "${args[@]}" "$obj" 2>/dev/null && count=$((count+1))
  done < <(find "$d" -maxdepth 1 -name '*.o' "${NEWER[@]}" -print0)
done
echo "FIXED_OBJECTS=$count"
touch "$STAMP"
