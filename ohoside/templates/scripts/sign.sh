#!/bin/bash
# 用 OpenHarmony 释放证书对未签名 HAP 签名。
# 签名材料由 config.sh 提供。缺任何一项则跳过并明确列出缺项，
# 不生成 signed 文件——否则 deploy.sh 会优先装一个名为 signed 实为未签名的 HAP，
# 只报 "no signature file"，看不出真正原因。
set -u
. "$(dirname "$0")/config.sh"

BASE="$PROJECT_DIR/hap/entry/build/default/outputs/default"
IN="$BASE/entry-default-unsigned.hap"
OUT="$BASE/entry-default-signed.hap"
[ -f "$IN" ] || { echo "UNSIGNED_HAP_NOT_FOUND=$IN"; exit 1; }

# 先清掉上一次的产物，避免跳过分支把旧文件当成本次结果
rm -f "$OUT"

MISSING=''
[ -n "${SIGN_PROFILE:-}" ] || MISSING="$MISSING Profile"
[ -n "${CERT_CHAIN:-}" ]   || MISSING="$MISSING CertChain"
[ -n "${KEYSTORE:-}" ]     || MISSING="$MISSING KeyStore"
[ -n "${KEY_PWD:-}" ]      || MISSING="$MISSING KeyPwd"
[ -n "${KEYSTORE_PWD:-}" ] || MISSING="$MISSING KeyStorePwd"

if [ -n "$MISSING" ]; then
  echo "SIGN_SKIPPED_NO_MATERIAL 缺少配置项:$MISSING"
  echo "  未签名 HAP 装真机会失败：code 9568320 no signature file"
  echo "  在「项目 → OHOS 助手 → 配置工具路径/包名/签名」补齐后重试"
  exit 0
fi

for f in "$SIGN_PROFILE" "$CERT_CHAIN" "$KEYSTORE"; do
  [ -f "$f" ] || { echo "SIGN_MATERIAL_NOT_FOUND=$f"; exit 1; }
done

LIB="$DEVECO_DIR\\sdk\\default\\openharmony\\toolchains\\lib"
JAVA_HOME="$DEVECO_DIR\\jbr"
LOG=/tmp/ohos-sign.log
"$JAVA_HOME/bin/java" -jar "$LIB\\hap-sign-tool.jar" sign-app \
  -mode localSign -keyAlias "$KEY_ALIAS" \
  -signAlg SHA256withECDSA \
  -appCertFile "$CERT_CHAIN" \
  -profileFile "$SIGN_PROFILE" \
  -inFile "$IN" \
  -outFile "$OUT" \
  -keystoreFile "$KEYSTORE" -keyPwd "$KEY_PWD" -keystorePwd "$KEYSTORE_PWD" \
  -signCode 1 > "$LOG" 2>&1
RC=$?
grep -E "sign-app (success|failed)|ERROR" "$LOG" | tail -4
if [ "$RC" -ne 0 ] || [ ! -f "$OUT" ]; then
  echo "SIGN_FAILED rc=$RC"
  tail -12 "$LOG"
  exit 1
fi
echo "SIGNED=$(basename "$OUT")"
