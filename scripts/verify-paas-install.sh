#!/usr/bin/env bash
# Data Khaos 安装验收：空卷新装 / 存量升级 / 重复执行
#
# 用同一套镜像与编排做三种验收，证据写到 /tmp/dk-install-<时间戳>/。
# 空卷场景会临时 down 主栈（保留主数据卷），结束后自动恢复。
#
# 用法：
#   scripts/verify-paas-install.sh                     # 空卷 + 存量，串行跑完
#   scripts/verify-paas-install.sh --scenario empty    # 只跑空卷新装
#   scripts/verify-paas-install.sh --scenario existing # 只跑存量升级
#   scripts/verify-paas-install.sh --yes               # 不询问
#
# 冒烟账号默认 admin / password；存量环境改过密码时用环境变量指定：
#   ADMIN_USER=admin ADMIN_PASS=xxx scripts/verify-paas-install.sh
#
# 断言：
#   1. 空卷：迁移全部成功，服务可启动，网关冒烟通过；
#   2. 幂等：同一环境再执行一次部署，迁移全部跳过（执行 0）；
#   3. 存量：已有数据卷上执行，迁移全部跳过，原有数据仍可查询。
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE="$ROOT/docker/docker-compose.yml"
OVERRIDE="$ROOT/docker/docker-compose.verify.yml"
MIGRATE="$ROOT/scripts/db-migrate.sh"
SMOKE="$ROOT/docker/scripts/smoke-test.sh"
GATEWAY_PORT="${GATEWAY_PORT:-8099}"
# 空卷环境用种子账号；存量环境用 ADMIN_USER/ADMIN_PASS（密码可能已被改过）
SEED_USER="${DK_SEED_ADMIN:-admin}"
SEED_PASS="${DK_SEED_PASS:-password}"
TIMEOUT="${DK_TIMEOUT:-900}"

SCENARIO=all
ASSUME_YES=0
while [ $# -gt 0 ]; do
  case "$1" in
    --scenario) SCENARIO="$2"; shift 2 ;;
    --yes) ASSUME_YES=1; shift ;;
    -h|--help) sed -n '2,22p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

OUT="/tmp/dk-install-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"
PASS=0
FAIL=0

info() { printf '\033[36m[ %s ]\033[0m %s\n' "$1" "$2"; }
ok()   { printf '\033[32m  ✓ %s\033[0m\n' "$*"; PASS=$((PASS+1)); }
bad()  { printf '\033[31m  ✗ %s\033[0m\n' "$*"; FAIL=$((FAIL+1)); }

compose() { docker compose -f "$BASE" "$@"; }
composev() { docker compose -f "$BASE" -f "$OVERRIDE" "$@"; }

wait_gateway() {
  local deadline=$(( $(date +%s) + TIMEOUT ))
  while [ "$(date +%s)" -lt "$deadline" ]; do
    if curl -fsS -m 3 "http://localhost:${GATEWAY_PORT}/api/auth/captcha" 2>/dev/null | grep -q '"code":0'; then
      return 0
    fi
    sleep 3
  done
  return 1
}

mysql_q() { docker exec dk-mysql sh -c "MYSQL_PWD=\$MYSQL_ROOT_PASSWORD mysql -uroot -N -B -e \"$1\"" 2>/dev/null; }

# 从 db-migrate.sh 输出里取"失败 N"
migrate_failures() { grep -o '失败 [0-9]*' | grep -o '[0-9]*' | tail -1; }
migrate_executed() { grep -o '执行 [0-9]*' | grep -o '[0-9]*' | tail -1; }

collect_metrics() {
  local tag="$1"
  {
    echo "### docker compose config --services"
    composev config --services | sort
    echo
    echo "### docker compose ps"
    composev ps
    echo
    echo "### docker stats --no-stream"
    docker stats --no-stream --format '{{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}' \
      | grep -E 'dk-(mysql|redis|nacos|gateway|auth|permission|approval|datasource|metadata|mart|query|schedule|notification|dquality|pipeline|workflow)\b'
  } > "$OUT/metrics-$tag.txt" 2>&1
}

confirm() {
  [ "$ASSUME_YES" = 1 ] && return 0
  read -r -p "$1 [y/N] " a
  [ "$a" = y ] || [ "$a" = Y ]
}

# ---------------- 空卷新装 ----------------
scenario_empty_steps() {
  info EMPTY "空卷新装（会先停主栈，主数据卷保留）"
  confirm "继续？" || { echo "已取消"; return 1; }

  compose down > "$OUT/down-before.log" 2>&1
  docker volume rm dk-verify-mysql-data >/dev/null 2>&1 || true

  info INFRA "用空卷启动 MySQL/Redis/Nacos"
  if ! composev up -d --wait mysql redis nacos > "$OUT/empty-infra.log" 2>&1; then
    bad "基础设施启动失败"; return 1
  fi
  ok "基础设施就绪"

  info MIGRATE "空卷迁移（含演示数据）"
  bash "$MIGRATE" apply --with-demo > "$OUT/empty-migrate.log" 2>&1
  local f; f=$(migrate_failures < "$OUT/empty-migrate.log")
  if [ "${f:-1}" = 0 ]; then ok "空卷迁移失败 0 条"; else bad "空卷迁移失败 ${f:-?} 条，见 $OUT/empty-migrate.log"; return 1; fi

  info UP "启动全部 PaaS 服务"
  if ! composev up -d > "$OUT/empty-up.log" 2>&1; then bad "服务启动失败"; return 1; fi
  if wait_gateway; then ok "网关可服务"; else bad "网关未在 ${TIMEOUT}s 内就绪"; return 1; fi

  info SMOKE "冒烟"
  if ADMIN_USER="$SEED_USER" ADMIN_PASS="$SEED_PASS" bash "$SMOKE" "http://localhost:${GATEWAY_PORT}" > "$OUT/empty-smoke.log" 2>&1; then
    ok "冒烟通过"
  else
    bad "冒烟有失败项，见 $OUT/empty-smoke.log"
  fi

  collect_metrics empty

  info IDEMPOTENT "同一环境再执行一次部署（应全部跳过）"
  bash "$MIGRATE" apply --with-demo > "$OUT/empty-repeat.log" 2>&1
  local ex; ex=$(migrate_executed < "$OUT/empty-repeat.log")
  if [ "${ex:-x}" = 0 ]; then ok "重复执行：执行 0 条"; else bad "重复执行仍执行了 ${ex:-?} 条，见 $OUT/empty-repeat.log"; fi

  bash "$MIGRATE" verify > "$OUT/empty-verify.log" 2>&1
  if grep -q '异常 0 条' "$OUT/empty-verify.log"; then ok "迁移对象校验异常 0 条"; else bad "迁移对象校验有异常，见 $OUT/empty-verify.log"; fi

  # 演示数据必须真的写进库：只看建表是否成功会漏掉"表已存在、INSERT 被跳过"的情况
  local layers rules
  layers=$(mysql_q "SELECT COUNT(*) FROM data_khaos.mart_warehouse_layer")
  if [ "${layers:-0}" -gt 0 ] 2>/dev/null; then ok "演示数据：数仓分层 ${layers} 条"; else bad "演示数据缺失：mart_warehouse_layer 为空"; fi
  rules=$(mysql_q "SELECT COUNT(*) FROM data_khaos.dquality_rule")
  if [ "${rules:-0}" -gt 0 ] 2>/dev/null; then ok "演示数据：质量规则 ${rules} 条"; else bad "演示数据缺失：dquality_rule 为空"; fi
  local tags
  tags=$(mysql_q "SELECT COUNT(*) FROM data_khaos.portrait_tag_category")
  if [ "${tags:-0}" -gt 0 ] 2>/dev/null; then ok "初始化数据：画像标签分类 ${tags} 条"; else bad "初始化数据缺失：portrait_tag_category 为空"; fi

}

# 空卷场景无论成功失败都要清理验收栈并恢复主栈，否则主栈会一直停着。
cleanup_and_restore() {
  info CLEAN "清理验收栈（保留主数据卷）"
  composev down > "$OUT/empty-clean.log" 2>&1
  docker volume rm dk-verify-mysql-data >/dev/null 2>&1 || true
  ok "验收栈已清理"

  info RESTORE "恢复主栈"
  if compose up -d > "$OUT/restore.log" 2>&1 && wait_gateway; then
    ok "主栈已恢复"
  else
    bad "主栈恢复失败，手工执行：docker compose -f docker/docker-compose.yml up -d"
  fi
}

scenario_empty() {
  local rc=0
  scenario_empty_steps || rc=1
  cleanup_and_restore
  return $rc
}

# ---------------- 存量升级 ----------------
scenario_existing() {
  info EXISTING "存量升级（使用现有数据卷）"
  if ! compose up -d --wait mysql redis nacos > "$OUT/existing-infra.log" 2>&1; then
    bad "基础设施启动失败"; return 1
  fi
  ok "基础设施就绪"

  local before; before=$(mysql_q "SELECT COUNT(*) FROM data_khaos.schema_version")
  echo "升级前已登记迁移：${before:-?}" > "$OUT/existing-before.txt"

  bash "$MIGRATE" apply --with-demo > "$OUT/existing-migrate.log" 2>&1
  local f; f=$(migrate_failures < "$OUT/existing-migrate.log")
  if [ "${f:-1}" = 0 ]; then ok "存量迁移失败 0 条"; else bad "存量迁移失败 ${f:-?} 条，见 $OUT/existing-migrate.log"; fi

  local after; after=$(mysql_q "SELECT COUNT(*) FROM data_khaos.schema_version")
  echo "升级后已登记迁移：${after:-?}" >> "$OUT/existing-before.txt"
  if [ -n "$before" ] && [ -n "$after" ] && [ "$after" -ge "$before" ]; then
    ok "迁移登记数未回退（${before} → ${after}）"
  else
    bad "迁移登记数异常（${before:-?} → ${after:-?}）"
  fi

  if ! compose up -d > "$OUT/existing-up.log" 2>&1; then bad "服务启动失败"; return 1; fi
  if wait_gateway; then ok "网关可服务"; else bad "网关未就绪"; return 1; fi

  local proj; proj=$(mysql_q "SELECT COUNT(*) FROM data_khaos.sg_project_group")
  if [ -n "$proj" ] && [ "$proj" -gt 0 ]; then ok "存量项目组仍在（${proj} 个）"; else bad "存量项目组丢失"; fi

  local ads; ads=$(mysql_q "SELECT IFNULL(SUM(gmv),0) FROM data_khaos.pr2_ads_region_gmv WHERE stat_date='2026-11-18'")
  echo "存量 ADS 2026-11-18 总额：${ads:-?}" >> "$OUT/existing-before.txt"
  case "$ads" in
    648.00|648) ok "存量 ADS 数据完好（648.00）" ;;
    *) bad "存量 ADS 金额异常：${ads:-?}" ;;
  esac

  info SMOKE "冒烟"
  if ADMIN_USER="${ADMIN_USER:-admin}" ADMIN_PASS="${ADMIN_PASS:-password}" bash "$SMOKE" "http://localhost:${GATEWAY_PORT}" > "$OUT/existing-smoke.log" 2>&1; then
    ok "冒烟通过"
  else
    bad "冒烟有失败项，见 $OUT/existing-smoke.log"
  fi

  collect_metrics existing
}

case "$SCENARIO" in
  empty)    scenario_empty ;;
  existing) scenario_existing ;;
  all)      scenario_empty; scenario_existing ;;
  *) echo "未知场景: $SCENARIO（empty|existing|all）" >&2; exit 2 ;;
esac

echo
info RESULT "通过 ${PASS} 项，失败 ${FAIL} 项   证据：$OUT"
[ "$FAIL" = 0 ] || exit 1
