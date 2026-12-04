#!/usr/bin/env bash
# 停止 BI 独立栈（默认保留数据卷；--volumes 连同 BI 库一起删除）
#
# 用法：
#   scripts/bi-down.sh
#   scripts/bi-down.sh --volumes
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE="$ROOT/docker/docker-compose.bi.yml"

if [ "${1:-}" = "--volumes" ]; then
  docker compose -f "$COMPOSE" down --volumes
  echo "已停止并删除 BI 数据卷（data_khaos_bi-mysql-data）"
elif [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  sed -n '2,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
else
  docker compose -f "$COMPOSE" down
  echo "已停止 BI 栈（数据卷保留）"
fi
