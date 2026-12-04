#!/usr/bin/env bash
# ==============================================================================
# BI-01 · 订单地区成交额看板验收（API 层）
#
# 对应 docs/bi-chart-semantic-layer.md 第 8 节的网页用例，用真实网关补齐可复跑的
# 数据断言：
#   默认业务日 18 日 648.00 → 切 17 日 359.50 → 指标卡/趋势卡一致
#   → 18 日华南下钻 410.00 → CSV 同发布 → 未发布日期 404
#   → 旧 publicationId 提示刷新 → 受限账号预览/下钻/导出均拒绝
#   →（--republish）同日重发后旧请求提示刷新、刷新后使用新发布
#
# 用法：
#   DK_PASSWORD=<读取账号密码> bash scripts/verify-order-dashboard.sh
#   DK_PASSWORD=<读取账号密码> bash scripts/verify-order-dashboard.sh --republish
#
# 环境变量（均有默认值，密码除外）：
#   DK_GATEWAY              网关地址          默认 http://localhost:8099
#   DK_USERNAME             读取账号          默认 lisi（pg_001，具备 ADS/DWS 读取）
#   DK_PASSWORD             读取账号密码      必填（或用 DK_TOKEN）
#   DK_TOKEN                读取账号 JWT      默认空
#   DK_RESTRICTED_USER      受限账号          默认 wangwu（无 pg_001 权限）
#   DK_RESTRICTED_PASSWORD  受限账号密码      默认同 DK_PASSWORD
#   DK_BIZ_DATE             基准业务日        默认 2026-11-18
#   DK_PREV_DATE            前一日            默认自动取 DK_BIZ_DATE 前一天
#   DK_MISSING_DATE         未发布日期        默认 2026-11-19
#   DK_ITEM_ID              地区图组件        默认 it_pr2_02
#   DK_REGION               下钻地区          默认 华南
#   DK_REGION_AMOUNT        该地区金额        默认 410.00
#   DK_TOTAL                当日合计          默认 648.00
#   DK_PREV_TOTAL           前一日合计        默认 359.50
#   DK_WORKFLOW             工作流服务        默认 http://localhost:8093
#   DK_DAG                  订单工作流        默认 wf_pr2c_orders
#
# 前提：
#   1. PaaS 已启动，17/18 日分区已发布且质量通过（PAAS-02/03 验收后即可）。
#   2. visual 镜像不早于 2026-12-03 的看板适配代码（paas-up.sh --with-visual）。
#   3. 读取账号具备 pg_001 的 ADS/DWS 表读取权限；受限账号在其它项目。
#
# 退出码：0 全部通过；1 存在失败断言；2 缺少依赖或输入。
# ==============================================================================
set -u
set -o pipefail

GATEWAY="${DK_GATEWAY:-http://localhost:8099}"
USERNAME="${DK_USERNAME:-lisi}"
PASSWORD="${DK_PASSWORD:-}"
TOKEN="${DK_TOKEN:-}"
RESTRICTED_USER="${DK_RESTRICTED_USER:-wangwu}"
RESTRICTED_PASSWORD="${DK_RESTRICTED_PASSWORD:-$PASSWORD}"
BIZ_DATE="${DK_BIZ_DATE:-2026-11-18}"
MISSING_DATE="${DK_MISSING_DATE:-2026-11-19}"
ITEM_ID="${DK_ITEM_ID:-it_pr2_02}"
REGION="${DK_REGION:-华南}"
REGION_AMOUNT="${DK_REGION_AMOUNT:-410.00}"
TOTAL="${DK_TOTAL:-648.00}"
PREV_TOTAL="${DK_PREV_TOTAL:-359.50}"
WORKFLOW="${DK_WORKFLOW:-http://localhost:8093}"
DAG="${DK_DAG:-wf_pr2c_orders}"
REPUBLISH=0
[[ "${1:-}" == "--republish" ]] && REPUBLISH=1

PREV_DATE="${DK_PREV_DATE:-}"
if [[ -z "$PREV_DATE" ]]; then
  PREV_DATE=$(python3 -c "import datetime;print((datetime.date.fromisoformat('$BIZ_DATE')-datetime.timedelta(days=1)).isoformat())")
fi

HTTP_STATUS="000"
RESP_BODY=""
RESP_CODE="-"
CHECKS=0
FAILED=0

step() { printf '\n== %s\n' "$1"; }
note() { printf '   %s\n' "$1"; }

verdict() {
  local ok="$1" name="$2" want="$3" code="$4" detail="${5:-}"
  CHECKS=$((CHECKS + 1))
  local tag="PASS"
  if [[ "$ok" != "1" ]]; then
    tag="FAIL"
    FAILED=$((FAILED + 1))
  fi
  printf '   [%s] %-34s 期望=%-20s code=%-5s %s\n' "$tag" "$name" "$want" "$code" "$detail"
}

# POST 到网关；结果写入 HTTP_STATUS / RESP_BODY
post() {
  local path="$1" auth="$2" body="${3:-}"
  local out
  out=$(mktemp)
  if [[ -n "$body" ]]; then
    HTTP_STATUS=$(curl -s -m 30 -o "$out" -w '%{http_code}' -X POST "$GATEWAY$path" \
      -H "Authorization: Bearer $auth" -H 'Content-Type: application/json' -d "$body")
  else
    HTTP_STATUS=$(curl -s -m 30 -o "$out" -w '%{http_code}' -X POST "$GATEWAY$path" \
      -H "Authorization: Bearer $auth")
  fi
  RESP_BODY=$(cat "$out")
  rm -f "$out"
  RESP_CODE=$(printf '%s' "$RESP_BODY" | jq -r 'if type=="object" then ((.code // "-")|tostring) else "-" end' 2>/dev/null) || RESP_CODE="-"
  [[ -n "$RESP_CODE" ]] || RESP_CODE="-"
}

rows_sum() {
  printf '%s' "$RESP_BODY" | jq -r '[.data.rows[]? | (.gmv | tostring | tonumber)] | add // 0' 2>/dev/null
}

rows_count() {
  printf '%s' "$RESP_BODY" | jq -r '(.data.rows // []) | length' 2>/dev/null
}

first() {
  printf '%s' "$RESP_BODY" | jq -r "$1 // empty" 2>/dev/null
}

amount() { printf '%.2f' "$1" 2>/dev/null; }

login() {
  local user="$1" pass="$2" out code
  out=$(curl -s -m 15 -X POST "$GATEWAY/api/auth/login" \
    -H 'Content-Type: application/json' \
    -d "{\"username\":\"$user\",\"password\":\"$pass\"}")
  code=$(printf '%s' "$out" | jq -r '(.code // "-")|tostring' 2>/dev/null)
  [[ "$code" == "0" ]] || return 1
  printf '%s' "$out" | jq -r '.data.token'
}

trigger_and_wait() {
  local out run status
  out=$(curl -s -m 30 -X POST "$WORKFLOW/api/workflow/$DAG/trigger?triggerType=MANUAL&requestId=bi01-repub-$(date +%s)&bizDate=$BIZ_DATE" \
    -H 'Content-Type: application/json' -H 'X-User-Id: 1' -H 'X-Username: system' -H 'X-Roles: SUPER_ADMIN')
  run=$(printf '%s' "$out" | jq -r '.data.runId // empty' 2>/dev/null)
  [[ -n "$run" ]] || return 1
  for _ in $(seq 1 90); do
    status=$(curl -s -m 10 "$WORKFLOW/api/workflow/run/$run" \
      -H 'X-User-Id: 1' -H 'X-Username: system' -H 'X-Roles: SUPER_ADMIN' \
      | jq -r '.data.runStatus // empty' 2>/dev/null)
    case "$status" in
      SUCCESS) printf '%s' "$run"; return 0 ;;
      FAILED|CANCELLED) note "重发运行 $run 结束状态 $status"; return 1 ;;
    esac
    sleep 2
  done
  note "重发运行 $run 超时"
  return 1
}

command -v jq >/dev/null 2>&1 || { echo "缺少 jq" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "缺少 python3" >&2; exit 2; }
if [[ -z "$TOKEN" && -z "$PASSWORD" ]]; then
  echo "需要 DK_PASSWORD 或 DK_TOKEN" >&2
  exit 2
fi

printf '订单看板验收：%s（基准 %s）\n' "$GATEWAY" "$BIZ_DATE"

# ---------- 登录 ----------
step "登录读取账号 $USERNAME"
if [[ -z "$TOKEN" ]]; then
  TOKEN=$(login "$USERNAME" "$PASSWORD") || { echo "登录失败：$USERNAME" >&2; exit 2; }
fi
verdict 1 "读取账号已登录" "有 JWT" "0" "${TOKEN:0:12}..."

# ---------- 默认业务日 ----------
step "默认业务日与日期切换"
post "/api/visual/item/$ITEM_ID/execute" "$TOKEN" ""
DEFAULT_TOTAL=$(amount "$(rows_sum)")
DEFAULT_DATE=$(first '.data.rows[0].stat_date')
DEFAULT_PUB=$(first '.data.rows[0].publication_id')
DEFAULT_SNAP=$(first '.data.rows[0].quality_snapshot_id')
ok=0
[[ "$RESP_CODE" == "0" && "$DEFAULT_DATE" == "$BIZ_DATE" && "$DEFAULT_TOTAL" == "$TOTAL" ]] && ok=1
verdict "$ok" "默认选中 $BIZ_DATE" "合计 $TOTAL" "$RESP_CODE" "rows=$(rows_count) 合计=$DEFAULT_TOTAL"
ok=0
[[ -n "$DEFAULT_PUB" && -n "$DEFAULT_SNAP" ]] && ok=1
verdict "$ok" "行内带发布与快照证据" "均非空" "$RESP_CODE" "pub=$DEFAULT_PUB snap=$DEFAULT_SNAP"

post "/api/visual/item/$ITEM_ID/execute?bizDate=$BIZ_DATE" "$TOKEN" ""
SEL_TOTAL=$(amount "$(rows_sum)")
ok=0
[[ "$RESP_CODE" == "0" && "$SEL_TOTAL" == "$TOTAL" ]] && ok=1
verdict "$ok" "显式 $BIZ_DATE 一致" "合计 $TOTAL" "$RESP_CODE" "合计=$SEL_TOTAL"

post "/api/visual/item/$ITEM_ID/execute?bizDate=$PREV_DATE" "$TOKEN" ""
PREV_TOTAL_ACTUAL=$(amount "$(rows_sum)")
PREV_DATE_ACTUAL=$(first '.data.rows[0].stat_date')
PREV_PUB=$(first '.data.rows[0].publication_id')
ok=0
[[ "$RESP_CODE" == "0" && "$PREV_DATE_ACTUAL" == "$PREV_DATE" && "$PREV_TOTAL_ACTUAL" == "$PREV_TOTAL" ]] && ok=1
verdict "$ok" "切到 $PREV_DATE" "合计 $PREV_TOTAL" "$RESP_CODE" "合计=$PREV_TOTAL_ACTUAL"

# ---------- 指标卡与趋势卡 ----------
step "指标卡与趋势卡"
post "/api/visual/item/it_pr2_01/execute?bizDate=$BIZ_DATE" "$TOKEN" ""
TOTAL_CARD=$(amount "$(rows_sum)")
ok=0
[[ "$RESP_CODE" == "0" && "$TOTAL_CARD" == "$TOTAL" ]] && ok=1
verdict "$ok" "指标卡 $BIZ_DATE" "$TOTAL" "$RESP_CODE" "实际=$TOTAL_CARD"

post "/api/visual/item/it_pr2_03/execute?bizDate=$BIZ_DATE" "$TOKEN" ""
TREND_COUNT=$(rows_count)
TREND_PREV=$(amount "$(printf '%s' "$RESP_BODY" | jq -r '[.data.rows[] | select(.stat_date=="'"$PREV_DATE"'") | (.gmv|tostring|tonumber)] | add // 0')")
TREND_CUR=$(amount "$(printf '%s' "$RESP_BODY" | jq -r '[.data.rows[] | select(.stat_date=="'"$BIZ_DATE"'") | (.gmv|tostring|tonumber)] | add // 0')")
ok=0
[[ "$RESP_CODE" == "0" && "$TREND_COUNT" -ge 2 && "$TREND_PREV" == "$PREV_TOTAL" && "$TREND_CUR" == "$TOTAL" ]] && ok=1
verdict "$ok" "趋势含两个业务日" "$PREV_TOTAL/$TOTAL" "$RESP_CODE" "点数=$TREND_COUNT $TREND_PREV/$TREND_CUR"

# ---------- 下钻与导出 ----------
step "18 日 $REGION 下钻与 CSV"
DRILL_BODY=$(jq -n --arg c region --arg v "$REGION" --arg d "$BIZ_DATE" --arg p "$DEFAULT_PUB" \
  '{column:$c,value:$v,bizDate:$d,publicationId:$p}')
post "/api/visual/item/$ITEM_ID/drill" "$TOKEN" "$DRILL_BODY"
DRILL_COUNT=$(rows_count)
DRILL_AMOUNT=$(amount "$(rows_sum)")
DRILL_DATE=$(first '.data.rows[0].stat_date')
DRILL_PUB=$(first '.data.rows[0].publication_id')
ok=0
[[ "$RESP_CODE" == "0" && "$DRILL_COUNT" == "1" && "$DRILL_AMOUNT" == "$REGION_AMOUNT" \
   && "$DRILL_DATE" == "$BIZ_DATE" && "$DRILL_PUB" == "$DEFAULT_PUB" ]] && ok=1
verdict "$ok" "下钻只含所选地区" "$REGION_AMOUNT" "$RESP_CODE" "行=$DRILL_COUNT 金额=$DRILL_AMOUNT"

CSV_HEADERS=$(mktemp)
CSV_BODY=$(mktemp)
HTTP_STATUS=$(curl -s -m 30 -o "$CSV_BODY" -D "$CSV_HEADERS" -w '%{http_code}' \
  -X POST "$GATEWAY/api/visual/item/$ITEM_ID/drill/export" \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' -d "$DRILL_BODY")
CSV_TYPE=$(grep -i '^content-type' "$CSV_HEADERS" | tr -d '\r' | head -1)
CSV_LINE=$(sed -n '2p' "$CSV_BODY" | tr -d '\r')
CSV_OK=0
[[ "$CSV_TYPE" == *"text/csv"* && "$CSV_LINE" == *"$REGION_AMOUNT"* && "$CSV_LINE" == *"$DEFAULT_PUB"* ]] && CSV_OK=1
verdict "$CSV_OK" "CSV 绑定同一发布" "含 $REGION_AMOUNT 与 pub" "$HTTP_STATUS" "$CSV_LINE"
rm -f "$CSV_HEADERS" "$CSV_BODY"

# ---------- 未发布日期 ----------
step "未发布日期 $MISSING_DATE"
post "/api/visual/item/$ITEM_ID/execute?bizDate=$MISSING_DATE" "$TOKEN" ""
ok=0
[[ "$RESP_CODE" == "404" ]] && ok=1
verdict "$ok" "清空旧结果并提示无发布" "code=404" "$RESP_CODE" "$(first '.msg')"

# ---------- 旧发布下钻 ----------
step "旧 publicationId 应提示刷新"
if [[ -n "$PREV_PUB" && "$PREV_PUB" != "$DEFAULT_PUB" ]]; then
  STALE_BODY=$(jq -n --arg c region --arg v "$REGION" --arg d "$BIZ_DATE" --arg p "$PREV_PUB" \
    '{column:$c,value:$v,bizDate:$d,publicationId:$p}')
  post "/api/visual/item/$ITEM_ID/drill" "$TOKEN" "$STALE_BODY"
  ok=0
  [[ "$RESP_CODE" == "5001" ]] && ok=1
  verdict "$ok" "旧发布请求被拒" "code=5001" "$RESP_CODE" "$(first '.msg')"
else
  note "跳过：前一日与当日 publicationId 相同"
fi

# ---------- 受限账号 ----------
step "受限账号 $RESTRICTED_USER"
R_TOKEN=$(login "$RESTRICTED_USER" "$RESTRICTED_PASSWORD") || { echo "受限账号登录失败" >&2; exit 2; }
post "/api/visual/item/$ITEM_ID/execute?bizDate=$BIZ_DATE" "$R_TOKEN" ""
ok=0; [[ "$RESP_CODE" == "404" || "$RESP_CODE" == "403" ]] && ok=1
verdict "$ok" "无法预览成交额" "code=404/403" "$RESP_CODE" "$(first '.msg')"

post "/api/visual/item/$ITEM_ID/drill" "$R_TOKEN" "$DRILL_BODY"
ok=0; [[ "$RESP_CODE" == "404" || "$RESP_CODE" == "403" ]] && ok=1
verdict "$ok" "无法下钻" "code=404/403" "$RESP_CODE" "$(first '.msg')"

post "/api/visual/item/$ITEM_ID/drill/export" "$R_TOKEN" "$DRILL_BODY"
ok=0; [[ "$RESP_CODE" == "404" || "$RESP_CODE" == "403" ]] && ok=1
verdict "$ok" "无法导出" "code=404/403" "$RESP_CODE" "$(first '.msg')"

# ---------- 同日重发（可选） ----------
if [[ "$REPUBLISH" == "1" ]]; then
  step "同日重发 $BIZ_DATE"
  RUN=$(trigger_and_wait)
  if [[ -z "$RUN" ]]; then
    verdict 0 "重发工作流成功" "SUCCESS" "5001" "运行失败或超时"
  else
    verdict 1 "重发工作流成功" "SUCCESS" "0" "run=$RUN"
    post "/api/visual/item/$ITEM_ID/execute?bizDate=$BIZ_DATE" "$TOKEN" ""
    NEW_PUB=$(first '.data.rows[0].publication_id')
    ok=0; [[ -n "$NEW_PUB" && "$NEW_PUB" != "$DEFAULT_PUB" ]] && ok=1
    verdict "$ok" "重新发布产生新 ID" "pub 变化" "$RESP_CODE" "$DEFAULT_PUB → $NEW_PUB"

    post "/api/visual/item/$ITEM_ID/drill" "$TOKEN" "$DRILL_BODY"
    ok=0; [[ "$RESP_CODE" == "5001" ]] && ok=1
    verdict "$ok" "刷新前旧请求提示刷新" "code=5001" "$RESP_CODE" "$(first '.msg')"

    NEW_BODY=$(jq -n --arg c region --arg v "$REGION" --arg d "$BIZ_DATE" --arg p "$NEW_PUB" \
      '{column:$c,value:$v,bizDate:$d,publicationId:$p}')
    post "/api/visual/item/$ITEM_ID/drill" "$TOKEN" "$NEW_BODY"
    NEW_AMOUNT=$(amount "$(rows_sum)")
    ok=0
    [[ "$RESP_CODE" == "0" && "$NEW_AMOUNT" == "$REGION_AMOUNT" ]] && ok=1
    verdict "$ok" "刷新后使用新发布" "$REGION_AMOUNT" "$RESP_CODE" "pub=$NEW_PUB 金额=$NEW_AMOUNT"

    post "/api/visual/item/$ITEM_ID/drill/export" "$TOKEN" "$NEW_BODY"
    CSV_NEW=$(printf '%s' "$RESP_BODY" | sed -n '2p')
    ok=0
    [[ "$CSV_NEW" == *"$NEW_PUB"* && "$CSV_NEW" == *"$REGION_AMOUNT"* ]] && ok=1
    verdict "$ok" "导出使用新发布" "CSV 含新 pub" "$RESP_CODE" "$CSV_NEW"
  fi
fi

# ---------- 汇总 ----------
printf '\n==================== 验收汇总 ====================\n'
printf '检查项 %d，通过 %d，失败 %d\n' "$CHECKS" $((CHECKS - FAILED)) "$FAILED"
if [[ "$FAILED" -gt 0 ]]; then
  printf '结果：FAIL\n'
  exit 1
fi
printf '结果：PASS\n'
