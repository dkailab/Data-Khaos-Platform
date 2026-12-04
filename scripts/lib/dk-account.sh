#!/usr/bin/env bash
# Data Khaos 脚本共享库：专用数据库账号（最小授权）
#
# 被 source 时使用。约定同 lib/dk-mysql.sh：容器优先，密码走 MYSQL_PWD。

# dk_account_ensure <container> <db> <user> <pass> [--check]
dk_account_ensure() {
  local container="$1" db="$2" user="$3" pass="$4" mode="${5:-}"
  if [ "$mode" != "--check" ]; then
    DK_MYSQL_CONTAINER="$container" DK_DB_USER=root DK_DB_PASS="${DK_DB_ROOT_PASSWORD:-root123456}" \
      dk_sql - <<SQL || return 1
CREATE USER IF NOT EXISTS '$user'@'%' IDENTIFIED BY '$pass';
ALTER USER '$user'@'%' IDENTIFIED BY '$pass';
GRANT SELECT, INSERT, UPDATE, DELETE ON \`$db\`.* TO '$user'@'%';
FLUSH PRIVILEGES;
SQL
  fi
  local tables visible
  tables="$(DK_MYSQL_CONTAINER="$container" DK_DB_NAME="$db" DK_DB_USER="$user" DK_DB_PASS="$pass" dk_q \
    "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$db';" 2>/dev/null)"
  visible="$(DK_MYSQL_CONTAINER="$container" DK_DB_NAME="$db" DK_DB_USER="$user" DK_DB_PASS="$pass" dk_q \
    "SELECT GROUP_CONCAT(schema_name ORDER BY schema_name) FROM information_schema.schemata;" 2>/dev/null)"
  echo "    $db @ $container 账号 $user"
  echo "    可见表数: ${tables:-0}"
  echo "    可见库:   ${visible:-未知}"
  case ",${visible:-}," in
    *,data_khaos,*) [ "$db" = data_khaos ] || { echo "警告：账号仍能看到 PaaS 库 data_khaos" >&2; return 1; } ;;
  esac
  if [ "${tables:-0}" -eq 0 ]; then
    echo "    提示：目标库还没有表，先执行对应迁移"
  fi
  echo "    PASS"
}
