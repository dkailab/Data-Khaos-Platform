#!/usr/bin/env bash
# BIChat 留痕库备份（独立 schema 的逻辑备份 + 行数快照）
#
# 用法：
#   scripts/chat-backup.sh                 # backups/data_khaos_chat-<时间戳>.sql.gz
#   scripts/chat-backup.sh --keep 3
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/dk-mysql.sh"

export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-mysql}"
DB="${CHAT_DB_NAME:-data_khaos_chat}"
BACKUP_DIR="${BI_BACKUP_DIR:-$ROOT/backups}"
KEEP="${BI_BACKUP_KEEP:-7}"
FILE=""

while [ $# -gt 0 ]; do
  case "$1" in
    --db)   DB="$2"; shift 2 ;;
    --file) FILE="$2"; shift 2 ;;
    --keep) KEEP="$2"; shift 2 ;;
    -h|--help) sed -n '2,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

mkdir -p "$BACKUP_DIR"
TS="$(date +%Y%m%d-%H%M%S)"
[ -z "$FILE" ] && FILE="$BACKUP_DIR/$DB-$TS.sql.gz"

echo "== BIChat 备份 =="
echo "   库: $DB @ $DK_MYSQL_CONTAINER"
echo "   文件: $FILE"
dk_mysqldump "$DB" > "$FILE.tmp" || { rm -f "$FILE.tmp"; echo "备份失败" >&2; exit 1; }
gzip -f "$FILE.tmp" && mv "$FILE.tmp.gz" "$FILE"

COUNTS="${FILE}.counts.tsv"
printf 'chat_qa_record\t%s\n' "$(DK_DB_NAME="$DB" dk_count chat_qa_record)" > "$COUNTS"
sha="$(shasum -a 256 "$FILE" 2>/dev/null | cut -d' ' -f1 || sha256sum "$FILE" | cut -d' ' -f1)"
echo "   大小: $(wc -c < "$FILE" | tr -d ' ') 字节  SHA256: $sha"
echo "   行数快照: $COUNTS"
echo "$sha  $FILE" > "${FILE}.sha256"

total=0
while IFS= read -r f; do total=$((total + 1)); done < <(ls -1 "$BACKUP_DIR/$DB"-*.sql.gz 2>/dev/null | sort)
if [ "$total" -gt "$KEEP" ]; then
  i=0; n=$((total - KEEP))
  while IFS= read -r f; do [ "$i" -lt "$n" ] && rm -f "$f"; i=$((i + 1)); done \
    < <(ls -1 "$BACKUP_DIR/$DB"-*.sql.gz 2>/dev/null | sort)
  echo "   清理旧备份: 保留最近 $KEEP 份"
fi
echo "   PASS"
