#!/usr/bin/env bash
# BI 版一键启动：构建独立镜像 → 起独立 MySQL → 建库授权 → 迁移/搬迁 → 起 BI 服务 → 冒烟
#
# 用法：
#   scripts/bi-up.sh                     # 空 BI 库起步（结构迁移）
#   scripts/bi-up.sh --copy-from         # 从 PaaS 源库搬存量数据后启动
#   scripts/bi-up.sh --no-build          # 复用已有镜像
#   scripts/bi-up.sh --no-smoke          # 跳过登录冒烟
#
# 前置：PaaS 主栈已启动（需要 Nacos 注册与网关路由）。
#   docker network inspect data-khaos_dk-net
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE="$ROOT/docker/docker-compose.bi.yml"
export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-bi-mysql}"
export DK_DB_NAME="${DK_DB_NAME:-${BI_DB_NAME:-data_khaos_bi}}"
DK_NETWORK="${DK_NETWORK:-data-khaos_dk-net}"

DO_BUILD=1
DO_SMOKE=1
COPY_FROM=0
TIMEOUT="${DK_TIMEOUT:-300}"
while [ $# -gt 0 ]; do
  case "$1" in
    --copy-from) COPY_FROM=1; shift ;;
    --no-build)  DO_BUILD=0; shift ;;
    --no-smoke)  DO_SMOKE=0; shift ;;
    -h|--help) sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

info() { printf '\033[36m[ %s ]\033[0m %s\n' "$1" "$2"; }
ok()   { printf '\033[32m  ✓ %s\033[0m\n' "$*"; }
die()  { printf '\033[31m  ✗ %s\033[0m\n' "$*" >&2; exit 1; }

info CHECK "检查依赖"
command -v docker >/dev/null 2>&1 || die "未找到 docker"
docker info >/dev/null 2>&1 || die "docker daemon 不可用"
docker network inspect "$DK_NETWORK" >/dev/null 2>&1 \
  || die "找不到 PaaS 网络 ${DK_NETWORK}：请先启动 PaaS 主栈（bash scripts/paas-up.sh）"

compose() { docker compose -f "$COMPOSE" "$@"; }

info BUILD "构建 BI 镜像"
if [ "$DO_BUILD" = 1 ]; then
  compose build bi-visual || die "构建失败"
else
  echo "    跳过（--no-build）"
fi
image="$(docker images --format '{{.Repository}}:{{.Tag}} {{.ID}}' | grep -E 'data-khaos-bi-bi-visual|data-khaos-bi-visual' | head -1 || true)"
[ -n "$image" ] && echo "    镜像: $image"

info DB "启动 BI 独立 MySQL"
compose up -d bi-mysql || die "启动失败"
for i in $(seq 1 60); do
  st=$(docker inspect -f '{{.State.Health.Status}}' dk-bi-mysql 2>/dev/null || echo starting)
  [ "$st" = "healthy" ] && break
  sleep 2
done
[ "$st" = "healthy" ] || die "dk-bi-mysql 未在 ${TIMEOUT}s 内就绪（当前 ${st}）"
ok "dk-bi-mysql healthy"

info ACCOUNT "创建专用账号"
bash "$ROOT/scripts/bi-db-account.sh" || die "账号初始化失败"

info DATA "初始化 BI 库"
if [ "$COPY_FROM" = 1 ]; then
  FROM_CONTAINER="${FROM_CONTAINER:-dk-mysql}" FROM_DB="${FROM_DB:-data_khaos}" \
  TO_CONTAINER="dk-bi-mysql" TO_DB="$DK_DB_NAME" \
    bash "$ROOT/scripts/bi-cutover.sh" || die "存量搬迁失败"
else
  DK_MIGRATIONS="$ROOT/db/migrations.bi.tsv" bash "$ROOT/scripts/db-migrate.sh" apply --phase bi || die "迁移失败"
  ok "空库结构就绪"
fi

info APP "启动 BI 服务"
compose up -d bi-visual || die "启动失败"
PORT="${BI_VISUAL_PORT:-18088}"
started=0
for i in $(seq 1 "$TIMEOUT"); do
  # 先用端口探活；日志只作辅助证据（grep -q 提前关闭管道 + pipefail 会误判失败）
  if (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null; then
    logs="$(compose logs bi-visual 2>/dev/null || true)"
    case "$logs" in
      *"Started VisualApplication"*) started=1; break ;;
    esac
  fi
  sleep 1
done
[ "$started" = 1 ] && ok "VisualApplication 已启动（127.0.0.1:${PORT}）" \
  || die "BI 服务未在 ${TIMEOUT}s 内启动（端口 $PORT 或日志未见 Started）"

if [ "$DO_SMOKE" = 1 ]; then
  info SMOKE "经网关冒烟"
  BASE="${BI_GATEWAY:-http://localhost:8099}"
  user="${ADMIN_USER:-admin}"; pass="${ADMIN_PASS:-password}"
  login=$(curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
    -d "{\"username\":\"$user\",\"password\":\"$pass\"}")
  token=$(printf '%s' "$login" | python3 -c 'import sys,json;d=json.load(sys.stdin);print(d.get("data",{}).get("token",""))' 2>/dev/null)
  [ -n "$token" ] || { echo "    登录失败：$login"; exit 1; }
  resp=$(curl -s -m 15 "$BASE/api/visual/dashboard/page?current=1&size=5" -H "Authorization: Bearer $token")
  printf '%s' "$resp" | python3 -c 'import sys,json;d=json.load(sys.stdin);print("    dashboard/list code=%s total=%s"%(d.get("code"),(d.get("data") or {}).get("total")))'
  printf '%s' "$resp" | grep -q '"code":0' || { echo "    冒烟失败：$resp"; exit 1; }
  ok "冒烟通过"
fi

echo
echo "入口：BI 服务 http://localhost:${BI_VISUAL_PORT:-18088}  ｜ 网关 http://localhost:8099"
echo "      独立库 data_khaos_bi @ dk-bi-mysql（账号 ${BI_DB_USER:-bi_app}）"
echo "组合入口（Web）沿用现有前端工程：cd data-khaos-web && npm run dev"
