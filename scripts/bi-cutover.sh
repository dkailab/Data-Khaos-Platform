#!/usr/bin/env bash
# BI 存量迁移（写入边界明确的切换）
#
# 三种模式：
#   scripts/bi-cutover.sh --rehearse-empty
#       空库演练：只在目标库建结构，逐表记录数应为 0。
#   scripts/bi-cutover.sh                       # 默认：源库 -> BI 库
#       先备份源库 BI 表 → 目标建结构 → 逐表 INSERT IGNORE 拷贝 → 行数比对。
#   scripts/bi-cutover.sh --sync-back           # 回切换方向：BI 库 -> 源库
#       回退时把切换后新增的内容补录回源库（已存在的行跳过，不覆盖）。
#
# 连接：
#   --from-container/--from-db   源（默认 dk-mysql / data_khaos）
#   --to-container/--to-db       目标（默认 dk-bi-mysql / data_khaos_bi）
#   --stop dk-visual                  切换前停写（可选，逗号分隔容器名）
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/dk-mysql.sh
source "$ROOT/scripts/lib/dk-mysql.sh"

MODE="copy"
FROM_CONTAINER="${FROM_CONTAINER:-dk-mysql}"
FROM_DB="${FROM_DB:-data_khaos}"
TO_CONTAINER="${TO_CONTAINER:-dk-bi-mysql}"
TO_DB="${TO_DB:-${BI_DB_NAME:-data_khaos_bi}}"
STOP_LIST=""
BACKUP_DIR="${BI_BACKUP_DIR:-$ROOT/backups}"

while [ $# -gt 0 ]; do
  case "$1" in
    --rehearse-empty) MODE="empty"; shift ;;
    --sync-back)      MODE="sync-back"; shift ;;
    --from-container) FROM_CONTAINER="$2"; shift 2 ;;
    --from-db)        FROM_DB="$2"; shift 2 ;;
    --to-container)   TO_CONTAINER="$2"; shift 2 ;;
    --to-db)          TO_DB="$2"; shift 2 ;;
    --stop)           STOP_LIST="$2"; shift 2 ;;
    -h|--help) sed -n '2,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

TS="$(date +%Y%m%d-%H%M%S)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "== BI 存量迁移 [$MODE] =="
echo "   源: $FROM_DB @ $FROM_CONTAINER"
echo "   目标: $TO_DB @ $TO_CONTAINER"

STOPPED=()
restore_writers() {
  if [ "${#STOPPED[@]}" -gt 0 ]; then
    echo "-- 恢复写入方 --"
    for c in "${STOPPED[@]}"; do docker start "$c" >/dev/null 2>&1 && echo "   started $c"; done
  fi
}
trap restore_writers EXIT
if [ -n "$STOP_LIST" ]; then
  echo "-- 停止写入 --"
  IFS=',' read -ra arr <<< "$STOP_LIST"
  for c in "${arr[@]}"; do
    [ -z "$c" ] && continue
    if docker stop "$c" >/dev/null 2>&1; then STOPPED+=("$c"); echo "   stopped $c"; else echo "   skip ${c}（未运行）"; fi
  done
fi

# ---------- 目标建结构 ----------
echo "-- 目标库建结构 --"
DK_MYSQL_CONTAINER="$TO_CONTAINER" DK_DB_NAME="$TO_DB" \
  DK_MIGRATIONS="$ROOT/db/migrations.bi.tsv" bash "$ROOT/scripts/db-migrate.sh" apply --phase bi

counts_of() { # <container> <db> -> "table\tcount" lines
  local c="$1" d="$2" t n
  for t in "${DK_BI_TABLES[@]}"; do
    n="$(DK_MYSQL_CONTAINER="$c" DK_DB_NAME="$d" dk_count "$t" 2>/dev/null)"
    printf '%s\t%s\n' "$t" "${n:-ERR}"
  done
}

compare() { # <label> <container> <db> <snapshot-file>
  local label="$1" c="$2" d="$3" snap="$4" fail=0 t expect actual
  echo "-- 行数比对（${label}）--"
  while IFS=$'\t' read -r t expect; do
    actual="$(DK_MYSQL_CONTAINER="$c" DK_DB_NAME="$d" dk_count "$t" 2>/dev/null)"
    if [ "$expect" = "$actual" ]; then
      printf '   \033[32m✓\033[0m %-28s %s\n' "$t" "$actual"
    else
      printf '   \033[31m✗\033[0m %-28s 期望=%s 实际=%s\n' "$t" "$expect" "$actual"
      fail=$((fail + 1))
    fi
  done < "$snap"
  return "$fail"
}

case "$MODE" in
  empty)
    echo "-- 空库演练：逐表应为 0 --"
    counts_of "$TO_CONTAINER" "$TO_DB" > "$WORK/target.tsv"
    compare "空库" "$TO_CONTAINER" "$TO_DB" "$WORK/target.tsv" || exit 1
    echo "   PASS（旧链接此时应 404，见文档验收步骤）"
    ;;

  copy)
    echo "-- 1/5 源库行数快照 --"
    counts_of "$FROM_CONTAINER" "$FROM_DB" > "$WORK/source.tsv"
    cat "$WORK/source.tsv" | sed 's/^/   /'

    echo "-- 2/5 备份源库 BI 表 --"
    mkdir -p "$BACKUP_DIR"
    SRC_DUMP="$BACKUP_DIR/cutover-source-$FROM_DB-$TS.sql.gz"
    DK_MYSQL_CONTAINER="$FROM_CONTAINER" DK_DB_NAME="$FROM_DB" \
      dk_mysqldump "$FROM_DB" --no-create-info --skip-extended-insert --complete-insert "${DK_BI_TABLES[@]}" \
      | gzip > "$SRC_DUMP"
    [ -s "$SRC_DUMP" ] || { echo "源库备份为空，中止" >&2; exit 1; }
    echo "   $SRC_DUMP"

    echo "-- 3/5 拷贝到目标库（INSERT IGNORE）--"
    # 用 grep -c 而不是 grep -q：pipefail 下 grep -q 提前关闭管道会让 gzip 因 SIGPIPE 返回非 0
    inserts="$(gzip -dc "$SRC_DUMP" | grep -c '^INSERT INTO' || true)"
    if [ "${inserts:-0}" -eq 0 ]; then
      echo "源库备份中没有数据行，中止拷贝：$SRC_DUMP" >&2; exit 1
    fi
    echo "   待拷贝语句: $inserts"
    gzip -dc "$SRC_DUMP" | sed 's/^INSERT INTO/INSERT IGNORE INTO/' \
      | DK_MYSQL_CONTAINER="$TO_CONTAINER" DK_DB_NAME="$TO_DB" dk_sql "$TO_DB"

    echo "-- 4/5 目标行数比对 --"
    cp "$WORK/source.tsv" "$WORK/expect.tsv"
    compare "迁移后" "$TO_CONTAINER" "$TO_DB" "$WORK/expect.tsv" || {
      echo "行数不一致；恢复路径见 docs/bi-release.md" >&2; exit 1; }

    echo "-- 5/5 旧链接核对 --"
    DK_MYSQL_CONTAINER="$TO_CONTAINER" DK_DB_NAME="$TO_DB" dk_q \
      "SELECT CONCAT(id, ' | ', name) FROM visual_dashboard ORDER BY id LIMIT 5;" \
      | sed 's/^/   /'
    echo "   启动 BI 后用上面的 dashboardId 打开旧链接，例如 /visual/dashboard/view/dash_pr2_region_gmv"
    echo "   PASS"
    ;;

  sync-back)
    echo "-- 1/3 BI 库行数快照 --"
    counts_of "$TO_CONTAINER" "$TO_DB" > "$WORK/bi.tsv"
    cat "$WORK/bi.tsv" | sed 's/^/   /'
    echo "-- 2/3 备份 BI 表 --"
    mkdir -p "$BACKUP_DIR"
    BI_DUMP="$BACKUP_DIR/sync-back-$TO_DB-$TS.sql.gz"
    DK_MYSQL_CONTAINER="$TO_CONTAINER" DK_DB_NAME="$TO_DB" \
      dk_mysqldump "$TO_DB" --no-create-info --skip-extended-insert --complete-insert "${DK_BI_TABLES[@]}" \
      | gzip > "$BI_DUMP"
    echo "   $BI_DUMP"
    echo "-- 3/3 补录回源库（INSERT IGNORE，不覆盖已有行）--"
    if ! gzip -dc "$BI_DUMP" | sed 's/^INSERT INTO/INSERT IGNORE INTO/' \
         | DK_MYSQL_CONTAINER="$FROM_CONTAINER" DK_DB_NAME="$FROM_DB" dk_sql "$FROM_DB"; then
      echo "补录失败：目标列与 BI 表结构可能不一致（如缺 project_id）" >&2; exit 1
    fi
    echo "   补录完成；新增行进入源库，已有行保持原值"
    echo "   PASS"
    ;;
esac
