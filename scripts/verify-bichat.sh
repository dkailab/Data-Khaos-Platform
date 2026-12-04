#!/usr/bin/env bash
# BIChat 只读问数固定问答回归（BICHAT-01）
#
# 用法：
#   scripts/verify-bichat.sh                # 经网关验收固定问答用例
#
# 环境变量：
#   DK_GATEWAY   默认 http://localhost:8099
#   ADMIN_USER / ADMIN_PASS  管理员账号，默认 admin / password
#   WANGWU_USER / WANGWU_PASS 受限账号，默认 wangwu / password
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE="${DK_GATEWAY:-http://localhost:8099}"
ADMIN_USER="${ADMIN_USER:-admin}"
ADMIN_PASS="${ADMIN_PASS:-password}"
WANGWU_USER="${WANGWU_USER:-wangwu}"
WANGWU_PASS="${WANGWU_PASS:-$ADMIN_PASS}"

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '   \033[31m✗\033[0m %s\n' "$*"; }

login() {
  curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
    -d "{\"username\":\"$1\",\"password\":\"$2\"}"
}

token_of() { printf '%s' "$1" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null; }

ask() { # <token> <question>
  curl -s -m 15 -X POST "$BASE/api/chat/query" -H "Authorization: Bearer $1" \
    -H 'Content-Type: application/json' -d "{\"question\":\"$2\"}"
}

field() { # <json> <python-expr，可用 d（整包）与 x（data 对象）>
  printf '%s' "$1" | python3 -c "import sys,json,decimal;d=json.load(sys.stdin,parse_float=decimal.Decimal);x=d.get('data') or {};print($2)" 2>/dev/null
}

echo "== BIChat 只读问数回归 =="
echo "   网关: $BASE"

ADMIN_TOKEN="$(token_of "$(login "$ADMIN_USER" "$ADMIN_PASS")")"
[ -n "$ADMIN_TOKEN" ] || { echo "管理员登录失败" >&2; exit 1; }
ok "管理员登录成功"

echo "-- 已登记口径 --"
QUERIES=$(curl -s -m 10 "$BASE/api/chat/queries" -H "Authorization: Bearer $ADMIN_TOKEN")
[ "$(field "$QUERIES" 'd.get("code")')" = "0" ] && ok "问数登记表可读" || bad "问数登记表不可读: $QUERIES"
[ "$(field "$QUERIES" 'len(x)')" -ge 1 ] && ok "至少登记一个口径" || bad "问数登记表为空"

echo "-- 固定问答用例 --"
R18=$(ask "$ADMIN_TOKEN" "2026年11月18日订单成交额是多少，按地区展示")
[ "$(field "$R18" 'x.get("status")')" = "OK" ] && ok "18日回答 status=OK" || bad "18日 status: $(field "$R18" 'x.get("status")')"
AMT18=$(field "$R18" 'x.get("amount")')
[ "$AMT18" = "648.00" ] && ok "18日金额 648.00" || bad "18日金额: $AMT18"
[ -n "$(field "$R18" 'x.get("publicationId")')" ] && ok "18日带发布批次" || bad "18日缺少发布批次"
[ "$(field "$R18" 'x.get("complete")')" = "True" ] && ok "18日结果完整" || bad "18日结果被截断"
field "$R18" 'any(r.get("region")=="华南" and str(r.get("amount"))=="410.00" for r in (x.get("rows") or []))' | grep -q True \
  && ok "18日地区明细含华南 410.00" || bad "18日地区明细不匹配"
field "$R18" 'x.get("evidenceUrl")' | grep -q "bizDate=2026-11-18" \
  && ok "18日证据链接带业务日" || bad "18日证据链接缺失业务日"

R17=$(ask "$ADMIN_TOKEN" "2026年11月17日订单成交额是多少")
[ "$(field "$R17" 'x.get("status")')" = "OK" ] && ok "17日回答 status=OK" || bad "17日 status: $(field "$R17" 'x.get("status")')"
[ "$(field "$R17" 'x.get("amount")')" = "359.50" ] && ok "17日金额 359.50" || bad "17日金额: $(field "$R17" 'x.get("amount")')"

echo "-- 歧义与失败状态 --"
[ "$(field "$(ask "$ADMIN_TOKEN" '订单成交额是多少？')" 'x.get("status")')" = "CLARIFY" ] \
  && ok "缺日期追问" || bad "缺日期未追问"
[ "$(field "$(ask "$ADMIN_TOKEN" '对比 2026-11-17 和 2026-11-18 的订单成交额')" 'x.get("status")')" = "CLARIFY" ] \
  && ok "多日期追问" || bad "多日期未追问"
[ "$(field "$(ask "$ADMIN_TOKEN" '11月18日的订单成交额')" 'x.get("status")')" = "CLARIFY" ] \
  && ok "缺年份追问" || bad "缺年份未追问"
[ "$(field "$(ask "$ADMIN_TOKEN" '2026年11月18日订单成交额，按类别看')" 'x.get("status")')" = "CLARIFY" ] \
  && ok "未开放维度追问" || bad "未开放维度未追问"
[ "$(field "$(ask "$ADMIN_TOKEN" '2026年11月18日订单量是多少')" 'x.get("status")')" = "CLARIFY" ] \
  && ok "未识别指标追问" || bad "未识别指标未追问"
[ "$(field "$(ask "$ADMIN_TOKEN" '2026-11-20的订单成交额')" 'x.get("status")')" = "NO_DATA" ] \
  && ok "未产出显示 NO_DATA" || bad "未产出状态: $(field "$(ask "$ADMIN_TOKEN" '2026-11-20的订单成交额')" 'x.get("status")')"

WANGWU_TOKEN="$(token_of "$(login "$WANGWU_USER" "$WANGWU_PASS")")"
if [ -n "$WANGWU_TOKEN" ]; then
  [ "$(field "$(ask "$WANGWU_TOKEN" '2026年11月18日订单成交额是多少')" 'x.get("status")')" = "NO_PERMISSION" ] \
    && ok "受限账号显示 NO_PERMISSION" || bad "受限账号状态不是 NO_PERMISSION"
else
  bad "受限账号 $WANGWU_USER 登录失败"
fi

echo "-- 问数留痕 --"
RECORDS=$(curl -s -m 10 "$BASE/api/chat/records?current=1&size=20" -H "Authorization: Bearer $ADMIN_TOKEN")
TOTAL=$(field "$RECORDS" '(d.get("data") or {}).get("total")')
[ "${TOTAL:-0}" -ge 8 ] && ok "留痕可查（total=${TOTAL}）" || bad "留痕不足: $TOTAL"

echo
echo "检查项 $((PASS + FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
