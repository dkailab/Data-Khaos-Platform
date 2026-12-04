#!/usr/bin/env bash
# BIChat 专用数据库账号：仅授予 data_khaos_chat 的读写权限
#
# 用法：
#   scripts/chat-db-account.sh                 # 创建/核对账号并授权
#   scripts/chat-db-account.sh --check         # 只验证，不修改
#
# 环境变量：
#   DK_MYSQL_CONTAINER 默认 dk-mysql（独立库在共享实例内，schema+账号隔离）
#   CHAT_DB_NAME       默认 data_khaos_chat
#   CHAT_DB_USER       默认 chat_app
#   CHAT_DB_PASSWORD   默认 chat_app_pwd_change_me
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/dk-mysql.sh
source "$ROOT/scripts/lib/dk-mysql.sh"
# shellcheck source=lib/dk-account.sh
source "$ROOT/scripts/lib/dk-account.sh"

export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-mysql}"
DB="${CHAT_DB_NAME:-data_khaos_chat}"
USER_NAME="${CHAT_DB_USER:-chat_app}"
PASSWORD="${CHAT_DB_PASSWORD:-chat_app_pwd_change_me}"

CHECK_ONLY=""
[ "${1:-}" = "--check" ] && CHECK_ONLY="--check"

echo "== BIChat 数据库账号 =="
dk_account_ensure "$DK_MYSQL_CONTAINER" "$DB" "$USER_NAME" "$PASSWORD" ${CHECK_ONLY}
