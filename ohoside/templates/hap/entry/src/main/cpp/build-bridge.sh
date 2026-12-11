#!/bin/bash
# Build liblclbridge.so with the full SDK bundled in DevEco Studio.
set -u
export MSYS2_ARG_CONV_EXCL='*'
SDK='@DEVECODIR_WIN@/sdk/default/openharmony/native'
LIBDIR=@PROJECTDIR_WIN@/hap/entry/libs/arm64-v8a
CLANG="$SDK/llvm/bin/clang++.exe"

"$CLANG" --target=aarch64-linux-ohos -std=c++17 -fPIC -shared -O2 \
  --sysroot="$SDK/sysroot" \
  -I"$SDK/sysroot/usr/include" \
  -I"$SDK/llvm/lib/aarch64-linux-ohos/c++/v1" \
  -I"$LIBDIR" \
  -o "$LIBDIR/liblclbridge.so" \
  @PROJECTDIR_WIN@/hap/entry/src/main/cpp/napi_init.cpp \
  -L"$SDK/sysroot/usr/lib/aarch64-linux-ohos" \
  -L"$SDK/llvm/lib/aarch64-linux-ohos" \
  -lace_napi.z -lace_ndk.z -lhilog_ndk.z -lnative_window \
  "$LIBDIR/liblclapp.so" \
  -lc++ -lc++abi
echo "BUILD_EXIT=$?"
ls -la @PROJECTDIR_UNIX@/hap/entry/libs/arm64-v8a/liblclbridge.so
