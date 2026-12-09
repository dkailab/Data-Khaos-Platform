#!/usr/bin/env bash
# 跨域治理服务启动：确保迁移 -> 构建 -> 起容器 -> 冒烟
#
# 用法：
#   scripts/gov-up.sh                 # 完整构建并启动
#   scripts/gov-up.sh --no-build      # 复用镜像
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE="$ROOT/docker/docker-compose.yml"
DO_BUILD=1
while [ $# -gt 0 ]; do
  case "$1" in
    --no-build) DO_BUILD=0; shift ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

info() { printf '\033[36m[ %s ]\033[0m %s\n' "$1" "$2"; }
die()  { printf '\033[31m  ✗ %s\033[0m\n' "$*" >&2; exit 1; }

compose() { docker compose -f "$COMPOSE" --profile gov "$@"; }

command -v docker >/dev/null 2>&1 || die "未找到 docker"
docker info >/dev/null 2>&1 || die "docker daemon 不可用"

info MIGRATE "确认跨域迁移已登记"
bash "$ROOT/scripts/db-migrate.sh" status >/dev/null || true

info BUILD "构建跨域治理镜像"
if [ "$DO_BUILD" = 1 ]; then compose build gov || die "构建失败"; else echo "    跳过（--no-build）"; fi

info APP "启动 dk-gov"
compose up -d --no-deps --force-recreate gov || die "启动失败"
started=0
for i in $(seq 1 "${DK_TIMEOUT:-180}"); do
  if (exec 3<>"/dev/tcp/127.0.0.1/${GOV_PORT:-8094}") 2>/dev/null; then
    logs="$(compose logs gov 2>/dev/null || true)"
    case "$logs" in *"跨域治理已启动"*) started=1; break ;; esac
  fi
  sleep 1
done
[ "$started" = 1 ] || die "跨域治理未在 ${DK_TIMEOUT:-180}s 内启动"

info SMOKE "经网关冒烟"
BASE="${DK_GATEWAY:-http://localhost:8099}"
token=$(curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
  -d "{\"username\":\"${ADMIN_USER:-admin}\",\"password\":\"${ADMIN_PASS:-password}\"}" \
  | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null)
resp=""
for i in $(seq 1 15); do
  resp=$(curl -s -m 10 "$BASE/api/gov/zones" -H "Authorization: Bearer $token")
  printf '%s' "$resp" | grep -q '"code":0' && break
  sleep 2
done
printf '%s' "$resp" | grep -q '"code":0' || die "冒烟失败: $resp"
echo "    分区接口可用: $resp"

echo
echo "入口：http://localhost:${GOV_PORT:-8094} ｜ 网关 http://localhost:8099/api/gov/**"
