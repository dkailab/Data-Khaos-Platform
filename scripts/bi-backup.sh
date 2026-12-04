#!/usr/bin/env bash
# BI 库备份：整库逻辑备份 + 表行数快照（回退时用于比对）
#
# 用法：
#   scripts/bi-backup.sh                        # 备份到 backups/<db>-<时间戳>.sql.gz
#   scripts/bi-backup.sh --file /path/x.sql.gz
#   scripts/bi-backup.sh --keep 3               # 仅保留最近 3 份
#
# 环境变量：
#   DK_MYSQL_CONTAINER 默认 dk-bi-mysql；备份 PaaS 源库时传 --container dk-mysql
#   DK_DB_NAME         默认 data_khaos_bi
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/dk-mysql.sh
source "$ROOT/scripts/lib/dk-mysql.sh"

export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-bi-mysql}"
export DK_DB_NAME="${DK_DB_NAME:-${BI_DB_NAME:-data_khaos_bi}}"
BACKUP_DIR="${BI_BACKUP_DIR:-$ROOT/backups}"
KEEP="${BI_BACKUP_KEEP:-7}"
FILE=""
GZIP=1

while [ $# -gt 0 ]; do
  case "$1" in
    --db)      export DK_DB_NAME="$2"; shift 2 ;;
    --container) export DK_MYSQL_CONTAINER="$2"; shift 2 ;;
    --file)    FILE="$2"; shift 2 ;;
    --keep)    KEEP="$2"; shift 2 ;;
    --no-gzip) GZIP=0; shift ;;
    -h|--help) sed -n '2,16p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

mkdir -p "$BACKUP_DIR"
TS="$(date +%Y%m%d-%H%M%S)"
if [ -z "$FILE" ]; then
  if [ "$GZIP" = 1 ]; then FILE="$BACKUP_DIR/$DK_DB_NAME-$TS.sql.gz"; else FILE="$BACKUP_DIR/$DK_DB_NAME-$TS.sql"; fi
fi

echo "== BI 备份 =="
echo "   容器: $DK_MYSQL_CONTAINER  库: $DK_DB_NAME"
echo "   文件: $FILE"

if ! dk_mysqldump "$DK_DB_NAME" > "$FILE.tmp"; then
  rm -f "$FILE.tmp"; echo "备份失败" >&2; exit 1
fi
if [ "$GZIP" = 1 ]; then gzip -f "$FILE.tmp"; mv "$FILE.tmp.gz" "$FILE"; else mv "$FILE.tmp" "$FILE"; fi

# 行数快照，回退/切换后逐表比对
COUNTS="${FILE}.counts.tsv"
: > "$COUNTS"
for t in "${DK_BI_TABLES[@]}"; do
  printf '%s\t%s\n' "$t" "$(dk_count "$t")" >> "$COUNTS"
done
sha="$(shasum -a 256 "$FILE" 2>/dev/null | cut -d' ' -f1 || sha256sum "$FILE" | cut -d' ' -f1)"
size="$(wc -c < "$FILE" | tr -d ' ')"

echo "   大小: $size 字节  SHA256: $sha"
echo "   行数快照: $COUNTS"
echo "$sha  $FILE" > "${FILE}.sha256"

# 保留策略：同一库只留最近 KEEP 份（bash 3.2 兼容，不用 mapfile）
total=0
while IFS= read -r f; do total=$((total + 1)); done < <(ls -1 "$BACKUP_DIR/$DK_DB_NAME"-*.sql.gz 2>/dev/null | sort)
if [ "$total" -gt "$KEEP" ]; then
  n=$((total - KEEP))
  i=0
  while IFS= read -r f; do
    [ "$i" -lt "$n" ] && rm -f "$f"
    i=$((i + 1))
  done < <(ls -1 "$BACKUP_DIR/$DK_DB_NAME"-*.sql.gz 2>/dev/null | sort)
  echo "   清理旧备份: 保留最近 $KEEP 份"
fi
echo "   PASS"
