#!/usr/bin/env bash
# BI 项目范围验收：看板归属项目 -> 过滤可见 -> 撤权后清空 -> 恢复后可见
#
# 用法：
#   scripts/verify-bi-project-scope.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/dk-mysql.sh"
export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-mysql}"
BASE="${DK_GATEWAY:-http://localhost:8099}"
MEMBER_USER="${BI_MEMBER:-lisi}"
MEMBER_PASS="${BI_MEMBER_PASS:-admin123}"
OUTSIDER_USER="${BI_OUTSIDER:-wangwu}"
GRANT_ID="${GRANT_ID:-pgm_002}"

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '   \033[31m✗ %s\033[0m\n' "$*"; }

SNAP="$(mktemp)"; DASH_ID=""; RESTORED=0
restore_grant() {
  [ "$RESTORED" = 1 ] && return; RESTORED=1
  if [ -s "$SNAP" ]; then DK_DB_NAME=data_khaos dk_sql data_khaos < "$SNAP" >/dev/null 2>&1 || true; fi
  rm -f "$SNAP"
  if [ -n "$DASH_ID" ]; then
    curl -s -m 10 -X DELETE "$BASE/api/visual/dashboard/$DASH_ID" \
      -H "Authorization: Bearer $(curl -s -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
        -d "{\"username\":\"$MEMBER_USER\",\"password\":\"$MEMBER_PASS\"}" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))')" >/dev/null
  fi
}
trap restore_grant EXIT

tok() {
  curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
    -d "{\"username\":\"$1\",\"password\":\"$2\"}" \
    | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null
}
code_of() { printf '%s' "$1" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("code"))' 2>/dev/null; }
total_of() { printf '%s' "$1" | python3 -c 'import sys,json;d=json.load(sys.stdin);print((d.get("data") or {}).get("total",-1))' 2>/dev/null; }

MT="$(tok "$MEMBER_USER" "$MEMBER_PASS")"; OT="$(tok "$OUTSIDER_USER" "${BI_OUTSIDER_PASS:-$MEMBER_PASS}")"
{ [ -n "$MT" ] && [ -n "$OT" ]; } || { echo "账号登录失败" >&2; exit 1; }

echo "== BI 项目范围验收 =="

CREATE="$(curl -s -m 15 -X POST "$BASE/api/visual/dashboard" -H "Authorization: Bearer $MT" \
  -H 'Content-Type: application/json' -d '{"name":"BI-04 项目范围验证","projectId":"pg_001","status":1}')"
[ "$(code_of "$CREATE")" = "0" ] && ok "成员创建带项目的看板" || bad "创建失败: $CREATE"
DASH_ID=$(printf '%s' "$CREATE" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("data"))' 2>/dev/null)

PAGE="$(curl -s -m 15 "$BASE/api/visual/dashboard/page?current=1&size=50&projectId=pg_001" -H "Authorization: Bearer $MT")"
[ "$(total_of "$PAGE")" != "-1" ] && [ "$(total_of "$PAGE")" -ge 1 ] && ok "项目过滤可见新看板（total=$(total_of "$PAGE")）" || bad "项目过滤异常: $PAGE"

DENIED="$(curl -s -m 15 "$BASE/api/visual/dashboard/page?current=1&size=10&projectId=pg_001" -H "Authorization: Bearer $OT")"
[ "$(code_of "$DENIED")" = "403" ] && ok "非成员访问项目看板被拒（403）" || bad "非成员结果: $DENIED"

echo "-- 撤销成员授权 --"
DK_DB_NAME=data_khaos dk_q "SELECT CONCAT('INSERT INTO sg_project_group_member (id,project_group_id,user_id,project_role_id,is_primary) VALUES (\'',id,'\',\'',project_group_id,'\',\'',user_id,'\',',IF(project_role_id IS NULL,'NULL',CONCAT('\'',project_role_id,'\'')),',',is_primary,');') FROM sg_project_group_member WHERE id='$GRANT_ID';" > "$SNAP"
DK_DB_NAME=data_khaos dk_sql data_khaos -e "DELETE FROM sg_project_group_member WHERE id='$GRANT_ID';" >/dev/null
sleep 2
AFTER_REVOKE="$(curl -s -m 15 "$BASE/api/visual/dashboard/page?current=1&size=50&projectId=pg_001" -H "Authorization: Bearer $MT")"
[ "$(code_of "$AFTER_REVOKE")" = "403" ] && ok "撤权后原项目看板立即不可见（403）" || bad "撤权后结果: $AFTER_REVOKE"
RECREATE="$(curl -s -m 15 -X POST "$BASE/api/visual/dashboard" -H "Authorization: Bearer $MT" \
  -H 'Content-Type: application/json' -d '{"name":"BI-04 项目范围验证-撤权","projectId":"pg_001","status":1}')"
[ "$(code_of "$RECREATE")" = "403" ] && ok "撤权后无法再写入该项目" || bad "撤权后写入结果: $RECREATE"

echo "-- 恢复授权 --"
DK_DB_NAME=data_khaos dk_sql data_khaos < "$SNAP" >/dev/null; RESTORED=0; rm -f "$SNAP"
sleep 2
RESTORED_PAGE="$(curl -s -m 15 "$BASE/api/visual/dashboard/page?current=1&size=50&projectId=pg_001" -H "Authorization: Bearer $MT")"
[ "$(code_of "$RESTORED_PAGE")" = "0" ] && ok "恢复授权后项目看板重新可见" || bad "恢复后结果: $RESTORED_PAGE"

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
