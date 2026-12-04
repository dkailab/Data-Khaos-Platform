#!/usr/bin/env bash
# Data Khaos 脚本共享库：MySQL 连接与 BI 表清单
#
# 被 source 时使用，不要直接执行。约定：
#   - 容器优先：指定 DK_MYSQL_CONTAINER（默认 dk-mysql）且容器在运行时走 docker exec；
#   - 否则用本机 mysql 客户端 + DK_DB_HOST/PORT/USER/PASS；
#   - 密码一律通过 MYSQL_PWD 传递，避免出现在命令行被 ps 看到。

# BI 服务自有表（visual 模块 @TableName）。portrait_* 是同一服务的运行时依赖。
DK_BI_TABLES=(
  portrait_tag_category
  portrait_tag
  portrait_user_tag
  visual_dashboard
  visual_dashboard_version
  visual_dashboard_item
  visual_board
  visual_dashboard_board
  visual_dataset
  visual_item_linkage
  visual_dashboard_template
  visual_adhoc_query
  visual_adhoc_history
)

dk_use_container() {
  [ -n "${DK_MYSQL_CONTAINER:-}" ] && command -v docker >/dev/null 2>&1 \
    && docker ps --format '{{.Names}}' 2>/dev/null | grep -qx "$DK_MYSQL_CONTAINER"
}

# dk_sql <dbname|-> [额外 mysql 参数...]  ← stdin 为 SQL
dk_sql() {
  local db="$1"; shift
  if dk_use_container; then
    if [ "$db" = "-" ]; then
      docker exec -i -e MYSQL_PWD="${DK_DB_PASS:-root123456}" "$DK_MYSQL_CONTAINER" \
        mysql --default-character-set=utf8mb4 -u"${DK_DB_USER:-root}" "$@"
    else
      docker exec -i -e MYSQL_PWD="${DK_DB_PASS:-root123456}" "$DK_MYSQL_CONTAINER" \
        mysql --default-character-set=utf8mb4 -u"${DK_DB_USER:-root}" "$@" "$db"
    fi
  else
    if [ "$db" = "-" ]; then
      MYSQL_PWD="${DK_DB_PASS:-root123456}" mysql --default-character-set=utf8mb4 \
        -h"${DK_DB_HOST:-127.0.0.1}" -P"${DK_DB_PORT:-3306}" -u"${DK_DB_USER:-root}" "$@"
    else
      MYSQL_PWD="${DK_DB_PASS:-root123456}" mysql --default-character-set=utf8mb4 \
        -h"${DK_DB_HOST:-127.0.0.1}" -P"${DK_DB_PORT:-3306}" -u"${DK_DB_USER:-root}" "$@" "$db"
    fi
  fi
}

# 执行查询并返回单值
dk_q() { dk_sql "${DK_DB_NAME:-data_khaos_bi}" -N -B -e "$1" < /dev/null; }

dk_count() { # <table>
  dk_q "SELECT COUNT(*) FROM \`$1\`;" 2>/dev/null
}

# 输出 mysqldump 到 stdout（容器内执行时用容器自身的 root 密码环境变量）
# 额外参数：dk_mysqldump <dbname> [--no-create-info --skip-extended-insert ...]
dk_mysqldump() { # <dbname> [mysqldump 参数...]
  local db="$1"; shift
  local extra=("$@")
  if dk_use_container; then
    docker exec -i "$DK_MYSQL_CONTAINER" sh -c \
      'MYSQL_PWD="${MYSQL_ROOT_PASSWORD:-'"${DK_DB_PASS:-root123456}"'}" exec mysqldump -uroot --default-character-set=utf8mb4 --single-transaction --routines --triggers "$@"' \
      mysqldump "$db" ${extra[@]+"${extra[@]}"}
  else
    MYSQL_PWD="${DK_DB_PASS:-root123456}" mysqldump --default-character-set=utf8mb4 \
      --single-transaction --routines --triggers \
      -h"${DK_DB_HOST:-127.0.0.1}" -P"${DK_DB_PORT:-3306}" -u"${DK_DB_USER:-root}" \
      "$db" ${extra[@]+"${extra[@]}"}
  fi
}
