#!/usr/bin/env bash
# OPS-01 增量备份与时间点恢复（PITR）验收：快照 -> 基线+binlog -> 标记写入 -> 恢复 -> 断言
#
# 用法：
#   scripts/verify-pitr.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/dk-mysql.sh"
export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-mysql}"
BASE_URL="${DK_GATEWAY:-http://localhost:8099}"
PASSWORD="${IAM_PASS:-admin123}"
MARKER="PITR-$(date +%s)"

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '   \033[31m✗\033[0m %s\033[0m\n' "$*"; }

echo "== PITR 验收（增量备份 + 时间点恢复）=="

echo "-- 1. 基线备份 --"
bash "$ROOT/scripts/paas-backup.sh" >/tmp/pitr-base.log 2>&1 || { echo "基线备份失败" >&2; tail -5 /tmp/pitr-base.log; exit 1; }
BASE_GZ="$(ls -1t "$ROOT"/backups/paas-data_khaos-*.sql.gz | head -1)"
[ -s "$BASE_GZ" ] && ok "基线快照就绪" || bad "基线缺失"

echo "-- 2. binlog 增量快照 --"
bash "$ROOT/scripts/binlog-snapshot.sh" >/tmp/pitr-bl.log 2>&1 || { echo "binlog 快照失败" >&2; tail -5 /tmp/pitr-bl.log; exit 1; }
BL_DIR="$(ls -1dt "$ROOT"/backups/binlog/* | head -1)"
grep -q '^binlog_file=' "$BL_DIR/status.txt" && ok "位点已记录: $(grep '^binlog_file=' "$BL_DIR/status.txt" | cut -d= -f2)" || bad "位点缺失"

echo "-- 3. 标记写入（模拟备份后的新数据）--"
TOKEN=$(curl -s -X POST "$BASE_URL/api/auth/login" -H 'Content-Type: application/json' \
  -d "{\"username\":\"lisi\",\"password\":\"$PASSWORD\"}" \
  | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))')
[ -n "$TOKEN" ] || { echo "登录失败" >&2; exit 1; }

REQ_ID="$(python3 -c 'import uuid;print(uuid.uuid4())')"
CREATE="$(curl -s -m 20 -X POST "$BASE_URL/api/query/jobs" -H "Authorization: Bearer $TOKEN" \
  -H 'X-Project-Group-Id: pg_001' -H 'Content-Type: application/json' \
  -d "{\"requestId\":\"$REQ_ID\",\"datasourceId\":\"ds_app\",\"sql\":\"SELECT '$MARKER' AS pitr_marker\"}")"
printf '%s' "$CREATE" > /tmp/pitr-job.json
JOB_ID=$(printf '%s' "$CREATE" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("id",""))')

ST=""
for i in $(seq 1 30); do
  if [ -n "$JOB_ID" ]; then
    ST=$(curl -s -m 10 "$BASE_URL/api/query/jobs/$JOB_ID" -H "Authorization: Bearer $TOKEN" \
      -H 'X-Project-Group-Id: pg_001' \
      | python3 -c 'import sys,json;d=json.load(sys.stdin).get("data") or {};print(d.get("status",""))' 2>/dev/null)
    case "$ST" in SUCCESS|FAILED|CANCELED) break ;; esac
  fi
  sleep 2
done
if [ "$ST" = "SUCCESS" ]; then ok "标记任务执行完成"; else bad "标记任务状态异常: ${ST:-未知}"; fi
sleep 2
SRC_HAS_MARKER="$(DK_DB_NAME=data_khaos dk_q "SELECT COUNT(*) FROM query_history WHERE sql_text LIKE '%$MARKER%'")"
[ "${SRC_HAS_MARKER:-0}" -ge 1 ] && ok "源库出现标记（${MARKER}）" || bad "源库未找到标记"
AFTER_SRC="$(DK_DB_NAME=data_khaos dk_q 'SELECT COUNT(*) FROM query_history')"

echo "-- 4. 取标记后的最新位点并恢复 --"
bash "$ROOT/scripts/binlog-snapshot.sh" >/tmp/pitr-bl2.log 2>&1
LATEST_BL="$(ls -1dt "$ROOT"/backups/binlog/* | head -1)"
bash "$ROOT/scripts/pitr-restore.sh" --base "$BASE_GZ" --binlog-dir "$LATEST_BL" > /tmp/pitr-restore.log 2>&1 \
  || { echo "恢复失败" >&2; tail -8 /tmp/pitr-restore.log; exit 1; }
CLONE_MARKER="$(DK_DB_NAME=data_khaos_pitr dk_q "SELECT COUNT(*) FROM query_history WHERE sql_text LIKE '%$MARKER%'")"
[ "${CLONE_MARKER:-0}" -ge 1 ] && ok "克隆库含标记（binlog 重放生效）" || bad "克隆库缺标记"
CLONE_COUNT="$(DK_DB_NAME=data_khaos_pitr dk_q 'SELECT COUNT(*) FROM query_history')"
ok "源/克隆 query_history：$AFTER_SRC / $CLONE_COUNT"

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
echo "RPO 口径：基线之后的增量由 binlog 补齐；窗口 = 两次位点之间的间隔。"
[ "$FAIL" -eq 0 ]
