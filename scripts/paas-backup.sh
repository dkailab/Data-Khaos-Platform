#!/usr/bin/env bash
# PaaS 管理库与数据分区逻辑备份（含必要配置、权限、发布与审计）
#
# 备份内容：整个 data_khaos 的逻辑快照 + 关键表行数快照 + schema_version 清单。
# 恢复：scripts/paas-restore.sh --from <本脚本产物>
#
# 用法：
#   scripts/paas-backup.sh                    # backups/paas-data_khaos-<时间戳>.sql.gz
#   scripts/paas-backup.sh --keep 7
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/dk-mysql.sh"

export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-mysql}"
DB="${PAAS_DB_NAME:-data_khaos}"
BACKUP_DIR="${PAAS_BACKUP_DIR:-$ROOT/backups}"
KEEP="${PAAS_BACKUP_KEEP:-7}"
FILE=""
T0=$(date +%s)

while [ $# -gt 0 ]; do
  case "$1" in
    --db)   DB="$2"; shift 2 ;;
    --file) FILE="$2"; shift 2 ;;
    --keep) KEEP="$2"; shift 2 ;;
    -h|--help) sed -n '2,10p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

mkdir -p "$BACKUP_DIR"
TS="$(date +%Y%m%d-%H%M%S)"
[ -z "$FILE" ] && FILE="$BACKUP_DIR/paas-$DB-$TS.sql.gz"

echo "== PaaS 备份 =="
echo "   源: $DB @ $DK_MYSQL_CONTAINER"
echo "   开始: $(date '+%F %T')  目标: $FILE"

# 备份起始位点：PITR 从这个位置重放增量
START_STATUS="$(dk_q 'SHOW MASTER STATUS' 2>/dev/null)"
START_FILE="$(printf '%s' "$START_STATUS" | awk '{print $1}')"
START_POS="$(printf '%s' "$START_STATUS" | awk '{print $2}')"
cat > "${FILE}.binlog_start.txt" <<EOS
binlog_file=$START_FILE
binlog_position=$START_POS
snapshot_at=$(date '+%F %T')
schema=$DB
EOS
echo "   起始位点: ${START_FILE}:${START_POS}"

dk_mysqldump "$DB" > "$FILE.tmp" || { rm -f "$FILE.tmp"; echo "备份失败" >&2; exit 1; }
gzip -f "$FILE.tmp" && mv "$FILE.tmp.gz" "$FILE"

COUNTS="${FILE}.counts.tsv"
: > "$COUNTS"
for t in sg_project_group sg_project_group_member sys_user sys_user_role ds_pr2_project_user_grant \
         pipeline_partition_publication pr2_ads_region_gmv mart_metric mart_chat_query \
         query_history warehouse_api_call_audit workflow_run workflow_def; do
  printf '%s\t%s\n' "$t" "$(DK_DB_NAME="$DB" dk_count "$t" 2>/dev/null || echo NA)" >> "$COUNTS"
done
SCHEMA_VERSIONS="$(DK_DB_NAME="$DB" dk_q 'SELECT CONCAT(version,"|",phase,"|",filename,"|",applied_at) FROM schema_version ORDER BY applied_at, version;' 2>/dev/null)"
printf '%s\n' "$SCHEMA_VERSIONS" > "${FILE}.schema_version.txt"

sha="$(shasum -a 256 "$FILE" 2>/dev/null | cut -d' ' -f1 || sha256sum "$FILE" | cut -d' ' -f1)"
size="$(wc -c < "$FILE" | tr -d ' ')"
elapsed=$(( $(date +%s) - T0 ))
echo "   大小: $size 字节  用时: ${elapsed}s  SHA256: $sha"
echo "   行数快照: $COUNTS"
echo "   迁移清单: ${FILE}.schema_version.txt"
echo "$sha  $FILE" > "${FILE}.sha256"

total=0
while IFS= read -r f; do total=$((total + 1)); done < <(ls -1 "$BACKUP_DIR/paas-$DB"-*.sql.gz 2>/dev/null | sort)
if [ "$total" -gt "$KEEP" ]; then
  i=0; n=$((total - KEEP))
  while IFS= read -r f; do [ "$i" -lt "$n" ] && rm -f "$f"; i=$((i + 1)); done \
    < <(ls -1 "$BACKUP_DIR/paas-$DB"-*.sql.gz 2>/dev/null | sort)
  echo "   清理旧备份: 保留最近 $KEEP 份"
fi
echo "   PASS（${elapsed}s）"
