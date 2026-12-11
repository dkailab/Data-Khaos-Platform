#!/usr/bin/env bash
# 全量回归门：先单测与语法，再按依赖顺序跑各条可复跑证据脚本
#
# 用法：
#   scripts/verify-all.sh            # 默认全跑（约 8–12 分钟）
#   scripts/verify-all.sh --quick    # 只跑单测与快速接口脚本（跳过长耗时演练）
#   scripts/verify-all.sh --no-runtime  # 只跑构建/单测
#
# 输出：docs/assets/release-check-<时间戳>.md 汇总；任一必需项失败则退出码非 0。
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

BASE="${DK_GATEWAY:-http://localhost:8099}"
QUICK=0
RUNTIME=1
while [ $# -gt 0 ]; do
  case "$1" in
    --quick) QUICK=1; shift ;;
    --no-runtime) RUNTIME=0; shift ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

TS="$(date +%Y%m%d-%H%M%S)"
OUT="docs/assets/release-check-$TS.md"
mkdir -p docs/assets
SUMMARY="$ROOT/backups/verify-all-summary.txt"

RESULTS=()   # name|status|detail
record() { RESULTS+=("$1|$2|$3"); }

section() { printf '\n\033[36m== %s ==\033[0m\n' "$1"; }

run_script() { # <name> <timeout_s> <cmd...>
  local name="$1" tmo="$2"; shift 2
  section "$name"
  local rc=0
  if command -v timeout >/dev/null 2>&1; then
    timeout "$tmo" "$@" >"/tmp/va-$name.log" 2>&1 || rc=$?
  else
    "$@" >"/tmp/va-$name.log" 2>&1 || rc=$?
  fi
  if [ "$rc" = 0 ]; then
    record "$name" PASS "$(tail -1 /tmp/va-$name.log | tr '|' ' ')"
  else
    record "$name" FAIL "rc=$rc $(tail -1 /tmp/va-$name.log | tr '|' ' ')"
  fi
}

# 实时 ADS 夹具仅管理员可见，统一用管理员令牌
ADMIN_PASS="${DK_PASSWORD:-admin123}"
DK_TOKEN="${DK_TOKEN:-$(curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
  -d "{\"username\":\"${ADMIN_USER:-admin}\",\"password\":\"$ADMIN_PASS\"}" \
  | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null)}"
export DK_TOKEN ADMIN_PASS

echo "== Data Khaos 全量回归门 =="
echo "   模式: $([ "$QUICK" = 1 ] && echo quick || echo full) runtime=$RUNTIME"
echo "   时间: $(date '+%F %T')"

section "1/5 Maven 单测（全部模块）"
if mvn -q -B test > /tmp/va-mvn-test.log 2>&1; then
  TOTAL=$(grep -h "<testsuite " */target/surefire-reports/*.xml 2>/dev/null | sed -E 's/.*tests="([0-9]+)".*/\1/' | awk '{s+=$1} END{print s+0}')
  record "maven-test" PASS "总用例 $TOTAL"
else
  record "maven-test" FAIL "详见 /tmp/va-mvn-test.log"
fi

section "2/5 查询与契约层"
DK_PASSWORD="${DK_PASSWORD:-admin123}" ADMIN_PASS="${DK_PASSWORD}" \
  run_script verify-order-dashboard 180 bash scripts/verify-order-dashboard.sh
if [ "$RUNTIME" = 1 ]; then
  [ -n "$DK_TOKEN" ] && export DK_TOKEN; DK_PASSWORD="${DK_PASSWORD:-admin123}" \
    run_script verify-warehouse-realtime 180 bash scripts/verify-warehouse-realtime.sh
fi

section "2.5/5 通用 SQL 权限与 BI 项目范围"
run_script verify-query-permission 300 bash scripts/verify-query-permission.sh
run_script verify-bi-project-scope 300 bash scripts/verify-bi-project-scope.sh

section "3/5 BIChat"
ADMIN_PASS="${DK_PASSWORD:-admin123}" run_script verify-bichat 180 bash scripts/verify-bichat.sh
if [ "$RUNTIME" = 1 ] && [ "$QUICK" = 0 ]; then
  ADMIN_PASS="${DK_PASSWORD:-admin123}" run_script verify-combos 400 bash scripts/verify-bichat-combos.sh
  ADMIN_PASS="${DK_PASSWORD:-admin123}" run_script verify-permission 300 bash scripts/verify-bichat-permission.sh
fi

section "3.5/5 跨域治理"
run_script verify-cross-domain 300 bash scripts/verify-cross-domain.sh

section "3.8/5 项目隔离（IAM-01）"
run_script verify-project-isolation 300 bash scripts/verify-project-isolation.sh

section "3.7/5 图表工作台（指标维度市场）"
run_script verify-chart-builder 300 bash scripts/verify-chart-builder.sh

section "3.9/5 Flink DML 与告警通知"
run_script verify-flink-dml-types 300 bash scripts/verify-flink-dml-types.sh
run_script verify-flink-alert-notify 300 bash scripts/verify-flink-alert-notify.sh

section "4/5 GOV/SQL/RT"
ADMIN_PASS="${DK_PASSWORD:-admin123}" run_script verify-impact 240 bash scripts/verify-impact-analysis.sh
run_script verify-sql01 240 bash scripts/verify-query-job-ownership.sh
run_script verify-flink-recovery 600 bash scripts/verify-flink-recovery.sh

section "4.9/5 增量备份与 PITR"
run_script verify-pitr 600 bash scripts/verify-pitr.sh

section "5/5 OPS"
ADMIN_PASS="${DK_PASSWORD:-admin123}" run_script verify-ops-alerts 400 bash scripts/verify-ops-alerts.sh
if [ "$RUNTIME" = 1 ] && [ "$QUICK" = 0 ]; then
  sleep 5; run_script verify-biz-alarms 400 bash scripts/verify-biz-alarms.sh
  run_script verify-ops-load 600 bash scripts/verify-ops-load.sh
fi

{
  echo "# Data Khaos 全量回归报告"
  echo
  echo "- 时间：$(date '+%F %T')"
  echo "- 模式：$([ "$QUICK" = 1 ] && echo quick || echo full)，runtime=$RUNTIME"
  echo
  echo "| 套件 | 结果 | 摘要 |"
  echo "| --- | --- | --- |"
  fail=0
  for r in "${RESULTS[@]}"; do
    IFS='|' read -r n st d <<< "$r"
    [ "$st" = PASS ] || fail=$((fail + 1))
    echo "| $n | $st | ${d//|/／} |"
  done
  echo
  echo "合计 ${#RESULTS[@]} 套件，失败 ${fail}。"
} > "$OUT"
cat "$OUT"
printf '%s\n' "$OUT" > "$SUMMARY"
echo
[ "$fail" -eq 0 ] || exit 1
