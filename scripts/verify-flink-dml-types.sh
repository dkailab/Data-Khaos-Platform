#!/usr/bin/env bash
# RT-03：DML/DDL 类型扩展验收（INSERT INTO / INSERT OVERWRITE / 非法语句拒绝）
#
# 前置：dk-workflow 已包含最新构建
# 用法：
#   scripts/verify-flink-dml-types.sh
set -uo pipefail

BASE="${DK_GATEWAY:-http://localhost:8099}"
PROJECT="${DML_PROJECT:-pg_001}"
ADMIN_USER="${ADMIN_USER:-admin}"
ADMIN_PASS="${ADMIN_PASS:-admin123}"

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '   \033[31m✗ %s\033[0m\n' "$*"; }

TOKEN=$(curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
  -d "{\"username\":\"$ADMIN_USER\",\"password\":\"$ADMIN_PASS\"}" \
  | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null)
[ -n "$TOKEN" ] || { echo "登录失败" >&2; exit 1; }
code_of() { printf '%s' "$1" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("code"))' 2>/dev/null; }
validate() { # <sql>
  curl -s -m 15 -X POST "$BASE/api/workflow/flink/projects/$PROJECT/assets/debug/validate" \
    -H "Authorization: Bearer $TOKEN" -H "X-Project-Group-Id: $PROJECT" \
    -H 'Content-Type: application/json' \
    -d "$(python3 -c 'import json,sys;print(json.dumps({"mode":"STREAMING","parallelism":1,"sql":sys.argv[1]}))' "$1")"
}

echo "== DML/DDL 类型扩展（调试校验）=="

R1="$(validate "CREATE TEMPORARY TABLE src (region STRING, gmv DECIMAL(14,2)) WITH ('connector'='datagen'); INSERT INTO pr2_ads_region_gmv SELECT region, gmv FROM src")"
[ "$(code_of "$R1")" = "0" ] && ok "INSERT INTO 通过" || bad "INSERT INTO 被拒: $R1"

R2="$(validate "CREATE TEMPORARY TABLE src (region STRING, gmv DECIMAL(14,2)) WITH ('connector'='datagen'); INSERT OVERWRITE pr2_ads_region_gmv SELECT region, gmv FROM src")"
[ "$(code_of "$R2")" = "0" ] && ok "INSERT OVERWRITE（批模式）通过" || bad "INSERT OVERWRITE 被拒: $R2"

R3="$(validate "DELETE FROM pr2_ads_region_gmv WHERE biz_date < '2026-01-01';")"
[ "$(code_of "$R3")" != "0" ] && ok "非 INSERT 结尾被拒" || bad "非法语句未被拒: $R3"

R4="$(validate "DROP TABLE pr2_ads_region_gmv; CREATE TEMPORARY TABLE src (x STRING) WITH ('connector'='blackhole'); INSERT INTO src VALUES ('a')")"
[ "$(code_of "$R4")" != "0" ] && ok "准备阶段 DROP 被拒" || bad "DROP 未被拒: $R4"

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
