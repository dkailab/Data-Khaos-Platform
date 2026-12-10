#!/usr/bin/env bash
# RT-03：告警事件 -> 平台站内通知接入验收
#
# 用法：
#   scripts/verify-flink-alert-notify.sh
set -uo pipefail

BASE="${DK_GATEWAY:-http://localhost:8099}"
NOTIFY_HOST="${NOTIFY_HOST:-http://dk-notification:8090}"
RECEIVER_ID="${ALERT_RECEIVER_ID:-1}"
ALERT_TOKEN="${FLINK_ALERT_NOTIFICATION_TOKEN:-dev-local-token}"
ADMIN_USER="${ADMIN_USER:-admin}"
ADMIN_PASS="${ADMIN_PASS:-admin123}"

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '   \033[31m✗ %s\033[0m\n' "$*"; }

alert() { # <alertId> <runId> <receiverId> <type>
  # 服务间调用走容器网络，绕过网关鉴权（与 workflow -> notification 的实际链路一致）
  docker exec dk-notification curl -s -m 15 -X POST "http://127.0.0.1:8090/internal/notification/flink-alert-event" \
    -H "X-Internal-Notification-Token: $ALERT_TOKEN" \
    -H 'Content-Type: application/json' \
    -d "{\"alertId\":\"$1\",\"runId\":\"$2\",\"receiverId\":\"$3\",\"type\":\"$4\"}"
}
code_of() { printf '%s' "$1" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("code"))' 2>/dev/null; }

echo "== Flink 告警 -> 站内通知接入 =="

AID="alert-$(date +%s)"; RID="run-$(date +%s)"
RESP="$(alert "$AID" "$RID" "$RECEIVER_ID" PRESSURE_OPEN)"
[ "$(code_of "$RESP")" = "0" ] && ok "告警事件被通知服务接受（PRESSURE_OPEN）" || bad "事件接收失败: $RESP"

TOKEN=$(curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
  -d "{\"username\":\"$ADMIN_USER\",\"password\":\"$ADMIN_PASS\"}" \
  | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null)
[ -n "$TOKEN" ] || { echo "登录失败" >&2; exit 1; }
INBOX=$(curl -s -m 15 "$BASE/api/notify/inbox?current=1&size=20" -H "Authorization: Bearer $TOKEN")
printf '%s' "$INBOX" | grep -q "反压" && ok "提交人收件箱收到反压告警" || bad "未找到反压告警: $INBOX"

RECOVERED="$(alert "${AID}-r" "$RID" "$RECEIVER_ID" PRESSURE_CLEAR)"
[ "$(code_of "$RECOVERED")" = "0" ] && ok "恢复事件同样送达" || bad "恢复事件失败: $RECOVERED"

INVALID="$(alert "bad id!" "$RID" "$RECEIVER_ID" PRESSURE_OPEN)"
C="$(code_of "$INVALID")"
[ "$C" != "0" ] && ok "非法事件被拒（code=${C}）" || bad "非法事件未被拒绝: $INVALID"

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
