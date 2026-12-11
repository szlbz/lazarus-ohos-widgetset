#!/bin/bash
# x86_64-ohos FPC emits VMT/RTTI/INIT pointer tables in read-only .rodata.n_*
# sections. Their R_X86_64_RELATIVE relocations land in a read-only PT_LOAD,
# which the OHOS loader rejects (EACCES). Convert every .rodata.* section in
# the x86_64-ohos unit .o files to writable data so lld places them in RW.
set -u
# 路径优先取工程生成的 scripts/config.sh；默认值指向 DevEco 自带 SDK。
CFG="$(dirname "$0")/scripts/config.sh"
if [ -f "$CFG" ] && ! grep -q '@' "$CFG"; then . "$CFG"; fi
NATIVE_DIR="${OHOS_NATIVE_DIR:-/c/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/native}"
OBJCOPY="$NATIVE_DIR/llvm/bin/llvm-objcopy.exe"
RE="$NATIVE_DIR/llvm/bin/llvm-readelf.exe"

LAZ_UNITS="${LAZARUS_DIR_UNIX:-/c/111/lazarus}/lcl/units/x86_64-ohos"
FPC_UNITS="${FPC_UNITS_DIR_UNIX:-/c/111/fpc-ohos/units}/x86_64-ohos"
DIRS=(
  "$LAZ_UNITS"
  "$FPC_UNITS/rtl"
  "$FPC_UNITS/rtl-objpas"
)
[ -n "${PROJECT_DIR_UNIX:-}" ] && DIRS+=( "$PROJECT_DIR_UNIX" )

# 只处理上次修补之后新生成的 .o：构建时大部分目标文件是复用的，
# 全量扫描 400+ 个 .o 要两分钟。删掉 stamp 文件可强制全量重打。
STAMP="$(dirname "$0")/.rodata-patched.stamp"
if [ -f "$STAMP" ]; then NEWER=( -newer "$STAMP" ); else NEWER=(); fi
count=0
for d in "${DIRS[@]}"; do
  [ -d "$d" ] || continue
  while IFS= read -r -d '' obj; do
    # collect .rodata.* section names that are currently read-only (flag A)
    secs=$("$RE" -SW "$obj" 2>/dev/null | awk '/\.rodata\./ {print $2}' | sort -u)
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
