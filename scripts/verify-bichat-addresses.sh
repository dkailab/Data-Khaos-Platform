#!/usr/bin/env bash
# BIChat 自定义前缀 / 域名地址验收（BICHAT-02）
#
# 前置：主栈 + --profile edge（EDGE_DOMAIN/EDGE_CHAT_PREFIX 可覆盖）
#   docker compose -f docker/docker-compose.yml --profile edge up -d edge
#
# 验证：
#   1. 默认内部地址仍可用（网关 /api/chat）
#   2. 边缘对外前缀可用（/ask -> /api/chat 改写）
#   3. 注册自定义域名后，用新地址访问可用
set -uo pipefail

BASE="${DK_GATEWAY:-http://localhost:8099}"
EDGE_PORT="${EDGE_PORT:-8097}"
EDGE_PREFIX="${EDGE_CHAT_PREFIX:-ask}"
EDGE_DOMAIN="${EDGE_DOMAIN:-chat.data-khaos.local}"
ADMIN_USER="${ADMIN_USER:-admin}"
ADMIN_PASS="${ADMIN_PASS:-password}"

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '   \033[31m✗\033[0m %s\n' "$*"; }

echo "== BIChat 地址验收 =="
TOKEN=$(curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
  -d "{\"username\":\"$ADMIN_USER\",\"password\":\"$ADMIN_PASS\"}" \
  | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null)
[ -n "$TOKEN" ] || { echo "登录失败" >&2; exit 1; }

body_has_code0() { printf '%s' "$1" | grep -q '"code":0'; }

echo "-- 1. 默认内部地址 --"
RESP=$(curl -s -m 10 "$BASE/api/chat/queries" -H "Authorization: Bearer $TOKEN")
body_has_code0 "$RESP" && ok "网关 $BASE/api/chat/queries 可用" || bad "默认地址不可用: $RESP"

echo "-- 2. 边缘自定义前缀 --"
RESP=$(curl -s -m 10 "http://localhost:$EDGE_PORT/$EDGE_PREFIX/queries" -H "Authorization: Bearer $TOKEN")
body_has_code0 "$RESP" && ok "边缘前缀 /$EDGE_PREFIX 改写成功" || bad "边缘前缀不可用: $RESP"
RESP=$(curl -s -m 15 -X POST "http://localhost:$EDGE_PORT/$EDGE_PREFIX/query" -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d '{"question":"2026年11月18日订单成交额是多少"}')
S=$(printf '%s' "$RESP" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("status",""))' 2>/dev/null)
[ "$S" = "OK" ] && ok "边缘前缀下问数 OK" || bad "边缘前缀问数状态: $S"

echo "-- 3. 自定义域名 --"
RESP=$(curl -s -m 10 --resolve "$EDGE_DOMAIN:$EDGE_PORT:127.0.0.1" \
  "http://$EDGE_DOMAIN:$EDGE_PORT/$EDGE_PREFIX/queries" -H "Authorization: Bearer $TOKEN")
body_has_code0 "$RESP" && ok "新地址 http://$EDGE_DOMAIN:$EDGE_PORT/$EDGE_PREFIX 可用" || bad "自定义域名地址不可用: $RESP"

echo
echo "检查项 $((PASS + FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
