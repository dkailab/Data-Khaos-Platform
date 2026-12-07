#!/usr/bin/env bash
# 影响分析验收：资产 -> 下游表 / 指标 / 问数口径 / 看板；跨项目不可见
#
# 用法：
#   scripts/verify-impact-analysis.sh
set -uo pipefail

BASE="${DK_GATEWAY:-http://localhost:8099}"
ADMIN_USER="${ADMIN_USER:-admin}"
ADMIN_PASS="${ADMIN_PASS:-password}"
WANGWU_USER="${WANGWU_USER:-wangwu}"
WANGWU_PASS="${WANGWU_PASS:-$ADMIN_PASS}"

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '   \033[31m✗ %s\033[0m\n' "$*"; }

tok() {
  curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
    -d "{\"username\":\"$1\",\"password\":\"$2\"}" \
    | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null
}
field() { printf '%s' "$1" | python3 -c "import sys,json;d=json.load(sys.stdin);x=d.get('data') or {};print($2)" 2>/dev/null; }

T="$(tok "$ADMIN_USER" "$ADMIN_PASS")"
[ -n "$T" ] || { echo "管理员登录失败" >&2; exit 1; }

echo "== 影响分析验收 =="

ADS=$(curl -s -m 15 "$BASE/api/meta/impact/mt_pr2_ads_region_gmv" -H "Authorization: Bearer $T")
[ "$(field "$ADS" 'x.get("asset",{}).get("tableName")')" = "pr2_ads_region_gmv" ] && ok "资产解析正确" || bad "资产解析失败: $ADS"
[ "$(field "$ADS" '[m.get("metricCode") for m in (x.get("metrics") or [])]' | tr -d "'[] ")" = "region_gmv" ] \
  && ok "命中指标 region_gmv" || bad "未命中指标: $(field "$ADS" 'x.get("metrics")')"
[ "$(field "$ADS" '[c.get("id") for c in (x.get("chatQueries") or [])]' | tr -d "'[] ")" = "cq_pr2_region_gmv" ] \
  && ok "命中问数登记 cq_pr2_region_gmv" || bad "未命中问数登记"
[ "$(field "$ADS" '[d.get("dashboardId") for d in (x.get("dashboards") or [])]' | tr -d "'[] ")" = "dash_pr2_region_gmv" ] \
  && ok "命中看板 dash_pr2_region_gmv" || bad "未命中看板"

DWS=$(curl -s -m 15 "$BASE/api/meta/impact/mt_pr2_dws_region_daily" -H "Authorization: Bearer $T")
[ "$(field "$DWS" '[t.get("tableName") for t in (x.get("downstreamTables") or [])]' | tr -d "'[] ")" = "pr2_ads_region_gmv" ] \
  && ok "上游表可见下游 pr2_ads_region_gmv" || bad "下游血缘缺失: $(field "$DWS" 'x.get("downstreamTables")')"

WT="$(tok "$WANGWU_USER" "$WANGWU_PASS")"
if [ -n "$WT" ]; then
  DENIED=$(curl -s -m 15 "$BASE/api/meta/impact/mt_pr2_ads_region_gmv" -H "Authorization: Bearer $WT")
  CODE=$(printf '%s' "$DENIED" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("code"))' 2>/dev/null)
  [ "$CODE" = "404" ] && ok "无权限账号得到 NOT_FOUND（跨项目隔离）" || bad "越权访问结果: $DENIED"
else
  bad "受限账号登录失败"
fi

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
