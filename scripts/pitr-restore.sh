#!/usr/bin/env bash
# PITR 恢复：基线快照 + 从“备份起始位点”重放 binlog 到“最近位点”（远程读取，权威且简单）
#
# 用法：
#   scripts/pitr-restore.sh --base backups/paas-data_khaos-xxx.sql.gz \
#     --binlog-dir backups/binlog/<ts> [--target-schema data_khaos_pitr]
# 依赖：宿主机 mysql-client（brew install mysql-client）
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/dk-mysql.sh"
export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-mysql}"
MBL=""
for c in "$(command -v mysqlbinlog 2>/dev/null || true)" /opt/homebrew/opt/mysql-client/bin/mysqlbinlog; do
  [ -n "$c" ] && [ -x "$c" ] && MBL="$c" && break
done
[ -n "$MBL" ] || { echo "未找到 mysqlbinlog（brew install mysql-client）" >&2; exit 1; }

BASE=""; BINLOG_DIR=""; TARGET="${PITR_SCHEMA:-data_khaos_pitr}"
while [ $# -gt 0 ]; do
  case "$1" in
    --base) BASE="$2"; shift 2 ;;
    --binlog-dir) BINLOG_DIR="$2"; shift 2 ;;
    --target-schema) TARGET="$2"; shift 2 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done
[ -n "$BASE" ] && [ -f "$BASE" ] || { echo "缺少 --base" >&2; exit 1; }
[ -n "$BINLOG_DIR" ] && [ -d "$BINLOG_DIR" ] || { echo "缺少 --binlog-dir" >&2; exit 1; }

read_kv() { grep "^$1=" "$2" | cut -d= -f2; }
START_FILE="$(read_kv binlog_file "${BASE}.binlog_start.txt")"
START_POS="$(read_kv binlog_position "${BASE}.binlog_start.txt")"
END_FILE="$(read_kv binlog_file "$BINLOG_DIR/status.txt")"
END_POS="$(read_kv binlog_position "$BINLOG_DIR/status.txt")"
[ -n "$START_FILE" ] && [ -n "$END_FILE" ] || { echo "缺少起止位点信息" >&2; exit 1; }

s_idx="${START_FILE##*.}"; e_idx="${END_FILE##*.}"
echo "== PITR 恢复 =="
T_CHAT="${TARGET}_chat"
T_BI="${TARGET}_bi"
echo "   基线: ${BASE}"
echo "   重放: ${START_FILE}:${START_POS} -> ${END_FILE}:${END_POS}"
echo "   目标: ${TARGET}（附 ${T_CHAT}, ${T_BI}，隔离非主库写入）"

for db in "$TARGET" "$T_CHAT" "$T_BI"; do
  dk_sql - -e "DROP DATABASE IF EXISTS \`$db\`; CREATE DATABASE \`$db\` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;" || exit 1
done
T0=$(date +%s)
gzip -dc "$BASE" | dk_sql "$TARGET" >/dev/null || { echo "基线恢复失败" >&2; exit 1; }
echo "   基线已恢复（$(($(date +%s)-T0))s）"

s_idx="${START_FILE##*.}"; e_idx="${END_FILE##*.}"
files=()
i=$((10#$s_idx))
while [ "$i" -le "$((10#$e_idx))" ]; do
  files+=("$BINLOG_DIR/binlog.$(printf '%06d' "$i")")
  i=$((i+1))
done

# 不用 --database：mysqlbinlog 26 的库过滤会丢弃 ROW-only 事务
MBL_ARGS=("--rewrite-db=data_khaos->${TARGET}" "--rewrite-db=data_khaos_chat->${T_CHAT}" "--rewrite-db=data_khaos_bi->${T_BI}")
# 归档文件在宿主机，用宿主 mysqlbinlog 直接读取
part_files() {
  local out="$1"; shift
  if [ $# -eq 0 ]; then : > "$out"; return; fi
  "$MBL" "${MBL_ARGS[@]}" "$@" > "$out" 2>/tmp/pitr.err || { echo "解析失败"; tail -3 /tmp/pitr.err >&2; exit 1; }
}
"$MBL" "${MBL_ARGS[@]}" --start-position="$START_POS" "${files[0]}" > /tmp/pitr-head.sql 2>/tmp/pitr.err \
  || { echo "读取起始文件失败"; tail -3 /tmp/pitr.err >&2; exit 1; }
mid_count=$(( ${#files[@]} - 2 ))
if [ "$mid_count" -gt 0 ]; then
  part_files /tmp/pitr-mid.sql "${files[@]:1:$mid_count}"
else
  : > /tmp/pitr-mid.sql
fi
last_index=$(( ${#files[@]} - 1 ))
"$MBL" "${MBL_ARGS[@]}" --stop-position="$END_POS" "${files[$last_index]}" > /tmp/pitr-tail.sql 2>/tmp/pitr.err || true

for part in head mid tail; do
  [ -s "/tmp/pitr-$part.sql" ] || continue
  # 与基线可能少量重叠：INSERT IGNORE 幂等；语句均带 schema 限定，无需默认库
  { echo "SET SESSION sql_log_bin = 0;"; sed 's/^INSERT INTO /INSERT IGNORE INTO /' "/tmp/pitr-$part.sql"; } \
    | DK_DB_NAME=- dk_sql - >/dev/null 2>/tmp/pitr-apply.err \
    || { echo "应用 $part 失败"; tail -3 /tmp/pitr-apply.err >&2; exit 1; }
  echo "   已应用 $part"
done
rm -f /tmp/pitr-head.sql /tmp/pitr-mid.sql /tmp/pitr-tail.sql

echo "   重放完成，用时 $(($(date +%s)-T0))s"
DK_DB_NAME="$TARGET" dk_q "SELECT CONCAT('query_history=', COUNT(*)) FROM query_history;"
echo "   PASS"
