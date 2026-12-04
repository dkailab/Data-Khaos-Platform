#!/usr/bin/env bash
# BI 升级：备份 → 执行 BI 迁移 → 校验 → （可选）重启 BI 服务
#
# 用法：
#   scripts/bi-upgrade.sh                # 备份并迁移，不重启
#   scripts/bi-upgrade.sh --restart      # 迁移后重启 dk-visual
#   scripts/bi-upgrade.sh --dry-run      # 只看将要执行的迁移
#
# 环境变量：
#   DK_MYSQL_CONTAINER BI 库容器，默认 dk-bi-mysql
#   DK_DB_NAME         BI 库名，默认 data_khaos_bi
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE="$ROOT/docker/docker-compose.yml"
BI_COMPOSE="$ROOT/docker/docker-compose.bi.yml"
export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-bi-mysql}"
export DK_DB_NAME="${DK_DB_NAME:-${BI_DB_NAME:-data_khaos_bi}}"

RESTART=0
DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --restart) RESTART=1; shift ;;
    --dry-run) DRY=1; shift ;;
    -h|--help) sed -n '2,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

echo "== BI 升级（$DK_DB_NAME @ ${DK_MYSQL_CONTAINER}）=="

echo "-- 1/4 备份 --"
bash "$ROOT/scripts/bi-backup.sh" || { echo "备份失败，已中止升级" >&2; exit 1; }

echo "-- 2/4 迁移 --"
if [ "$DRY" = 1 ]; then
  DK_MIGRATIONS="$ROOT/db/migrations.bi.tsv" bash "$ROOT/scripts/db-migrate.sh" apply --phase bi --dry-run
else
  DK_MIGRATIONS="$ROOT/db/migrations.bi.tsv" bash "$ROOT/scripts/db-migrate.sh" apply --phase bi || { echo "迁移失败，请用 scripts/bi-rollback.sh 回退" >&2; exit 1; }
fi

echo "-- 3/4 校验 --"
DK_MIGRATIONS="$ROOT/db/migrations.bi.tsv" bash "$ROOT/scripts/db-migrate.sh" verify

echo "-- 4/4 重启 --"
if [ "$RESTART" = 1 ] && [ "$DRY" = 0 ]; then
  docker compose -f "$COMPOSE" -f "$BI_COMPOSE" --profile visual up -d --no-deps visual
  echo "   已重新拉起 dk-visual"
else
  echo "   跳过（未指定 --restart 或处于 dry-run）"
fi
echo "   PASS"
