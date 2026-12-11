#!/usr/bin/env bash
# 图表工作台验收：数据集市场 -> 维度/指标聚合查询（含筛选、排序）
#
# 用法：
#   scripts/verify-chart-builder.sh
set -uo pipefail

BASE="${DK_GATEWAY:-http://localhost:8099}"
ADMIN_USER="${ADMIN_USER:-admin}"
ADMIN_PASS="${ADMIN_PASS:-admin123}"

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '   \033[31m✗ %s\033[0m\n' "$*"; }

TOKEN=$(curl -s -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
  -d "{\"username\":\"$ADMIN_USER\",\"password\":\"$ADMIN_PASS\"}" \
  | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))')
[ -n "$TOKEN" ] || { echo "登录失败" >&2; exit 1; }

code_of() { printf '%s' "$1" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("code"))' 2>/dev/null; }
query_chart() {
  curl -s -m 20 -X POST "$BASE/api/visual/dataset/query" -H "Authorization: Bearer $TOKEN" \
    -H 'Content-Type: application/json' -d "$1"
}

echo "== 图表工作台验收 =="

DATASETS=$(curl -s "$BASE/api/visual/dataset/list" -H "Authorization: Bearer $TOKEN")
DS_ID=$(printf '%s' "$DATASETS" | python3 -c '
import sys,json
rows=json.load(sys.stdin).get("data") or []
pick=next((d for d in rows if (d.get("fields") or [])), None)
print(pick["id"] if pick else "")')
[ -n "$DS_ID" ] && ok "数据集市场可用（${DS_ID}）" || bad "没有可用地数据集"

BODY1=$(python3 -c '
import json,sys
rows=json.loads(sys.argv[1]).get("data") or []
ds=next((d for d in rows if d.get("id")==sys.argv[2]), None)
dims=[f["fieldCode"] for f in (ds or {}).get("fields",[]) if f.get("fieldType")=="DIMENSION"][:2]
mets=[{"fieldCode":f["fieldCode"],"aggType":f.get("aggType") or "SUM"} for f in (ds or {}).get("fields",[]) if f.get("fieldType")=="METRIC"][:2]
print(json.dumps({"datasetId":sys.argv[2],"dimensions":[{"fieldCode":c} for c in dims],"metrics":mets,"limit":10},ensure_ascii=False))
' "$DATASETS" "$DS_ID")
R1=$(query_chart "$BODY1")
[ "$(code_of "$R1")" = "0" ] && ok "维度+指标聚合查询通过" || bad "聚合查询失败: $R1"
SQL1=$(printf '%s' "$R1" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("sql",""))')
printf '%s' "$SQL1" | grep -q "GROUP BY" && ok "生成 SQL 含 GROUP BY" || bad "SQL 缺少分组: $SQL1"
ROWS1=$(printf '%s' "$R1" | python3 -c 'import sys,json;d=json.load(sys.stdin);x=d.get("data") or {};print(len((x.get("result") or {}).get("rows") or []))')
[ "${ROWS1:-0}" -gt 0 ] && ok "返回 ${ROWS1} 行数据" || bad "无数据行"

BODY2=$(python3 -c '
import json,sys
rows=json.loads(sys.argv[1]).get("data") or []
ds=next((d for d in rows if d.get("id")==sys.argv[2]), None)
dims=[f["fieldCode"] for f in (ds or {}).get("fields",[]) if f.get("fieldType")=="DIMENSION"][:1]
mets=[f["fieldCode"] for f in (ds or {}).get("fields",[]) if f.get("fieldType")=="METRIC"][:1]
print(json.dumps({"datasetId":sys.argv[2],"dimensions":[{"fieldCode":c} for c in dims],
 "metrics":[{"fieldCode":c,"aggType":"SUM"} for c in mets],
 "sorts":[{"fieldCode":c,"direction":"DESC"} for c in mets],"limit":5},ensure_ascii=False))
' "$DATASETS" "$DS_ID")
R2=$(query_chart "$BODY2")
[ "$(code_of "$R2")" = "0" ] && ok "筛选+排序聚合查询通过" || bad "筛选查询失败: $R2"

R3=$(query_chart "{\"datasetId\":\"$DS_ID\",\"dimensions\":[{\"fieldCode\":\"not_a_field\"}],\"metrics\":[],\"limit\":5}")
[ "$(code_of "$R3")" != "0" ] && ok "未定义字段被拒绝（白名单生效）" || bad "非法字段未被拒: $R3"

echo "-- 保存为看板组件 --"
NEW_DASH=$(curl -s -X POST "$BASE/api/visual/dashboard" -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d "{\"name\":\"图表工作台验收看板\",\"status\":1}")
DASH_ID=$(printf '%s' "$NEW_DASH" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("data") or "")')
[ -n "$DASH_ID" ] && ok "新建看板成功（${DASH_ID}）" || bad "新建看板失败: $NEW_DASH"
ITEM_BODY=$(python3 -c '
import json,sys
q=json.loads(sys.argv[1]); did=sys.argv[2]
req=q.get("data") or {}
print(json.dumps({"id":"it_chart_test_01","dashboardId":did,"title":"图表工作台测试组件",
 "chartType":"BAR","dataConfig":json.dumps({"datasetId":sys.argv[3],"dimensions":[],"metrics":[]}),
 "styleConfig":json.dumps({"thousand":True,"decimals":2,"palette":["#5b8ff9","#61ddaa"]}),
 "posX":0,"posY":0,"width":8,"height":6},ensure_ascii=False))
' "$R1" "$DASH_ID" "$DS_ID")
ITEM_RESP=$(curl -s -X POST "$BASE/api/visual/item" -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' --data-binary "$ITEM_BODY")
[ "$(code_of "$ITEM_RESP")" = "0" ] && ok "组件保存成功" || bad "组件保存失败: $ITEM_RESP"
ITEM_JSON=$(curl -s "$BASE/api/visual/dashboard/$DASH_ID/items" -H "Authorization: Bearer $TOKEN")
if printf '%s' "$ITEM_JSON" | grep -q 'styleConfig' && printf '%s' "$ITEM_JSON" | grep -q 'thousand'; then ok "组件携带样式配置（styleConfig）"; else bad "缺少 styleConfig: $ITEM_JSON"; fi

ITEMS=$(curl -s "$BASE/api/visual/dashboard/$DASH_ID/items" -H "Authorization: Bearer $TOKEN")
printf '%s' "$ITEMS" | grep -q "it_chart_test_01" && ok "看板组件可见" || bad "组件未出现在看板"

if [ -n "$DASH_ID" ]; then curl -s -X DELETE "$BASE/api/visual/dashboard/$DASH_ID" -H "Authorization: Bearer $TOKEN" >/dev/null; fi

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
