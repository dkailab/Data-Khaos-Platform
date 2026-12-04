#!/usr/bin/env bash
# BIChat 升级：备份 -> 迁移 -> 校验 -> （可选）重启
#
# 用法：
#   scripts/chat-upgrade.sh --restart
#   scripts/chat-upgrade.sh --dry-run
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="$ROOT/docker/docker-compose.yml"
OVERLAY="$ROOT/docker/docker-compose.chat.yml"
export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-mysql}"
DB="${CHAT_DB_NAME:-data_khaos_chat}"

RESTART=0
DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --restart) RESTART=1; shift ;;
    --dry-run) DRY=1; shift ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

echo "== BIChat 升级（$DB @ ${DK_MYSQL_CONTAINER}）=="

echo "-- 1/4 备份 --"
bash "$ROOT/scripts/chat-backup.sh" || { echo "备份失败，已中止" >&2; exit 1; }

echo "-- 2/4 迁移 --"
if [ "$DRY" = 1 ]; then
  DK_DB_NAME="$DB" DK_MIGRATIONS="$ROOT/db/migrations.chat.tsv" \
    bash "$ROOT/scripts/db-migrate.sh" apply --phase chat --dry-run
else
  DK_DB_NAME="$DB" DK_MIGRATIONS="$ROOT/db/migrations.chat.tsv" \
    bash "$ROOT/scripts/db-migrate.sh" apply --phase chat || { echo "迁移失败，请用 scripts/chat-rollback.sh" >&2; exit 1; }
fi

echo "-- 3/4 校验 --"
DK_DB_NAME="$DB" DK_MIGRATIONS="$ROOT/db/migrations.chat.tsv" bash "$ROOT/scripts/db-migrate.sh" verify

echo "-- 4/4 重启 --"
if [ "$RESTART" = 1 ] && [ "$DRY" = 0 ]; then
  docker compose -f "$MAIN" -f "$OVERLAY" --profile chat up -d --no-deps chat
  echo "   已重新拉起 dk-chat"
else
  echo "   跳过（未指定 --restart 或 dry-run）"
fi
echo "   PASS"
