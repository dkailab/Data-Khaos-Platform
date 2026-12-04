#!/usr/bin/env bash
# BI 版一键启动：起独立 MySQL → 建库授权 → 迁移/搬迁 → 用主栈 visual 容器改指 BI 库 → 冒烟
#
# 用法：
#   scripts/bi-up.sh                     # 空 BI 库起步（结构迁移）
#   scripts/bi-up.sh --copy-from         # 从 PaaS 源库搬存量数据后启动
#   scripts/bi-up.sh --no-build          # 复用已有镜像
#   scripts/bi-up.sh --no-smoke          # 跳过登录冒烟
#
# 冲突规避：BI 版不是第二个 visual，而是同一个 dk-visual 实例换个数据源。
# compose 覆盖文件复用 container_name=dk-visual，任何时刻只有一个实例注册到 Nacos，
# 网关 /api/visual/** 不会在多实例间负载均衡。
#
# 前置：PaaS 主栈已启动（需要 Nacos 注册与网关路由）。
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE="$ROOT/docker/docker-compose.yml"
BI_COMPOSE="$ROOT/docker/docker-compose.bi.yml"
PROFILE="--profile visual"
export DK_MYSQL_CONTAINER="${DK_MYSQL_CONTAINER:-dk-bi-mysql}"
export DK_DB_NAME="${DK_DB_NAME:-${BI_DB_NAME:-data_khaos_bi}}"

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
[ -f "$BI_COMPOSE" ] || die "缺少覆盖文件 $BI_COMPOSE"
# 确认默认网络存在（由主 compose 创建）；不存在则提示先起主栈
if ! docker network ls --format '{{.Name}}' | grep -q '^data-khaos_dk-net$'; then
  die "找不到主栈网络 data-khaos_dk-net：请先启动 PaaS 主栈（bash scripts/paas-up.sh）"
fi
# 清理旧独立工程遗留的 BI 网络，避免覆盖文件复用同名网络时告警
if docker network inspect data-khaos-bi-net >/dev/null 2>&1; then
  owner="$(docker network inspect -f '{{index .Labels "com.docker.compose.project"}}' data-khaos-bi-net 2>/dev/null || true)"
  if [ "$owner" != "data-khaos" ]; then
    docker rm -f dk-bi-mysql >/dev/null 2>&1 || true
    docker network rm data-khaos-bi-net >/dev/null 2>&1 || true
    echo "    已回收旧 BI 工程网络 data-khaos-bi-net"
  fi
fi

compose() { docker compose -f "$COMPOSE" -f "$BI_COMPOSE" $PROFILE "$@"; }

info BUILD "构建 visual 镜像"
if [ "$DO_BUILD" = 1 ]; then
  compose build visual || die "构建失败"
else
  echo "    跳过（--no-build）"
fi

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

info APP "启动 visual（指向 BI 独立库）"
compose up -d visual || die "启动失败"
PORT="${VISUAL_PORT:-8088}"
started=0
for i in $(seq 1 "$TIMEOUT"); do
  # 先用端口探活；日志只作辅助证据（grep -q 提前关闭管道 + pipefail 会误判失败）
  if (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null; then
    logs="$(compose logs visual 2>/dev/null || true)"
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
  resp=""
  for i in $(seq 1 15); do
    resp=$(curl -s -m 15 "$BASE/api/visual/dashboard/page?current=1&size=5" -H "Authorization: Bearer $token")
    printf '%s' "$resp" | grep -q '"code":0' && break
    sleep 2
  done
  printf '%s' "$resp" | python3 -c 'import sys,json;d=json.load(sys.stdin);print("    dashboard/list code=%s total=%s"%(d.get("code"),(d.get("data") or {}).get("total")))'
  printf '%s' "$resp" | grep -q '"code":0' || { echo "    冒烟失败：$resp"; exit 1; }
  ok "冒烟通过"
fi

echo
echo "入口：visual http://localhost:${VISUAL_PORT:-8088}  ｜ 网关 http://localhost:8099"
echo "      当前指向独立库 data_khaos_bi @ dk-bi-mysql（账号 ${BI_DB_USER:-bi_app}）"
echo "      回到组合部署：bash scripts/paas-up.sh --with-visual（会重建 dk-visual 指回 data_khaos）"
