#!/usr/bin/env bash
# BIChat 一键启动：建独立留痕库 -> 专用账号 -> 迁移 -> 用主栈容器切到该库 -> 冒烟
#
# 用法：
#   scripts/chat-up.sh              # 独立留痕库 data_khaos_chat
#   scripts/chat-up.sh --no-build   # 复用已有镜像
#   scripts/chat-up.sh --no-smoke   # 跳过冒烟
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="$ROOT/docker/docker-compose.yml"
OVERLAY="$ROOT/docker/docker-compose.chat.yml"
source "$ROOT/scripts/lib/dk-mysql.sh"

export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-mysql}"
DB="${CHAT_DB_NAME:-data_khaos_chat}"

DO_BUILD=1
DO_SMOKE=1
while [ $# -gt 0 ]; do
  case "$1" in
    --no-build) DO_BUILD=0; shift ;;
    --no-smoke) DO_SMOKE=0; shift ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

info() { printf '\033[36m[ %s ]\033[0m %s\n' "$1" "$2"; }
die()  { printf '\033[31m  ✗ %s\033[0m\n' "$*" >&2; exit 1; }

compose() { docker compose -f "$MAIN" -f "$OVERLAY" --profile chat "$@"; }

info CHECK "检查依赖"
command -v docker >/dev/null 2>&1 || die "未找到 docker"
docker info >/dev/null 2>&1 || die "docker daemon 不可用"

info DB "创建 BIChat 独立留痕库"
dk_sql - -e "CREATE DATABASE IF NOT EXISTS \`$DB\` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;" \
  || die "建库失败"
echo "    $DB @ $DK_MYSQL_CONTAINER"

info ACCOUNT "创建专用账号"
bash "$ROOT/scripts/chat-db-account.sh" || die "账号初始化失败"

info MIGRATE "执行 BIChat 迁移"
DK_DB_NAME="$DB" DK_MIGRATIONS="$ROOT/db/migrations.chat.tsv" \
  bash "$ROOT/scripts/db-migrate.sh" apply --phase chat || die "迁移失败"

info BUILD "构建 BIChat 镜像"
if [ "$DO_BUILD" = 1 ]; then
  compose build chat || die "构建失败"
else
  echo "    跳过（--no-build）"
fi

info APP "启动 BIChat"
compose up -d --force-recreate chat || die "启动失败"
started=0
for i in $(seq 1 "${DK_TIMEOUT:-180}"); do
  if (exec 3<>"/dev/tcp/127.0.0.1/${CHAT_PORT:-8090}") 2>/dev/null; then
    logs="$(compose logs chat 2>/dev/null || true)"
    case "$logs" in *"Started ChatApplication"*) started=1; break ;; esac
  fi
  sleep 1
done
[ "$started" = 1 ] || die "BIChat 未在 ${DK_TIMEOUT:-180}s 内启动"
echo "    Started ChatApplication"

if [ "$DO_SMOKE" = 1 ]; then
  info SMOKE "问数登记接口冒烟"
  BASE="${BI_GATEWAY:-http://localhost:8099}"
  token=$(curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
    -d "{\"username\":\"${ADMIN_USER:-admin}\",\"password\":\"${ADMIN_PASS:-password}\"}" \
    | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null)
  [ -n "$token" ] || die "登录失败"
  resp=""
  for i in $(seq 1 15); do
    resp=$(curl -s -m 15 "$BASE/api/chat/queries" -H "Authorization: Bearer $token")
    printf '%s' "$resp" | grep -q '"code":0' && break
    sleep 2
  done
  printf '%s' "$resp" | grep -q '"code":0' || die "冒烟失败：$resp"
  echo "    问数登记接口可用"
fi

echo
echo "入口：http://localhost:${CHAT_PORT:-8090} ｜ 网关 http://localhost:8099"
echo "      独立留痕库 ${DB}（账号 ${CHAT_DB_USER:-chat_app}）；登记仍经 PaaS 网关读取"
