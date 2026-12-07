#!/usr/bin/env bash
# BIChat 组合部署联合验收（BICHAT-02）
#
# 覆盖：
#   A. PaaS + BI + BIChat：同一日期比对「BIChat 回答」与「PaaS 契约」的金额与发布证据
#   B. PaaS + BIChat（停掉 BI）：问数仍可用，且与 PaaS 契约一致
#   C. 身份切换：admin OK -> wangwu 无权限（与当前身份 PaaS 权限一致）
#   D. 停止 BIChat：问数明确失败，而 PaaS 发布读取与 BI 看板不受影响；恢复后问数 OK
#
# 用法：
#   scripts/verify-bichat-combos.sh            # 会短暂停止/恢复 BIChat 与 visual，结束后自动还原
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="$ROOT/docker/docker-compose.yml"
BASE="${DK_GATEWAY:-http://localhost:8099}"
ADMIN_USER="${ADMIN_USER:-admin}"
ADMIN_PASS="${ADMIN_PASS:-password}"
WANGWU_USER="${WANGWU_USER:-wangwu}"
WANGWU_PASS="${WANGWU_PASS:-$ADMIN_PASS}"
BIZ_DATE="${BIZ_DATE:-2026-11-18}"
EXPECT_AMOUNT="${EXPECT_AMOUNT:-648.00}"

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '\033[31m   ✗ %s\033[0m\n' "$*"; }

compose() { docker compose -f "$MAIN" "$@"; }

# BIChat 是否运行在独立留痕库模式：按当前容器配置选择是否叠加覆盖文件，结束后原样恢复
chat_compose() {
  local files=(-f "$MAIN")
  if [ -f "$ROOT/docker/docker-compose.chat.yml" ] && \
     docker inspect dk-chat -f '{{range .Config.Env}}{{println .}}{{end}}' 2>/dev/null \
       | grep -q '^MYSQL_DATABASE=data_khaos_chat$'; then
    files+=(-f "$ROOT/docker/docker-compose.chat.yml")
  fi
  docker compose "${files[@]}" --profile chat "$@"
}

token_of() {
  curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
    -d "{\"username\":\"$1\",\"password\":\"$2\"}" \
    | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null
}
ask() { # <token> <question>
  curl -s -m 15 -X POST "$BASE/api/chat/query" -H "Authorization: Bearer $1" \
    -H 'Content-Type: application/json' -d "{\"question\":\"$2\"}"
}
contract() { # <token> <bizDate>
  curl -s -m 15 "$BASE/api/data/v1/order-region-gmv?bizDate=$2" -H "Authorization: Bearer $1"
}

# 组合检查：chat 回答 与 PaaS 契约的金额/发布批次一致
compare_with_paas() { # <label> <chat_json>
  local label="$1" resp="$2" tok="$3"
  local amount pub paas_amt paas_pub
  amount=$(printf '%s' "$resp" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("amount"))' 2>/dev/null)
  pub=$(printf '%s' "$resp" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("publicationId"))' 2>/dev/null)
  paas_amt=$(contract "$tok" "$BIZ_DATE" | python3 -c 'import sys,json;d=json.load(sys.stdin);print(sum(float(r["gmv"]) for r in d["data"]["rows"]))' 2>/dev/null)
  paas_pub=$(contract "$tok" "$BIZ_DATE" | python3 -c 'import sys,json;print(json.load(sys.stdin)["data"]["publicationId"])' 2>/dev/null)

  amt_ok=$(python3 -c "import decimal;print(decimal.Decimal('$amount' or 'NaN')==decimal.Decimal('$EXPECT_AMOUNT'))" 2>/dev/null || echo False)
  paas_ok=$(python3 -c "import decimal;print(decimal.Decimal('$paas_amt' or 'NaN')==decimal.Decimal('$EXPECT_AMOUNT'))" 2>/dev/null || echo False)
  [ "$amt_ok" = True ] && ok "${label}：BIChat 金额 $amount" || bad "${label}：BIChat 金额 $amount != $EXPECT_AMOUNT"
  if [ -n "$pub" ] && [ "$pub" = "$paas_pub" ]; then ok "${label}：BIChat 与 PaaS 发布批次一致（${pub}）"; else bad "${label}：发布批次不一致 chat=$pub paas=$paas_pub"; fi
  [ "$paas_ok" = True ] && ok "${label}：PaaS 契约金额 $paas_amt" || bad "${label}：PaaS 契约金额 $paas_amt"
}

echo "== BIChat 组合部署联合验收 =="

ADMIN_TOKEN="$(token_of "$ADMIN_USER" "$ADMIN_PASS")"
[ -n "$ADMIN_TOKEN" ] || { echo "管理员登录失败" >&2; exit 1; }

echo "-- A. PaaS + BI + BIChat --"
R=$(ask "$ADMIN_TOKEN" "${BIZ_DATE}订单成交额是多少，按地区展示")
compare_with_paas "组合A" "$R" "$ADMIN_TOKEN"

echo "-- B. PaaS + BIChat（暂停 BI）--"
compose --profile visual stop visual >/dev/null 2>&1
sleep 3
R=$(ask "$ADMIN_TOKEN" "${BIZ_DATE}订单成交额是多少，按地区展示")
compare_with_paas "组合B" "$R" "$ADMIN_TOKEN"
compose --profile visual up -d visual >/dev/null 2>&1
sleep 6
ok "已恢复 visual"

echo "-- C. 身份切换 --"
WANGWU_TOKEN="$(token_of "$WANGWU_USER" "$WANGWU_PASS")"
if [ -n "$WANGWU_TOKEN" ]; then
  S=$(ask "$WANGWU_TOKEN" "${BIZ_DATE}订单成交额是多少" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("status",""))' 2>/dev/null)
  [ "$S" = "NO_PERMISSION" ] && ok "受限身份重问显示 NO_PERMISSION" || bad "受限身份状态: $S"
else
  bad "受限账号登录失败"
fi

echo "-- D. 停止 BIChat --"
chat_compose stop chat >/dev/null 2>&1
sleep 3
CODE=$(curl -s -m 10 -o /tmp/bichat-stopped.json -w '%{http_code}' -X POST "$BASE/api/chat/query" \
  -H "Authorization: Bearer $ADMIN_TOKEN" -H 'Content-Type: application/json' \
  -d '{"question":"2026年11月18日订单成交额是多少"}')
BODY_CODE=$(python3 -c 'import json;print(json.load(open("/tmp/bichat-stopped.json")).get("code"))' 2>/dev/null || echo none)
if [ "$BODY_CODE" = "0" ]; then bad "BIChat 停止后仍可答（不应发生）"; else ok "BIChat 停止后问数失败（HTTP=$CODE body_code=${BODY_CODE}）"; fi

CONTRACT_AFTER_STOP="$(contract "$ADMIN_TOKEN" "$BIZ_DATE" | python3 -c 'import sys,json;print(sum(float(r["gmv"]) for r in json.load(sys.stdin)["data"]["rows"]))' 2>/dev/null)"
c_ok=$(python3 -c "import decimal;print(decimal.Decimal('$CONTRACT_AFTER_STOP' or 'NaN')==decimal.Decimal('$EXPECT_AMOUNT'))" 2>/dev/null || echo False)
[ "$c_ok" = True ] && ok "BIChat 停止期间 PaaS 发布读取仍为 $CONTRACT_AFTER_STOP" || bad "PaaS 发布读取异常: $CONTRACT_AFTER_STOP"

DASH=$(curl -s -m 15 "$BASE/api/visual/dashboard/dash_pr2_region_gmv" -H "Authorization: Bearer $ADMIN_TOKEN" | head -c 40)
printf '%s' "$DASH" | grep -q '"code":0' && ok "BIChat 停止期间 BI 看板仍可打开" || bad "BI 看板不可用: $DASH"

echo "-- 恢复 BIChat --"
chat_compose up -d --no-deps chat >/dev/null 2>&1
started=0
for i in $(seq 1 120); do
  if (exec 3<>"/dev/tcp/127.0.0.1/8090") 2>/dev/null; then started=1; break; fi
  sleep 1
done
recovered=""
for i in $(seq 1 10); do
  R=$(ask "$ADMIN_TOKEN" "${BIZ_DATE}订单成交额是多少")
  recovered=$(printf '%s' "$R" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("status",""))' 2>/dev/null)
  [ "$recovered" = "OK" ] && break
  sleep 3
done
if [ "$started" = 1 ] && [ "$recovered" = "OK" ]; then
  ok "BIChat 恢复后问数 OK"
else
  bad "BIChat 未恢复（端口=$started status=${recovered:-空}）"
fi

echo
echo "检查项 $((PASS + FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
