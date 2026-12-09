#!/usr/bin/env bash
# IAM-01 工作流项目隔离：运行详情、版本、恢复入口按项目隔离
#
# 用法：
#   scripts/verify-project-isolation.sh
set -uo pipefail

BASE="${DK_GATEWAY:-http://localhost:8099}"
INSIDE_USER="${INSIDE_USER:-lisi}"        # pg_001 成员
OUTSIDE_USER="${OUTSIDE_USER:-wangwu}"    # 仅 pg_002/pg_003
PASSWORD="${IAM_PASS:-admin123}"
PROJECT="${IAM_PROJECT:-pg_001}"

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '   \033[31m✗ %s\033[0m\n' "$*"; }

tok() {
  curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
    -d "{\"username\":\"$1\",\"password\":\"$2\"}" \
    | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null
}
code_of() { printf '%s' "$1" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("code"))' 2>/dev/null; }
api() {
  if [ -n "${4:-}" ]; then
    curl -s -m 15 -X "$1" "$BASE$2" -H "Authorization: Bearer $3" -H "X-Project-Group-Id: $PROJECT" \
      -H 'Content-Type: application/json' -d "$4"
  else
    curl -s -m 15 -X "$1" "$BASE$2" -H "Authorization: Bearer $3" -H "X-Project-Group-Id: $PROJECT"
  fi
}

IT="$(tok "$INSIDE_USER" "$PASSWORD")"; OT="$(tok "$OUTSIDE_USER" "$PASSWORD")"
{ [ -n "$IT" ] && [ -n "$OT" ]; } || { echo "账号登录失败" >&2; exit 1; }

denied() { local c; c="$(code_of "$1")"; [ "$c" = "403" ] || [ "$c" = "404" ]; }

echo "== IAM-01 工作流项目隔离验收（${PROJECT}）=="

ASSETS="$(api GET "/api/workflow/flink/projects/$PROJECT/assets?kind=JOB" "$IT")"
[ "$(code_of "$ASSETS")" = "0" ] && ok "本项目成员可访问作业列表" || bad "成员访问失败: $ASSETS"
AID=$(printf '%s' "$ASSETS" | python3 -c 'import sys,json;d=json.load(sys.stdin);rows=(d.get("data") or {}).get("records") or [];print(rows[0]["id"] if rows else "")' 2>/dev/null)
[ -n "$AID" ] || { echo "找不到作业资产" >&2; exit 1; }

VERS="$(api GET "/api/workflow/flink/projects/$PROJECT/assets/$AID/versions" "$IT")"
RUNS="$(api GET "/api/workflow/flink/projects/$PROJECT/assets/$AID/runs?current=1&size=5" "$IT")"
[ "$(code_of "$VERS")" = "0" ] && ok "本项目成员可查看版本" || bad "版本列表失败: $VERS"
[ "$(code_of "$RUNS")" = "0" ] && ok "本项目成员可查看运行记录" || bad "运行列表失败: $RUNS"
RID=$(printf '%s' "$RUNS" | python3 -c 'import sys,json;d=json.load(sys.stdin);rows=(d.get("data") or {}).get("records") or [];print(rows[0]["id"] if rows else "")' 2>/dev/null)

echo "-- 跨项目访问 --"
DENIED_ASSETS="$(api GET "/api/workflow/flink/projects/$PROJECT/assets?kind=JOB" "$OT")"
denied "$DENIED_ASSETS" && ok "外部项目用户无法访问作业列表（403/404）" || bad "列表越权: $DENIED_ASSETS"
DENIED_VERS="$(api GET "/api/workflow/flink/projects/$PROJECT/assets/$AID/versions" "$OT")"
denied "$DENIED_VERS" && ok "外部项目用户无法查看版本（403/404）" || bad "版本越权: $DENIED_VERS"
DENIED_RUNS="$(api GET "/api/workflow/flink/projects/$PROJECT/assets/$AID/runs?current=1&size=5" "$OT")"
denied "$DENIED_RUNS" && ok "外部项目用户无法查看运行记录（403/404）" || bad "运行越权: $DENIED_RUNS"
if [ -n "$RID" ]; then
  DENIED_REFRESH="$(api POST "/api/workflow/flink/projects/$PROJECT/assets/$AID/runs/$RID/refresh" "$OT")"
  denied "$DENIED_REFRESH" && ok "外部项目用户无法刷新运行（403/404）" || bad "刷新越权: $DENIED_REFRESH"
fi
DENIED_RESTORE="$(api POST "/api/workflow/flink/projects/$PROJECT/assets/$AID/versions/1/restore" "$OT" '{"expectedVersion":1,"note":"越权演练"}')"
denied "$DENIED_RESTORE" && ok "外部项目用户无法回退版本（恢复入口 403/404）" || bad "恢复越权: $DENIED_RESTORE"

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
