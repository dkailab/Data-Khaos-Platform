#!/usr/bin/env bash
# BI 专用数据库账号：仅授予 data_khaos_bi 的读写权限
#
# 用法：
#   scripts/bi-db-account.sh                 # 创建/核对账号并授权
#   scripts/bi-db-account.sh --check         # 只验证，不修改
#
# 环境变量：
#   DK_MYSQL_CONTAINER 管理库所在容器，默认 dk-bi-mysql（PaaS 源库用 dk-mysql）
#   DK_DB_NAME          BI 库名，默认 data_khaos_bi
#   DK_DB_USER          BI 应用账号，默认 bi_app
#   DK_DB_PASS          应用账号密码，默认 bi_app_pwd_change_me（生产必须通过环境变量覆盖）
#   DK_DB_ROOT_PASSWORD root 密码，默认 root123456
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/dk-mysql.sh
source "$ROOT/scripts/lib/dk-mysql.sh"

export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-bi-mysql}"
export DK_DB_NAME="${BI_DB_NAME:-data_khaos_bi}"
APP_USER="${BI_DB_USER:-bi_app}"
APP_PASS="${BI_DB_PASSWORD:-bi_app_pwd_change_me}"

CHECK_ONLY=0
[ "${1:-}" = "--check" ] && CHECK_ONLY=1

echo "== BI 数据库账号 =="
echo "   管理容器: $DK_MYSQL_CONTAINER"
echo "   目标库:   $DK_DB_NAME"
echo "   应用账号: $APP_USER"

if ! dk_use_container && [ -z "${DK_DB_HOST:-}" ]; then
  echo "找不到容器 ${DK_MYSQL_CONTAINER}，且未设置 DK_DB_HOST" >&2
  exit 1
fi

if [ "$CHECK_ONLY" = 0 ]; then
  dk_sql - <<SQL
CREATE USER IF NOT EXISTS '$APP_USER'@'%' IDENTIFIED BY '$APP_PASS';
ALTER USER '$APP_USER'@'%' IDENTIFIED BY '$APP_PASS';
GRANT SELECT, INSERT, UPDATE, DELETE ON \`$DK_DB_NAME\`.* TO '$APP_USER'@'%';
FLUSH PRIVILEGES;
SQL
  [ $? -eq 0 ] || { echo "授权失败" >&2; exit 1; }
  echo "   已授权: $DK_DB_NAME.* -> SELECT/INSERT/UPDATE/DELETE（其它库不可见）"
fi

# 用应用账号自验：能看到几张表、是否泄漏其它库
SAVE_USER="${DK_DB_USER:-root}" SAVE_PASS="${DK_DB_PASS:-root123456}"
export DK_DB_USER="$APP_USER" DK_DB_PASS="$APP_PASS"
tables=$(dk_q "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$DK_DB_NAME';" 2>/dev/null)
visible=$(dk_q "SELECT GROUP_CONCAT(schema_name ORDER BY schema_name) FROM information_schema.schemata;" 2>/dev/null)
export DK_DB_USER="$SAVE_USER" DK_DB_PASS="$SAVE_PASS"

echo "   应用账号可见表数: ${tables:-0}"
echo "   应用账号可见库:   ${visible:-未知}"
# 精确匹配 schema 名，避免 data_khaos_bi 被误判成 PaaS 库
case ",${visible:-}," in
  *,data_khaos,*) echo "警告：应用账号仍能看到 PaaS 库 data_khaos，请检查授权" >&2; exit 1 ;;
esac
if [ "${tables:-0}" -eq 0 ]; then
  echo "   提示：目标库还没有表，先执行 BI 迁移（scripts/bi-upgrade.sh 或 bi-cutover.sh）"
fi
echo "   PASS"
