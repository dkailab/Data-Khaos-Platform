#!/usr/bin/env bash
# OPS-01 告警闭环演练：真实故障 -> 站内告警（含定位与恢复入口）-> 恢复通知 -> 收件箱核对
#
# 用法：
#   scripts/verify-ops-alerts.sh
#
# 说明：会短暂停止/恢复 dk-query；告警通过通知服务真实发送（模板 SITE_NOTIFY）。
set -uo pipefail

BASE="${DK_GATEWAY:-http://localhost:8099}"
ADMIN_USER="${ADMIN_USER:-admin}"
ADMIN_PASS="${ADMIN_PASS:-password}"
RECEIVER_ID="${ALERT_RECEIVER_ID:-1}"      # sys_user.admin 的 ID
PROJECT="${ALERT_PROJECT:-pg_001}"
BIZ_DATE="${BIZ_DATE:-2026-11-18}"

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '   \033[31m✗ %s\033[0m\n' "$*"; }

TOKEN=$(curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
  -d "{\"username\":\"$ADMIN_USER\",\"password\":\"$ADMIN_PASS\"}" \
  | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null)
[ -n "$TOKEN" ] || { echo "登录失败" >&2; exit 1; }

send_alert() { # <title> <content>
  curl -s -m 15 -X POST "$BASE/api/notify/send" -H "Authorization: Bearer $TOKEN" \
    -H 'Content-Type: application/json' \
    -d "$(python3 -c '
import json,sys
print(json.dumps({
  "templateCode":"SITE_NOTIFY",
  "receiverId":sys.argv[1],
  "receiverType":"USER",
  "channel":"SITE",
  "vars":{"title":sys.argv[2],"content":sys.argv[3]}
},ensure_ascii=False))
' "$RECEIVER_ID" "$1" "$2")"
}

echo "== OPS-01 告警闭环 =="
echo "   接收人: ${RECEIVER_ID}（${ADMIN_USER}） 模板: SITE_NOTIFY"

echo "-- 1. 基线证据 --"
BASELINE=$(curl -s -m 15 -X POST "$BASE/api/chat/query" -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d "{\"question\":\"${BIZ_DATE}订单成交额是多少\"}")
REQ_ID=$(printf '%s' "$BASELINE" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("requestId",""))')
PUB=$(printf '%s' "$BASELINE" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("publicationId",""))')
AMOUNT=$(printf '%s' "$BASELINE" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("amount",""))')
echo "   requestId=$REQ_ID amount=$AMOUNT pub=${PUB:0:10}..."

echo "-- 2. 注入故障（停 dk-query）--"
docker stop dk-query >/dev/null 2>&1
sleep 3
FAIL_BODY=$(curl -s -m 60 -X POST "$BASE/api/chat/query" -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d "{\"question\":\"${BIZ_DATE}订单成交额是多少\"}")
FSTATUS=$(printf '%s' "$FAIL_BODY" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("status",""))' 2>/dev/null)
[ "$FSTATUS" = "UPSTREAM_ERROR" ] && ok "故障探测：UPSTREAM_ERROR" || bad "故障探测异常：$FSTATUS"

CONTENT="[OPS-01 故障]\n项目: ${PROJECT}\n影响分区: ${BIZ_DATE}\n指标: region_gmv\nPaaS 版本: 1.0.0\n基线 requestId: ${REQ_ID}\n基线发布批次: ${PUB}\n故障服务: dk-query（PaaS 契约 /api/data/v1/order-region-gmv）\n现象: BIChat 返回 UPSTREAM_ERROR\n恢复入口: docker compose -f docker/docker-compose.yml up -d query"
R1=$(send_alert "【故障】${BIZ_DATE} 问数上游 dk-query 不可用" "$CONTENT")
printf '%s' "$R1" | grep -q '"code":0' && ok "故障告警已提交（含定位与恢复入口）" || bad "故障告警发送失败: $R1"

echo "-- 3. 恢复 --"
docker start dk-query >/dev/null 2>&1
for i in $(seq 1 90); do
  R=$(curl -s -m 10 -X POST "$BASE/api/chat/query" -H "Authorization: Bearer $TOKEN" \
    -H 'Content-Type: application/json' -d "{\"question\":\"${BIZ_DATE}订单成交额是多少\"}")
  S=$(printf '%s' "$R" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("status",""))' 2>/dev/null)
  [ "$S" = "OK" ] && break
  sleep 2
done
[ "$S" = "OK" ] && ok "服务恢复，问数 OK（金额 ${AMOUNT}）" || bad "服务恢复失败"

R2=$(send_alert "【恢复】${BIZ_DATE} 问数上游已恢复" "dk-query 已恢复，BIChat 重新返回 OK；基线 requestId=$REQ_ID")
printf '%s' "$R2" | grep -q '"code":0' && ok "恢复通知已提交" || bad "恢复通知发送失败: $R2"

echo "-- 4. 收件箱核对 --"
INBOX=$(curl -s -m 10 "$BASE/api/notify/inbox?current=1&size=20" -H "Authorization: Bearer $TOKEN")
HIT=$(printf '%s' "$INBOX" | python3 -c "
import sys,json
d=json.load(sys.stdin); rows=(d.get('data') or {}).get('records') or []
hits=[r for r in rows if 'dk-query' in (r.get('content') or '') or 'dk-query' in (r.get('title') or '')]
print(len(hits))
" 2>/dev/null)
[ "${HIT:-0}" -ge 1 ] && ok "收件箱可见故障/恢复通知（命中 $HIT 条）" || bad "收件箱未找到告警: $INBOX"
REC=$(curl -s -m 10 "$BASE/api/notify/record/page?current=1&size=10&status=1" -H "Authorization: Bearer $TOKEN")
printf '%s' "$REC" | grep -q '"total"' && ok "推送记录可审计（status=1）" || bad "推送记录查询失败"

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
