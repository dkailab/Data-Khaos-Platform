#!/usr/bin/env bash
# BIChat 回退：恢复留痕库到最近（或指定）备份，并比对行数
#
# 用法：
#   scripts/chat-rollback.sh                    # 最近备份，交互确认
#   scripts/chat-rollback.sh --file backups/x.sql.gz --yes
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="$ROOT/docker/docker-compose.yml"
OVERLAY="$ROOT/docker/docker-compose.chat.yml"
source "$ROOT/scripts/lib/dk-mysql.sh"

export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-mysql}"
DB="${CHAT_DB_NAME:-data_khaos_chat}"
BACKUP_DIR="${BI_BACKUP_DIR:-$ROOT/backups}"

FILE=""
YES=0
DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --file) FILE="$2"; shift 2 ;;
    --yes) YES=1; shift ;;
    --dry-run) DRY=1; shift ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$FILE" ]; then
  FILE="$(ls -1t "$BACKUP_DIR/$DB"-*.sql.gz 2>/dev/null | head -1 || true)"
fi
[ -n "$FILE" ] && [ -f "$FILE" ] || { echo "找不到备份（$BACKUP_DIR/$DB-*.sql.gz）" >&2; exit 1; }

echo "== BIChat 回退 =="
echo "   目标库: $DB @ $DK_MYSQL_CONTAINER"
echo "   备份:   $FILE"

COUNTS="${FILE}.counts.tsv"
if [ "$DRY" = 0 ] && [ "$YES" = 0 ]; then
  read -r -p "   将清空 $DB 并恢复该备份，输入 yes 继续: " ans
  [ "$ans" = "yes" ] || { echo "已取消"; exit 1; }
fi
[ "$DRY" = 1 ] && { echo "   dry-run：跳过实际恢复"; exit 0; }

echo "-- 停止 BIChat 写入 --"
docker compose -f "$MAIN" -f "$OVERLAY" --profile chat stop chat >/dev/null 2>&1 || true

echo "-- 重建并恢复 --"
dk_sql - -e "DROP DATABASE IF EXISTS \`$DB\`; CREATE DATABASE \`$DB\` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;" || exit 1
gzip -dc "$FILE" | dk_sql "$DB" || { echo "恢复失败" >&2; exit 1; }

echo "-- 行数比对 --"
fail=0
expect="$(awk -F'\t' '$1=="chat_qa_record"{print $2}' "$COUNTS" 2>/dev/null)"
actual="$(DK_DB_NAME="$DB" dk_count chat_qa_record)"
if [ -n "$expect" ]; then
  if [ "$expect" = "$actual" ]; then
    printf '   \033[32m✓\033[0m chat_qa_record %s\n' "$actual"
  else
    printf '   \033[31m✗\033[0m chat_qa_record 期望=%s 实际=%s\n' "$expect" "$actual"
    fail=$((fail + 1))
  fi
else
  echo "   （无行数快照，跳过比对）"
fi

echo "-- 恢复服务 --"
docker compose -f "$MAIN" -f "$OVERLAY" --profile chat up -d --no-deps chat
[ "$fail" -eq 0 ] && echo "   PASS" || { echo "   行数不一致" >&2; exit 1; }
