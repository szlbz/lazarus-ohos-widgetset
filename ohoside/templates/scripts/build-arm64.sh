#!/bin/bash
# 编译当前 OHOS 项目为 aarch64 (真机) 的 liblclapp.so。
# 路径来自同目录的 config.sh，由 IDE 助手生成。
set -u
. "$(dirname "$0")/config.sh"
export MSYS2_ARG_CONV_EXCL='*'
# 统一使用 DevEco 自带 SDK；FPC 需要的 clang/ld 名称由 scripts/ohos-tools 转发
export OHOS_NATIVE_DIR
TOOLS_PREFIX="$PROJECT_DIR\\scripts\\ohos-tools\\aarch64-ohos-"

PP="$FPC_SRC_DIR_UNIX/compiler/ppcrossa64.exe"
U="$FPC_UNITS_DIR/aarch64-ohos"
OUT="$LAZARUS_DIR/lcl/units/aarch64-ohos"
OUTDIR="$PROJECT_DIR_UNIX/hap/entry/libs/arm64-v8a"
mkdir -p "$OUTDIR"
cd "$PROJECT_DIR_UNIX" || exit 1

build() {
  "$PP" -Paarch64 -Tohos -n -Mobjfpc -Sh -Sm -Sc -Sg -S2 -O2 -fPIC \
    -XP"$TOOLS_PREFIX" \
    -k-z -knotext \
    -FR"$FPC_DIR/fpcres.exe" \
    -FU"$OUT" \
    -Fu. \
    -Fu"$PROJECT_DIR/vtfix" \
    -Fu"$PROJECT_DIR" \
    -Fu"$LAZARUS_DIR/lcl/interfaces/ohos" \
    -Fi"$LAZARUS_DIR/lcl/include" \
    -Fu"$LAZARUS_DIR/lcl" \
    -Fu"$LAZARUS_DIR/lcl/widgetset" \
    -Fu"$LAZARUS_DIR/lcl/nonwin32" \
    -Fu"$LAZARUS_DIR/lcl/forms" \
    -Fu"$LAZARUS_DIR/components/lclextensions" \
    -Fi"$LAZARUS_DIR/components/lclextensions/include/ohos" \
    -Fu"$LAZARUS_DIR/components/virtualtreeview" \
    -Fu"$LAZARUS_DIR/components/virtualtreeview/units/carbon" \
    -Fi"$LAZARUS_DIR/components/virtualtreeview/include/intf/ohos" \
    -Fu"$PROJECT_DIR/lazreport" \
    -Fu"$PROJECT_DIR/lazreport/addons/LrBarcodesEx" \
    -Fu"$LAZARUS_DIR/components/lazutils" \
    -Fu"$LAZARUS_DIR/components/freetype" \
    -Fu"$LAZARUS_DIR/components/lazcontrols" \
    -Fu"$LAZARUS_DIR/components/synedit" \
    -Fu"$LAZARUS_DIR/components/cairocanvas" \
    -Fu"$LAZARUS_DIR/components/printers" \
    -Fi"$LAZARUS_DIR/components/printers/unix" \
    -Fu"$LAZARUS_DIR/components/printers/unix" \
    -Fu"$LAZARUS_DIR/packager/registration" \
    -Fu"$FPC_SRC_DIR/packages/fcl-image/src" \
    -Fu"$FPC_SRC_DIR/packages/fcl-base/src" \
    -Fu"$FPC_SRC_DIR/packages/fcl-web/src/base" \
    -Fu"$FPC_SRC_DIR/packages/fcl-net/src" \
    -Fu"$FPC_SRC_DIR/packages/rtl-extra/src/unix" \
    -Fi"$FPC_SRC_DIR/packages/rtl-extra/src/ohos" \
    -Fi"$FPC_SRC_DIR/packages/rtl-extra/src/inc" \
    -Fu"$FPC_SRC_DIR/packages/fcl-json/src" \
    -Fu"$FPC_SRC_DIR/packages/fcl-xml/src" \
    -Fu"$FPC_SRC_DIR/packages/fcl-process/src" \
    -Fi"$FPC_SRC_DIR/packages/fcl-process/src/unix" \
    -Fu"$FPC_SRC_DIR/packages/paszlib/src" \
    -Fu"$FPC_SRC_DIR/packages/hash/src" \
    -Fu"$FPC_SRC_DIR/packages/pasjpeg/src" \
    -Fu"$FPC_SRC_DIR/packages/chm/src" \
    -Fu"$FPC_SRC_DIR/packages/cairo/src" \
    -Fu"$FPC_SRC_DIR/packages/fcl-pdf/src" \
    -Fu"$FPC_SRC_DIR/packages/fcl-db/src/base" \
    -Fu"$FPC_SRC_DIR/packages/fcl-db/src/dbase" \
    -Fu"$FPC_SRC_DIR/packages/fcl-db/src/sqldb" \
    -Fu"$FPC_SRC_DIR/packages/fcl-db/src/sqldb/sqlite" \
    -Fu"$FPC_SRC_DIR/packages/sqlite/src" \
    -Fu"$FPC_SRC_DIR/packages/rtl-objpas/src" \
    -Fi"$FPC_SRC_DIR/packages/rtl-objpas/src/inc" \
    -Fu"$FPC_SRC_DIR/packages/pthreads/src" \
    -Fu"$U/rtl" \
    -Fu"$U/rtl-objpas" \
    -Fl"$OHOS_NATIVE_DIR\\sysroot\\usr\\lib\\aarch64-linux-ohos" \
    -Fl"$PROJECT_DIR/sqlite-build/arm64" \
    -k"--sysroot=\"$OHOS_NATIVE_DIR\\sysroot\"" \
    -dCD_OHOS \
    -oliblclapp.so \
    lclapp.pas
}

echo "=== pass 1: compile ==="
build
RC=$?
echo "FPC_EXIT_1=$RC"
echo "=== patch .rodata sections to writable ==="
bash ./fix-rodata-arm64.sh
echo "=== pass 2: link ==="
build
RC=$?
echo "FPC_EXIT=$RC"
if [ "$RC" -eq 0 ] && [ -f liblclapp.so ]; then
  python clear-textrel.py liblclapp.so 2>/dev/null || python3 clear-textrel.py liblclapp.so 2>/dev/null || true
  cp -f liblclapp.so "$OUTDIR/" && echo "COPIED to $OUTDIR"
  if [ -f "$PROJECT_DIR/sqlite-build/arm64/libsqlite3.so" ]; then
    cp -f "$PROJECT_DIR/sqlite-build/arm64/libsqlite3.so" "$OUTDIR/"
  fi
fi
exit "$RC"
