#!/usr/bin/env bash
# 常驻业务告警验收：规则 -> 故障注入触发 -> 站内通知 -> 确认 -> 恢复
#
# 用法：
#   scripts/verify-biz-alarms.sh
#
# 说明：通过失败的受控查询注入真实失败记录（query_history.status=0），
#       演练专用阈值/窗口由脚本临时调整并在退出时还原。
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/dk-mysql.sh"
export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-mysql}"
BASE="${DK_GATEWAY:-http://localhost:8099}"
ADMIN_USER="${ADMIN_USER:-admin}"
ADMIN_PASS="${ADMIN_PASS:-password}"

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '   \033[31m✗ %s\033[0m\n' "$*"; }

TOKEN=$(curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
  -d "{\"username\":\"$ADMIN_USER\",\"password\":\"$ADMIN_PASS\"}" \
  | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null)
[ -n "$TOKEN" ] || { echo "登录失败" >&2; exit 1; }

restore_rule() {
  DK_DB_NAME=data_khaos dk_sql data_khaos -e "UPDATE biz_alarm_rule SET window_minutes=10, threshold=3, cooldown_minutes=15 WHERE rule_code='ORDER_QUERY_ERROR';" >/dev/null 2>&1 || true
}
trap restore_rule EXIT

echo "== 常驻业务告警验收 =="

echo "-- 1. 规则 --"
RULES=$(curl -s "$BASE/api/alarm/rules" -H "Authorization: Bearer $TOKEN")
N=$(printf '%s' "$RULES" | python3 -c 'import sys,json;print(len(json.load(sys.stdin).get("data") or []))' 2>/dev/null)
[ "${N:-0}" -ge 3 ] && ok "告警规则可读（$N 条）" || bad "规则不足: $N"

echo "-- 2. 注入失败查询并评估 --"
# 演练专用：清掉该规则历史事件、临时关闭冷却并调低阈值，保证脚本可重复执行；由 trap 还原
DK_DB_NAME=data_khaos dk_sql data_khaos -e "DELETE FROM biz_alarm_event WHERE rule_code='ORDER_QUERY_ERROR'; UPDATE biz_alarm_rule SET window_minutes=5, threshold=0, cooldown_minutes=0 WHERE rule_code='ORDER_QUERY_ERROR';" >/dev/null
for i in $(seq 1 4); do
  curl -s -m 30 -o /dev/null -X POST "$BASE/api/query/execute" -H "Authorization: Bearer $TOKEN" \
    -H 'Content-Type: application/json' \
    -d '{"datasourceId":"ds_missing_for_alarm","sql":"SELECT * FROM no_such_table_for_alarm_test"}'
done
EVAL=$(curl -s -X POST "$BASE/api/alarm/evaluate" -H "Authorization: Bearer $TOKEN")
OPENED=$(printf '%s' "$EVAL" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("opened",0))' 2>/dev/null)
[ "${OPENED:-0}" -ge 1 ] && ok "故障触发告警（opened=${OPENED}）" || bad "未触发告警: $EVAL"

EVENTS=$(curl -s "$BASE/api/alarm/events?openOnly=true&size=10" -H "Authorization: Bearer $TOKEN")
EID=$(printf '%s' "$EVENTS" | python3 -c '
import sys,json
rows=json.load(sys.stdin).get("data") or []
print(next((r["id"] for r in rows if r.get("ruleCode")=="ORDER_QUERY_ERROR"), (rows[0]["id"] if rows else "")))
' 2>/dev/null)
[ -n "$EID" ] && ok "存在 OPEN 事件（${EID}）" || bad "无 OPEN 事件"

INBOX=$(curl -s "$BASE/api/notify/inbox?current=1&size=20" -H "Authorization: Bearer $TOKEN")
printf '%s' "$INBOX" | grep -q "业务告警" && ok "站内通知已发送（业务告警）" || bad "未找到站内告警通知"

echo "-- 3. 确认事件 --"
ACK=$(curl -s -X POST "$BASE/api/alarm/events/$EID/ack" -H "Authorization: Bearer $TOKEN")
printf '%s' "$ACK" | grep -q '"code":0' && ok "告警已确认" || bad "确认失败: $ACK"

echo "-- 4. 自动恢复 --"
DK_DB_NAME=data_khaos dk_sql data_khaos -e "UPDATE biz_alarm_rule SET window_minutes=1, threshold=3 WHERE rule_code='ORDER_QUERY_ERROR';" >/dev/null
echo "   等待统计窗口滚过（70s）..."
sleep 70
for i in $(seq 1 5); do
  curl -s -m 20 -o /dev/null -X POST "$BASE/api/chat/query" -H "Authorization: Bearer $TOKEN" \
    -H 'Content-Type: application/json' -d '{"question":"2026-11-18订单成交额是多少"}'
done
EVAL2=$(curl -s -X POST "$BASE/api/alarm/evaluate" -H "Authorization: Bearer $TOKEN")
REC=$(printf '%s' "$EVAL2" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("recovered",0))' 2>/dev/null)
[ "${REC:-0}" -ge 1 ] && ok "指标回落，事件自动恢复（recovered=${REC}）" || bad "未自动恢复: $EVAL2"
restore_rule

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
