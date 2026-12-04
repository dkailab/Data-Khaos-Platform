#!/usr/bin/env bash
# BIChat 权限撤回 / 恢复联合验收（BICHAT-02）
#
# 流程：基线可查 -> 撤销项目组成员授权 -> 同一问题显示 NO_PERMISSION
#       -> 恢复授权 -> 同一问题恢复成功。任何退出路径都会恢复原授权。
#
# 用法：
#   scripts/verify-bichat-permission.sh
#
# 环境变量：
#   DK_GATEWAY     默认 http://localhost:8099
#   QA_USER        默认 lisi；QA_PASS 默认 admin123
#   GRANT_ID       被演练的项目组授权行，默认 pgm_002
#   CACHE_WAIT     等待缓存失效秒数，默认 35（查询服务证据缓存 30s + 余量）
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/dk-mysql.sh"

export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-mysql}"
BASE="${DK_GATEWAY:-http://localhost:8099}"
QA_USER="${QA_USER:-lisi}"
QA_PASS="${QA_PASS:-admin123}"
GRANT_ID="${GRANT_ID:-pgm_002}"
CACHE_WAIT="${CACHE_WAIT:-35}"

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '   \033[31m✗\033[0m %s\n' "$*"; }

SNAP="$(mktemp)"
RESTORED=0
restore_grant() {
  [ "$RESTORED" = 1 ] && return
  RESTORED=1
  if [ -s "$SNAP" ]; then
    DK_DB_NAME=data_khaos dk_sql data_khaos < "$SNAP" >/dev/null 2>&1 || true
    echo "   已恢复授权 $GRANT_ID"
  fi
  rm -f "$SNAP"
}
trap restore_grant EXIT

echo "== BIChat 权限撤回 / 恢复验收 =="
echo "   账号: $QA_USER  授权行: $GRANT_ID  网关: $BASE"

TOKEN=$(curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
  -d "{\"username\":\"$QA_USER\",\"password\":\"$QA_PASS\"}" \
  | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null)
[ -n "$TOKEN" ] || { echo "登录失败" >&2; exit 1; }

ask() {
  curl -s -m 15 -X POST "$BASE/api/chat/query" -H "Authorization: Bearer $TOKEN" \
    -H 'Content-Type: application/json' -d '{"question":"2026年11月18日订单成交额是多少"}'
}
status_of() { printf '%s' "$1" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("status",""))' 2>/dev/null; }

echo "-- 备份并撤销授权 --"
DK_DB_NAME=data_khaos dk_q "SELECT CONCAT('INSERT INTO sg_project_group_member (id,project_group_id,user_id,project_role_id,is_primary) VALUES (\'',id,'\',\'',project_group_id,'\',\'',user_id,'\',',IF(project_role_id IS NULL,'NULL',CONCAT('\'',project_role_id,'\'')),',',is_primary,');') FROM sg_project_group_member WHERE id='$GRANT_ID';" > "$SNAP"
[ -s "$SNAP" ] || { echo "找不到授权行 $GRANT_ID" >&2; exit 1; }
echo "   快照: $(cat "$SNAP")"
DK_DB_NAME=data_khaos dk_sql data_khaos -e "DELETE FROM sg_project_group_member WHERE id='$GRANT_ID';" || { bad "撤销失败"; exit 1; }
echo "   已撤销，等待缓存失效 ${CACHE_WAIT}s ..."
sleep "$CACHE_WAIT"

AFTER_REVOKE="$(ask)"
S1="$(status_of "$AFTER_REVOKE")"
[ "$S1" = "NO_PERMISSION" ] && ok "撤权后同一问题显示 NO_PERMISSION" || bad "撤权后状态: $S1"

echo "-- 恢复授权 --"
DK_DB_NAME=data_khaos dk_sql data_khaos < "$SNAP" || { bad "恢复失败"; exit 1; }
RESTORED=1
rm -f "$SNAP"
echo "   已恢复，等待缓存失效 ${CACHE_WAIT}s ..."
sleep "$CACHE_WAIT"

AFTER_RESTORE="$(ask)"
S2="$(status_of "$AFTER_RESTORE")"
[ "$S2" = "OK" ] && ok "恢复授权后问题回到 OK" || bad "恢复后状态: $S2"

echo
echo "检查项 $((PASS + FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
