#!/usr/bin/env bash
# Data Khaos PaaS 一键启动
#
# 一条命令完成：环境检查 → 起基础设施 → 执行迁移（幂等）→ 起应用 → 冒烟 → 打印入口。
# 迁移由 scripts/db-migrate.sh 按 db/migrations.tsv 的顺序执行，已应用的自动跳过。
#
# 用法：
#   scripts/paas-up.sh                       # 新装/升级 PaaS（13 个后端 + 基础设施）
#   scripts/paas-up.sh --with-demo           # 额外装载演示项目组、订单数据与看板
#   scripts/paas-up.sh --with-visual         # 同时启动 BI 服务（visual）
#   scripts/paas-up.sh --with-chat            # 同时启动只读问数服务（BIChat）
#   scripts/paas-up.sh --with-gov             # 同时启动跨域治理服务
#   scripts/paas-up.sh --with-edge             # 额外启动边缘代理（自定义域名/前缀，默认 /ask）
#   scripts/paas-up.sh --with-realtime       # 同时启动 Hive + 单节点 HDFS
#   scripts/paas-up.sh --upgrade             # 存量卷升级（执行 upgrade 阶段迁移）
#   scripts/paas-up.sh --no-build            # 用已有镜像，不重新构建
#   scripts/paas-up.sh --no-migrate          # 跳过迁移（只起服务）
#   scripts/paas-up.sh --no-smoke            # 跳过冒烟
#
# 可选环境变量：
#   DK_TIMEOUT        等待服务就绪的秒数，默认 600
#   MVN_MODULES       覆盖按需编译的模块列表（默认 PaaS 13 个模块）
#   GATEWAY_PORT      网关端口，默认 8099
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE_FILE="$ROOT/docker/docker-compose.yml"

WITH_DEMO=0
WITH_VISUAL=0
WITH_CHAT=0
WITH_GOV=0
WITH_EDGE=0
WITH_REALTIME=0
DO_BUILD=1
DO_MIGRATE=1
DO_SMOKE=1
DO_UPGRADE=0
TIMEOUT="${DK_TIMEOUT:-600}"
GATEWAY_PORT="${GATEWAY_PORT:-8099}"

while [ $# -gt 0 ]; do
  case "$1" in
    --with-demo)     WITH_DEMO=1; shift ;;
    --with-visual)   WITH_VISUAL=1; shift ;;
    --with-chat)     WITH_CHAT=1; shift ;;
    --with-gov)       WITH_GOV=1; shift ;;
    --with-edge)       WITH_EDGE=1; shift ;;
    --with-realtime) WITH_REALTIME=1; shift ;;
    --upgrade)       DO_UPGRADE=1; shift ;;
    --no-build)      DO_BUILD=0; shift ;;
    --no-migrate)    DO_MIGRATE=0; shift ;;
    --no-smoke)      DO_SMOKE=0; shift ;;
    -h|--help)       sed -n '2,24p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "未知参数: $1（--help 查看用法）" >&2; exit 2 ;;
  esac
done

info() { printf '\033[36m[ %s ]\033[0m %s\n' "$1" "$2"; }
ok()   { printf '\033[32m  ✓ %s\033[0m\n' "$*"; }
warn() { printf '\033[33m  ! %s\033[0m\n' "$*"; }
die()  { printf '\033[31m  ✗ %s\033[0m\n' "$*" >&2; exit 1; }

# ---------- 1. 环境检查 ----------
info CHECK "检查依赖"
command -v docker >/dev/null 2>&1 || die "未找到 docker"
docker info >/dev/null 2>&1 || die "docker daemon 不可用（Docker Desktop 是否已启动？）"
docker compose version >/dev/null 2>&1 || die "未找到 docker compose v2（需要 'docker compose'，不是 docker-compose）"
command -v curl >/dev/null 2>&1 || die "未找到 curl"
ok "docker $(docker version --format '{{.Server.Version}}' 2>/dev/null), compose $(docker compose version --short 2>/dev/null)"

# PaaS 模块：只编译这些模块及其依赖，不含 BI 的 visual
PAAS_MODULES="data-khaos-gateway,data-khaos-auth,data-khaos-permission,data-khaos-approval"
PAAS_MODULES="$PAAS_MODULES,data-khaos-datasource,data-khaos-metadata,data-khaos-mart,data-khaos-query"
PAAS_MODULES="$PAAS_MODULES,data-khaos-schedule,data-khaos-notification,data-khaos-dquality"
PAAS_MODULES="$PAAS_MODULES,data-khaos-pipeline,data-khaos-workflow"
if [ "$WITH_VISUAL" = 1 ]; then
  PAAS_MODULES="$PAAS_MODULES,data-khaos-visual"
fi
if [ "$WITH_CHAT" = 1 ]; then
  PAAS_MODULES="$PAAS_MODULES,data-khaos-chat"
fi
if [ "$WITH_GOV" = 1 ]; then
  PAAS_MODULES="$PAAS_MODULES,data-khaos-gov"
fi
export MVN_MODULES="${MVN_MODULES:-$PAAS_MODULES}"

PROFILES=()
if [ "$WITH_VISUAL" = 1 ]; then PROFILES+=(--profile visual); fi
if [ "$WITH_CHAT" = 1 ]; then PROFILES+=(--profile chat); fi
if [ "$WITH_GOV" = 1 ]; then PROFILES+=(--profile gov); fi
if [ "$WITH_EDGE" = 1 ]; then PROFILES+=(--profile edge); fi
if [ "$WITH_REALTIME" = 1 ]; then PROFILES+=(--profile realtime); fi

compose() { docker compose -f "$COMPOSE_FILE" ${PROFILES[@]+"${PROFILES[@]}"} "$@"; }

# ---------- 2. 起基础设施 ----------
info INFRA "启动 mysql / redis / nacos"
START_TS=$(date +%s)
compose up -d --wait mysql redis nacos || die "基础设施启动失败，查看：docker compose logs mysql"
ok "基础设施就绪"

# ---------- 3. 迁移 ----------
if [ "$DO_MIGRATE" = 1 ]; then
  info MIGRATE "执行数据库迁移（已应用的自动跳过）"
  MIGRATE_ARGS=(apply --phase schema)
  if [ "$DO_UPGRADE" = 1 ]; then MIGRATE_ARGS=(apply --phase upgrade --phase schema); fi
  if [ "$WITH_DEMO" = 1 ]; then MIGRATE_ARGS+=(--with-demo); fi
  if ! bash "$ROOT/scripts/db-migrate.sh" "${MIGRATE_ARGS[@]}"; then
    die "迁移失败：修正后重跑本脚本即可（失败步骤未登记，不会因半途中断而被跳过）"
  fi
  bash "$ROOT/scripts/db-migrate.sh" verify || warn "迁移对象校验有异常，见上方输出"
else
  warn "已跳过迁移（--no-migrate）"
fi

# ---------- 4. 起应用 ----------
info UP "启动应用服务"
BUILD_ARGS=()
if [ "$DO_BUILD" = 1 ]; then BUILD_ARGS+=(--build); fi
compose up -d ${BUILD_ARGS[@]+"${BUILD_ARGS[@]}"} || die "应用启动失败，查看：docker compose logs --tail 100 <service>"
ok "容器已创建"

# ---------- 5. 等待可服务 ----------
info WAIT "等待网关可服务（最长 ${TIMEOUT}s）"
DEADLINE=$((START_TS + TIMEOUT))
READY=0
while [ "$(date +%s)" -lt "$DEADLINE" ]; do
  if curl -fsS -m 3 "http://localhost:${GATEWAY_PORT}/api/auth/captcha" 2>/dev/null | grep -q '"code":0'; then
    READY=1
    break
  fi
  sleep 3
done
[ "$READY" = 1 ] || die "网关在 ${TIMEOUT}s 内未就绪，查看：docker compose ps 与 docker compose logs gateway"
ok "网关已响应"

# ---------- 6. 冒烟 ----------
SMOKE_RESULT="跳过"
if [ "$DO_SMOKE" = 1 ]; then
  info SMOKE "运行网关冒烟（登录 + 各服务健康接口）"
  if bash "$ROOT/docker/scripts/smoke-test.sh" "http://localhost:${GATEWAY_PORT}"; then
    SMOKE_RESULT="通过"
  else
    SMOKE_RESULT="有失败"
    warn "冒烟有失败项，服务已启动但不是全部可用，见上方明细"
  fi
fi

# ---------- 7. 摘要 ----------
ELAPSED=$(( $(date +%s) - START_TS ))
# 只统计本次启动范围内的服务：compose ps 会把未启用 profile 但仍在运行的容器也列出来
RUNNING_LIST=$(compose ps --filter status=running --services 2>/dev/null || true)
EXCLUDE=""
if [ "$WITH_VISUAL" = 0 ]; then EXCLUDE="$EXCLUDE|^visual$"; fi
if [ "$WITH_REALTIME" = 0 ]; then EXCLUDE="$EXCLUDE|^hive$|^hdfs-namenode$|^hdfs-datanode$"; fi
if [ -n "$EXCLUDE" ]; then
  RUNNING=$(printf '%s\n' "$RUNNING_LIST" | grep -Ev "${EXCLUDE#|}" | grep -c . || true)
else
  RUNNING=$(printf '%s\n' "$RUNNING_LIST" | grep -c . || true)
fi
echo
info DONE "PaaS 已启动"
echo "  服务：${RUNNING} 个运行中    到可服务：$((ELAPSED / 60))m$((ELAPSED % 60))s    冒烟：${SMOKE_RESULT}"
IMAGE_AT=$(docker images --filter "reference=data-khaos-*" --format '{{.CreatedAt}}' 2>/dev/null | sort | tail -1 | cut -d' ' -f1,2)
if [ -n "$IMAGE_AT" ]; then
  echo "  镜像：最近构建 ${IMAGE_AT}（早于代码改动时去掉 --no-build 重跑）"
fi
echo "  网关：http://localhost:${GATEWAY_PORT}"
echo "  账号：${ADMIN_USER:-admin} / ${ADMIN_PASS:-password}（演示数据另含 test / test）"
echo "        存量环境改过密码时，用 ADMIN_USER/ADMIN_PASS 指定冒烟账号"
if [ "$WITH_VISUAL" = 1 ]; then
  echo "  BI  ：visual 已随本次启动（http://localhost:8088）"
fi
if [ "$WITH_DEMO" = 1 ]; then
  echo "  演示：项目组与订单链路已装载，工作流 wf_pr2c_orders 可直接触发"
fi
echo "  停止：docker compose -f docker/docker-compose.yml ${PROFILES[*]:-} down"
echo "  排障：docker compose -f docker/docker-compose.yml ps / logs -f <service>"
