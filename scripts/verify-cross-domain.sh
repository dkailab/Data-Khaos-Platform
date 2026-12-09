#!/usr/bin/env bash
# 跨域治理验收：分区注册、命名差异、粒度差异、未发布口径、两项目共享与申请来源
#
# 前置：bash scripts/gov-up.sh（dk-gov 已启动）
set -uo pipefail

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

get() { curl -s -m 15 "$BASE$1" -H "Authorization: Bearer $TOKEN"; }
py() { printf '%s' "$1" | python3 -c "import sys,json;d=json.load(sys.stdin);x=d.get('data') or [];print($2)" 2>/dev/null; }

echo "== 跨域治理验收 =="

ZONES="$(get /api/gov/zones)"
[ "$(py "$ZONES" 'len(x)')" = "3" ] && ok "三个分区（CORE/SECRET/DEV）" || bad "分区列表: $ZONES"

CORE="$(get '/api/gov/zones/CORE/metrics')"
SECRET="$(get '/api/gov/zones/SECRET/metrics')"
DEV="$(get '/api/gov/zones/DEV/metrics')"
DEV_DRAFT="$(get '/api/gov/zones/DEV/metrics?includeDraft=true')"

[ "$(py "$CORE" 'len(x)')" = "2" ] && ok "核心区为已发布口径（region/city）" || bad "CORE: $CORE"
[ "$(py "$SECRET" '[m["metricName"] for m in x if m["metricCode"]=="region_gmv"]' | tr -d "'[] ")" = "订单成交额（密级）" ] \
  && ok "同编码在密级区使用独立名称（命名冲突受控）" || bad "SECRET: $SECRET"
[ "$(py "$DEV" 'len(x)')" = "0" ] && [ "$(py "$DEV_DRAFT" 'len(x)')" = "1" ] \
  && ok "开发区默认隐藏未发布口径，includeDraft 才可见" || bad "DEV 草稿过滤异常"

CORE_NAME="$(py "$CORE" '[m["metricName"] for m in x if m["metricCode"]=="region_gmv"]' | tr -d "'[] ")"
SECRET_NAME="$(py "$SECRET" '[m["metricName"] for m in x if m["metricCode"]=="region_gmv"]' | tr -d "'[] ")"
[ -n "$CORE_NAME" ] && [ "$CORE_NAME" != "$SECRET_NAME" ] && ok "命名差异可核对（$CORE_NAME / ${SECRET_NAME}）" || bad "命名无差异"

RES_REGION="$(get '/api/gov/metrics/resolve?code=region_gmv')"
RES_CITY="$(get '/api/gov/metrics/resolve?code=city_gmv')"
[ "$(py "$RES_REGION" 'x.get("sourceZone")')" = "CORE" ] && ok "默认解析取核心已发布口径" || bad "region 解析: $RES_REGION"
printf '%s' "$RES_CITY" | grep -q "按城市汇总" && ok "不同粒度口径独立定义（城市 vs 地区）" || bad "city 解析: $RES_CITY"

RES_SECRET="$(get '/api/gov/metrics/resolve?code=region_gmv&zone=SECRET')"
[ "$(py "$RES_SECRET" 'x.get("usable")')" = "False" ] && ok "密级口径默认不可直接使用（需审批）" || bad "SECRET 解析: $RES_SECRET"

RES_DEV="$(get '/api/gov/metrics/resolve?code=region_gmv&zone=DEV')"
[ "$(py "$RES_DEV" 'x.get("status")')" = "DRAFT" ] && [ "$(py "$RES_DEV" 'x.get("usable")')" = "False" ] \
  && ok "开发区未发布口径被显式拦截" || bad "DEV 解析: $RES_DEV"

RES_PG1="$(get '/api/gov/metrics/resolve?code=region_gmv&projectId=pg_001')"
[ "$(py "$RES_PG1" 'bool(x.get("access"))')" = "True" ] && [ -n "$(py "$RES_PG1" 'x.get("access",{}).get("applyId")')" ] \
  && ok "两个开发项目之一（pg_001）有共享授权且带申请单号" || bad "pg_001 解析: $RES_PG1"

RES_PG3="$(get '/api/gov/metrics/resolve?code=region_gmv&projectId=pg_003')"
printf '%s' "$RES_PG3" | grep -q "申请" && ok "无授权项目（pg_003）得到明确申请指引" || bad "pg_003 解析: $RES_PG3"

SRC="$(get '/api/gov/access/sources?metricCode=region_gmv')"
printf '%s' "$SRC" | grep -q "WAREHOUSE_API" && ok "共享池可回查申请来源（app_apply）" || bad "来源查询: $SRC"

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
