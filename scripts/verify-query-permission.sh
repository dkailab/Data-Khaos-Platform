#!/usr/bin/env bash
# 通用 SQL 表权限复验：PERMISSION_CHECK=true 下按授权决定是否放行
#
# 流程：临时用 PERMISSION_CHECK=true 重建 dk-query -> 有授权的 lisi 可查、无授权的 wangwu 被拒、超管绕过 -> 恢复原配置
#
# 用法：
#   scripts/verify-query-permission.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE="$ROOT/docker/docker-compose.yml"
BASE="${DK_GATEWAY:-http://localhost:8099}"

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '   \033[31m✗ %s\033[0m\n' "$*"; }

tok() {
  curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
    -d "{\"username\":\"$1\",\"password\":\"$2\"}" \
    | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null
}
code_of() { printf '%s' "$1" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("code"))' 2>/dev/null; }

restore_query() {
  PERMISSION_CHECK=false docker compose -f "$COMPOSE" up -d --no-deps --force-recreate query >/dev/null 2>&1 || true
}
trap restore_query EXIT

echo "== 通用 SQL 表权限复验（PERMISSION_CHECK=true）=="

echo "-- 启用权限校验 --"
PERMISSION_CHECK=true docker compose -f "$COMPOSE" up -d --no-deps --force-recreate query >/dev/null 2>&1 || { echo "无法重建 dk-query" >&2; exit 1; }
for i in $(seq 1 60); do
  if (exec 3<>"/dev/tcp/127.0.0.1/8092") 2>/dev/null; then break; fi
  sleep 2
done
sleep 5

SQL="SELECT region, gmv FROM pr2_ads_region_gmv LIMIT 3"

run_sql() { # <token>
  curl -s -m 20 -X POST "$BASE/api/query/execute" -H "Authorization: Bearer $1" \
    -H 'Content-Type: application/json' -d "{\"datasourceId\":\"ds_app\",\"sql\":\"$SQL\"}"
}

LT="$(tok lisi admin123)"; WT="$(tok wangwu admin123)"; AT="$(tok admin admin123)"
[ -n "$LT" ] && [ -n "$WT" ] && [ -n "$AT" ] || { echo "登录失败" >&2; exit 1; }

R_LISI="$(run_sql "$LT")"
[ "$(code_of "$R_LISI")" = "0" ] && ok "授权用户 lisi 查询通过" || bad "lisi 被误拦: $R_LISI"

R_WANGWU="$(run_sql "$WT")"
[ "$(code_of "$R_WANGWU")" = "403" ] && ok "无授权用户 wangwu 被拒（403）" || bad "wangwu 越权结果: $R_WANGWU"

R_ADMIN="$(run_sql "$AT")"
[ "$(code_of "$R_ADMIN")" = "0" ] && ok "超管绕过表权限校验" || bad "admin 结果: $R_ADMIN"

echo "-- 恢复默认配置 --"
restore_query
echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
