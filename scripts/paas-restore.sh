#!/usr/bin/env bash
# PaaS 管理库恢复演练：把备份恢复到独立 schema，验证发布、权限、计划与审计可查
#
# 用法：
#   scripts/paas-restore.sh                          # 用最近一份 paas-*.sql.gz
#   scripts/paas-restore.sh --from backups/paas-data_khaos-<ts>.sql.gz
#   scripts/paas-restore.sh --target-schema data_khaos_dr
#
# 安全：默认禁止恢复到源库；如需覆盖线上库必须显式 --allow-same-db。
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/dk-mysql.sh"

export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-mysql}"
SOURCE_DB="${PAAS_DB_NAME:-data_khaos}"
BACKUP_DIR="${PAAS_BACKUP_DIR:-$ROOT/backups}"
TARGET="${RESTORE_SCHEMA:-data_khaos_restore}"
FILE=""
ALLOW_SAME=0
T0=$(date +%s)

while [ $# -gt 0 ]; do
  case "$1" in
    --from) FILE="$2"; shift 2 ;;
    --target-schema) TARGET="$2"; shift 2 ;;
    --allow-same-db) ALLOW_SAME=1; shift ;;
    -h|--help) sed -n '2,9p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$FILE" ]; then
  FILE="$(ls -1t "$BACKUP_DIR/paas-$SOURCE_DB"-*.sql.gz 2>/dev/null | head -1 || true)"
fi
[ -n "$FILE" ] && [ -f "$FILE" ] || { echo "找不到备份（$BACKUP_DIR/paas-$SOURCE_DB-*.sql.gz）" >&2; exit 1; }
if [ "$TARGET" = "$SOURCE_DB" ] && [ "$ALLOW_SAME" = 0 ]; then
  echo "拒绝恢复覆盖源库 ${SOURCE_DB}（需要 --allow-same-db）" >&2; exit 1
fi

echo "== PaaS 恢复演练 =="
echo "   备份: $FILE"
echo "   目标: $TARGET @ $DK_MYSQL_CONTAINER"
echo "   开始: $(date '+%F %T')"

# 演练默认重建目标库，保证可重复执行
dk_sql - -e "DROP DATABASE IF EXISTS \`$TARGET\`; CREATE DATABASE \`$TARGET\` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;" || exit 1
gzip -dc "$FILE" | dk_sql "$TARGET" >/dev/null || { echo "恢复失败" >&2; exit 1; }
R_TIME=$(( $(date +%s) - T0 ))
echo "   恢复用时: ${R_TIME}s"

PASS=0; FAIL=0
check() { # <label> <expected> <actual>
  if [ "$2" = "$3" ]; then PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %-34s %s\n' "$1" "$3";
  else FAIL=$((FAIL+1)); printf '   \033[31m✗\033[0m %-34s 期望=%s 实际=%s\n' "$1" "$2" "$3"; fi
}

q() { DK_DB_NAME="$TARGET" dk_q "$1" 2>/dev/null; }

echo "-- 业务日与分区金额 --"
check "2026-11-17 ADS 总额" "359.50" "$(q 'SELECT CAST(SUM(gmv) AS DECIMAL(18,2)) FROM pr2_ads_region_gmv WHERE stat_date="2026-11-17";')"
check "2026-11-18 ADS 总额" "648.00" "$(q 'SELECT CAST(SUM(gmv) AS DECIMAL(18,2)) FROM pr2_ads_region_gmv WHERE stat_date="2026-11-18";')"

echo "-- 权限与配置 --"
check "项目组数量" "4" "$(q 'SELECT COUNT(*) FROM sg_project_group;')"
check "lisi 的 pg_001 授权行" "pgm_002" "$(q "SELECT id FROM sg_project_group_member WHERE user_id='pg_user_002' AND project_group_id='pg_001';")"
check "问数登记（region_gmv）" "cq_pr2_region_gmv" "$(q "SELECT id FROM mart_chat_query WHERE metric_code='region_gmv';")"

echo "-- 发布与审计可按业务日查询 --"
pub_cnt="$(q "SELECT COUNT(*) FROM pipeline_partition_publication WHERE biz_date='2026-11-18' AND published_at IS NOT NULL;")"
[ "${pub_cnt:-0}" -ge 1 ] && pub_ok=1 || pub_ok=0
check "已发布记录（18 日，>=1）" "1" "$pub_ok"
AUDIT="$(q 'SELECT COUNT(*) FROM warehouse_api_call_audit;')"
[ "${AUDIT:-0}" -gt 0 ] && ok_audit=1 || ok_audit=0
check "调用审计可查（>0）" "1" "$ok_audit"

echo "-- 迁移清单一致性 --"
SNAP="$(ls -1t "${FILE}.schema_version.txt" 2>/dev/null | head -1)"
SRC_COUNT="$(grep -c . "$SNAP" 2>/dev/null)"
[ -z "$SRC_COUNT" ] && SRC_COUNT=0
DST_COUNT="$(q 'SELECT COUNT(*) FROM schema_version;' 2>/dev/null)"
check "迁移清单条目数" "${SRC_COUNT:-NA}" "${DST_COUNT:-NA}"
check "最新迁移 049 已登记" "1" "$(q "SELECT COUNT(*) FROM schema_version WHERE version='049';" 2>/dev/null)"

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
echo "恢复窗口说明：逻辑备份为快照时间点（$(stat -f '%Sm' -t '%F %T' "$FILE")），"
echo "            丢失窗口取决于备份频率；当前演练未开启 binlog 增量，需另行接入。"
[ "$FAIL" -eq 0 ]
