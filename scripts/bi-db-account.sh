#!/usr/bin/env bash
# BI 专用数据库账号：仅授予 data_khaos_bi 的读写权限
#
# 用法：
#   scripts/bi-db-account.sh                 # 创建/核对账号并授权
#   scripts/bi-db-account.sh --check         # 只验证，不修改
#
# 环境变量：
#   DK_MYSQL_CONTAINER 管理库所在容器，默认 dk-bi-mysql
#   DK_DB_NAME          BI 库名，默认 data_khaos_bi
#   DK_DB_USER          BI 应用账号，默认 bi_app
#   DK_DB_PASS          应用账号密码，默认 bi_app_pwd_change_me
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/dk-mysql.sh
source "$ROOT/scripts/lib/dk-mysql.sh"
# shellcheck source=lib/dk-account.sh
source "$ROOT/scripts/lib/dk-account.sh"

export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-bi-mysql}"
DB="${BI_DB_NAME:-data_khaos_bi}"
USER_NAME="${BI_DB_USER:-bi_app}"
PASSWORD="${BI_DB_PASSWORD:-bi_app_pwd_change_me}"

CHECK_ONLY=""
[ "${1:-}" = "--check" ] && CHECK_ONLY="--check"

echo "== BI 数据库账号 =="
dk_account_ensure "$DK_MYSQL_CONTAINER" "$DB" "$USER_NAME" "$PASSWORD" ${CHECK_ONLY}
