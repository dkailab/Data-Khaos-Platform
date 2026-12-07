#!/usr/bin/env bash
# RT-02 提交失败、回执恢复与同键重放：独立验收脚本
#
# 场景与用例映射（FlinkSqlDeliveryTest）：
#   明确失败     -> rejectsInvalidInsertBeforeDispatchAndAllowsCorrectedVersion
#   同请求重放   -> 同上（同 requestKey 返回同一运行，不重复派发）
#   回执未知恢复 -> recoversOriginalSqlSubmissionReceiptWithoutDispatchingAgain
#   恢复后不重复启动 -> 同上（dispatches=1，最终 FINISHED 后无活动运行）
#
# 用法：
#   scripts/verify-flink-recovery.sh                 # 确定性模拟网关
#   DK_FLINK_SQL_GATEWAY=https://... DK_FLINK_JOBMANAGER=http://... \
#     scripts/verify-flink-recovery.sh               # 额外跑真实 Flink 网关
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_DIR="${DK_TEST_LOG_DIR:-$ROOT/backups/test-logs}"
mkdir -p "$LOG_DIR"
TS="$(date +%Y%m%d-%H%M%S)"
LOG="$LOG_DIR/flink-recovery-$TS.log"

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '   \033[31m✗ %s\033[0m\n' "$*"; }

echo "== RT-02 提交恢复与同键重放验收 =="
echo "   日志: $LOG"

echo "-- 1. 确定性模拟网关（明确失败 / 同键重放 / 回执未知恢复）--"
if mvn -q -pl data-khaos-workflow -am test -Dtest=FlinkSqlDeliveryTest -Dsurefire.failIfNoSpecifiedTests=false > "$LOG" 2>&1; then
  ok "FlinkSqlDeliveryTest 全绿（含四个验收场景）"
else
  bad "FlinkSqlDeliveryTest 失败，详见 $LOG"
fi

echo "-- 2. 真实 Flink 网关 --"
if [ -n "${DK_FLINK_SQL_GATEWAY:-}" ]; then
  if mvn -q -pl data-khaos-workflow test \
      -Dtest='FlinkSqlDeliveryTest#realFlinkValidatesStartsStopsAndRestoresFromSavepoint' -Dsurefire.failIfNoSpecifiedTests=false >> "$LOG" 2>&1; then
    ok "真实网关：校验、启动、保存点停止与恢复通过"
  else
    bad "真实网关用例失败，详见 $LOG"
  fi
else
  echo "   未设置 DK_FLINK_SQL_GATEWAY，跳过真实网关（模拟网关结果仍覆盖全部状态机路径）"
fi

echo "-- 3. 场景对照 --"
printf '   %-28s %s\n' "明确失败且不派发" "rejectsInvalidInsertBeforeDispatchAndAllowsCorrectedVersion"
printf '   %-28s %s\n' "同键重放返回同一运行" "同上（requestKey 幂等）"
printf '   %-28s %s\n' "回执未知 -> RECONCILING" "recoversOriginalSqlSubmissionReceiptWithoutDispatchingAgain"
printf '   %-28s %s\n' "恢复原 Job ID 且不重复启动" "同上（dispatches=1）"

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
