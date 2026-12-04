#!/usr/bin/env bash
# 停止 BIChat（保留独立留痕库与数据）
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="$ROOT/docker/docker-compose.yml"
OVERLAY="$ROOT/docker/docker-compose.chat.yml"

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  sed -n '2,3p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
elif [ "${1:-}" != "" ]; then
  echo "未知参数: $1" >&2; exit 2
else
  docker compose -f "$MAIN" -f "$OVERLAY" --profile chat stop chat
  echo "BIChat 已停止；恢复：bash scripts/chat-up.sh"
  echo "组合模式（留痕写主库）改为：bash scripts/paas-up.sh --with-chat"
fi
