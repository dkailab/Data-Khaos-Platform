#!/usr/bin/env bash
# SQL-01 查询任务归项目与身份：提交归属、按项目过滤、越权拒绝与跨用户隔离
#
# 用法：
#   scripts/verify-query-job-ownership.sh
set -uo pipefail

BASE="${DK_GATEWAY:-http://localhost:8099}"
MEMBER_USER="${OWNER_USER:-lisi}"        # pg_001 成员
MEMBER_PASS="${OWNER_PASS:-admin123}"
FOREIGN_USER="${FOREIGN_USER:-wangwu}"   # 非 pg_001 成员
OTHER_USER="${OTHER_USER:-zhangsan}"
DS_ID="${JOB_DS_ID:-md_pr2_app}"

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '   \033[31m✗ %s\033[0m\n' "$*"; }

tok() {
  curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
    -d "{\"username\":\"$1\",\"password\":\"$2\"}" \
    | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null
}
code_of() { printf '%s' "$1" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("code"))' 2>/dev/null; }
field() { printf '%s' "$1" | python3 -c "import sys,json;d=json.load(sys.stdin);x=d.get('data') or {};print($2)" 2>/dev/null; }

MT="$(tok "$MEMBER_USER" "$MEMBER_PASS")"
FT="$(tok "$FOREIGN_USER" "${FOREIGN_PASS:-$MEMBER_PASS}")"
OT="$(tok "$OTHER_USER" "${OTHER_PASS:-$MEMBER_PASS}")"
{ [ -n "$MT" ] && [ -n "$FT" ] && [ -n "$OT" ]; } || { echo "账号登录失败" >&2; exit 1; }

echo "== SQL-01 查询任务归属验收 =="

REQ="$(python3 -c 'import uuid;print(uuid.uuid4())')"
BODY=$(python3 - "$REQ" <<'PY'
import json,sys
print(json.dumps({"requestId":sys.argv[1],"datasourceId":"md_pr2_app",
  "sql":"SELECT region, gmv FROM pr2_ads_region_gmv LIMIT 5","projectId":"pg_001"},ensure_ascii=False))
PY
)
CREATE="$(curl -s -m 15 -X POST "$BASE/api/query/jobs" -H "Authorization: Bearer $MT" -H 'Content-Type: application/json' --data-binary "$BODY")"
[ "$(code_of "$CREATE")" = "0" ] && ok "成员提交任务并记录 project_id=pg_001" || bad "成员提交失败: $CREATE"
[ "$(field "$CREATE" 'x.get("projectId")')" = "pg_001" ] && ok "返回体带 projectId" || bad "返回缺少 projectId"

JOB_ID="$(field "$CREATE" 'x.get("id")')"

FREQ="$(python3 -c 'import uuid;print(uuid.uuid4())')"
FBODY=$(python3 - "$FREQ" <<'PY'
import json,sys
print(json.dumps({"requestId":sys.argv[1],"datasourceId":"md_pr2_app","sql":"SELECT 1","projectId":"pg_001"},ensure_ascii=False))
PY
)
DENIED="$(curl -s -m 15 -X POST "$BASE/api/query/jobs" -H "Authorization: Bearer $FT" -H 'Content-Type: application/json' --data-binary "$FBODY")"
[ "$(code_of "$DENIED")" = "404" ] && ok "非成员指定项目被拒（404，不泄露归属）" || bad "越权提交结果: $DENIED"

P1="$(curl -s -m 15 "$BASE/api/query/jobs?current=1&size=10&projectId=pg_001" -H "Authorization: Bearer $MT")"
[ "$(field "$P1" '[r.get("id") for r in (x.get("records") or [])]' | tr -d "'[] " | grep -c "$JOB_ID")" -ge 1 ] \
  && ok "按项目过滤可查到本任务" || bad "项目过滤未命中: $P1"
P2="$(curl -s -m 15 "$BASE/api/query/jobs?current=1&size=10&projectId=pg_002" -H "Authorization: Bearer $MT")"
[ "$(field "$P2" '(x.get("total") or 0)')" = "0" ] && ok "其他项目过滤为空" || bad "其他项目过滤异常: $P2"

CROSS="$(curl -s -m 15 "$BASE/api/query/jobs/$JOB_ID" -H "Authorization: Bearer $OT")"
[ "$(code_of "$CROSS")" = "404" ] && ok "跨用户读取任务被拒（404）" || bad "跨用户读取结果: $CROSS"

echo "-- 6. 用量按项目聚合 --"
UA="$(curl -s -m 15 "$BASE/api/query/jobs/usage?days=7&projectId=pg_001" -H "Authorization: Bearer $MT")"
[ "$(code_of "$UA")" = "0" ] && ok "项目用量可读（pg_001）" || bad "项目用量失败: $UA"
UP=$(printf '%s' "$UA" | python3 -c 'import sys,json;d=json.load(sys.stdin);rows=d.get("data") or [];print(rows[0].get("projectId") if rows else "")' 2>/dev/null)
[ "$UP" = "pg_001" ] && ok "用量行带 projectId" || bad "用量缺少 projectId: $UP"
UD="$(curl -s -m 15 "$BASE/api/query/jobs/usage?days=7&projectId=pg_001" -H "Authorization: Bearer $FT")"
[ "$(code_of "$UD")" = "404" ] && ok "非成员查项目用量被拒（404）" || bad "越权用量结果: $UD"

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
