#!/usr/bin/env bash
# 停止跨域治理服务（保留数据）
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  sed -n '2,3p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
elif [ "${1:-}" != "" ]; then
  echo "未知参数: $1" >&2; exit 2
else
  docker compose -f "$ROOT/docker/docker-compose.yml" --profile gov stop gov
  echo "跨域治理已停止；启动：bash scripts/gov-up.sh"
fi
