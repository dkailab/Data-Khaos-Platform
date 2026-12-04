#!/usr/bin/env bash
# BI 版本回退：把 BI 库恢复到最后一次（或指定）备份，并逐表比对行数
#
# 用法：
#   scripts/bi-rollback.sh                     # 用最近一份备份，需交互确认
#   scripts/bi-rollback.sh --file backups/xxx.sql.gz --yes
#   scripts/bi-rollback.sh --dry-run           # 只显示将恢复的文件与当前差异
#
# 写入边界：恢复期间先停 dk-visual（BI 版与主栈共用同一容器），避免边读边写。
# 切换回滚（BI -> PaaS 源库）另有补录路径：scripts/bi-cutover.sh --sync-back
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/dk-mysql.sh
source "$ROOT/scripts/lib/dk-mysql.sh"
COMPOSE="$ROOT/docker/docker-compose.yml"
BI_COMPOSE="$ROOT/docker/docker-compose.bi.yml"
export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-bi-mysql}"
export DK_DB_NAME="${DK_DB_NAME:-${BI_DB_NAME:-data_khaos_bi}}"
BACKUP_DIR="${BI_BACKUP_DIR:-$ROOT/backups}"

FILE=""
YES=0
DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --file) FILE="$2"; shift 2 ;;
    --yes)  YES=1; shift ;;
    --dry-run) DRY=1; shift ;;
    -h|--help) sed -n '2,13p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$FILE" ]; then
  FILE="$(ls -1t "$BACKUP_DIR/$DK_DB_NAME"-*.sql.gz 2>/dev/null | head -1 || true)"
fi
[ -n "$FILE" ] && [ -f "$FILE" ] || { echo "找不到备份文件（$BACKUP_DIR/$DK_DB_NAME-*.sql.gz）" >&2; exit 1; }

echo "== BI 回退 =="
echo "   目标库: $DK_DB_NAME @ $DK_MYSQL_CONTAINER"
echo "   备份:   $FILE"

COUNTS="${FILE}.counts.tsv"
if [ "$DRY" = 0 ] && [ "$YES" = 0 ]; then
  read -r -p "   将清空 $DK_DB_NAME 并恢复该备份，输入 yes 继续: " ans
  [ "$ans" = "yes" ] || { echo "已取消"; exit 1; }
fi
[ "$DRY" = 1 ] && { echo "   dry-run：跳过实际恢复"; exit 0; }

echo "-- 停止 BI 写入 --"
docker compose -f "$COMPOSE" -f "$BI_COMPOSE" --profile visual stop visual >/dev/null 2>&1 || true

echo "-- 重建并恢复 --"
dk_sql - -e "DROP DATABASE IF EXISTS \`$DK_DB_NAME\`; CREATE DATABASE \`$DK_DB_NAME\` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;" || exit 1
gzip -dc "$FILE" | dk_sql "$DK_DB_NAME" || { echo "恢复失败" >&2; exit 1; }

echo "-- 行数比对 --"
fail=0
if [ -f "$COUNTS" ]; then
  while IFS=$'\t' read -r t expect; do
    actual="$(dk_count "$t")"
    if [ "$expect" = "$actual" ]; then
      printf '   \033[32m✓\033[0m %-28s %s\n' "$t" "$actual"
    else
      printf '   \033[31m✗\033[0m %-28s 期望=%s 实际=%s\n' "$t" "$expect" "$actual"
      fail=$((fail + 1))
    fi
  done < "$COUNTS"
else
  echo "   （备份没有行数快照，跳过逐表比对）"
fi

echo "-- 恢复 BI 服务 --"
docker compose -f "$COMPOSE" -f "$BI_COMPOSE" --profile visual up -d --no-deps visual
[ "$fail" -eq 0 ] && echo "   PASS" || { echo "   有 $fail 张表行数不一致" >&2; exit 1; }
