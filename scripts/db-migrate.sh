#!/usr/bin/env bash
# Data Khaos 数据库迁移执行器
#
# 解决的问题：
#   1. 迁移只挂在 docker-entrypoint-initdb.d，卷已存在就永不执行；
#   2. 迁移之间缺少显式顺序与依赖（如 PR3 依赖 dashboard-v2 建的表）；
#   3. 重复执行部署命令无法识别"已应用"，只能靠人工记忆。
#
# 用法：
#   scripts/db-migrate.sh list                    打印清单与状态
#   scripts/db-migrate.sh status                  同 list，附带 checksum 异常
#   scripts/db-migrate.sh apply                   执行 schema 阶段未应用的迁移
#   scripts/db-migrate.sh apply --phase upgrade   执行存量升级
#   scripts/db-migrate.sh apply --with-demo       追加演示数据
#   scripts/db-migrate.sh apply --dry-run         只打印将要执行的步骤
#   scripts/db-migrate.sh baseline                把当前清单全部登记为已应用（不做变更）
#   scripts/db-migrate.sh verify                  校验已登记迁移的特征对象是否真实存在
#
# 连接参数（环境变量）：
#   DK_MYSQL_CONTAINER  容器名，默认 dk-mysql；设为空字符串则用本机 mysql 客户端
#   DK_DB_HOST/ DK_DB_PORT / DK_DB_USER / DK_DB_PASS / DK_DB_NAME
#
# 退出码：0 成功；1 有失败或校验异常。
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="${DK_MIGRATIONS:-$ROOT/db/migrations.tsv}"

CONTAINER="${DK_MYSQL_CONTAINER-dk-mysql}"
DB_HOST="${DK_DB_HOST:-127.0.0.1}"
DB_PORT="${DK_DB_PORT:-3306}"
DB_USER="${DK_DB_USER:-root}"
DB_PASS="${DK_DB_PASS:-root123456}"
DB_NAME="${DK_DB_NAME:-data_khaos}"

CMD="${1:-status}"
shift || true

PHASES=()
WITH_DEMO=0
DRY_RUN=0
while [ $# -gt 0 ]; do
  case "$1" in
    --phase) PHASES+=("$2"); shift 2 ;;
    --with-demo) WITH_DEMO=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

# --with-demo 是"在默认/指定阶段之外追加演示数据"，不是"只跑演示数据"：
# 未指定阶段时补上 schema，避免只装演示数据却漏掉建表而报表不存在。
if [ "$WITH_DEMO" = 1 ]; then
  if [ ${#PHASES[@]} -eq 0 ]; then PHASES=("schema"); fi
  PHASES+=("demo")
fi

# ---------- 连接 ----------
use_container() {
  [ -n "$CONTAINER" ] && command -v docker >/dev/null 2>&1 \
    && docker ps --format '{{.Names}}' 2>/dev/null | grep -qx "$CONTAINER"
}

# sql <dbname|-> [mysql args...]  ← stdin 为 SQL
# 密码走 MYSQL_PWD，避免 "Using a password on the command line" 干扰输出
# 客户端默认字符集是 latin1，SQL 文件却是 UTF-8；不显式指定会把中文写成
# 双层编码（UTF-8 字节被当成 latin1 再存进 utf8mb4 列），读出来全是乱码。
sql() {
  local db="$1"; shift
  if use_container; then
    if [ "$db" = "-" ]; then
      docker exec -i -e MYSQL_PWD="$DB_PASS" "$CONTAINER" mysql --default-character-set=utf8mb4 -u"$DB_USER" "$@"
    else
      docker exec -i -e MYSQL_PWD="$DB_PASS" "$CONTAINER" mysql --default-character-set=utf8mb4 -u"$DB_USER" "$@" "$db"
    fi
  else
    if [ "$db" = "-" ]; then
      MYSQL_PWD="$DB_PASS" mysql --default-character-set=utf8mb4 -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" "$@"
    else
      MYSQL_PWD="$DB_PASS" mysql --default-character-set=utf8mb4 -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" "$@" "$db"
    fi
  fi
}

# -e 模式必须切断 stdin：否则 docker exec -i 会吞掉调用方 while 循环的输入
q() { sql "$DB_NAME" -N -B -e "$1" < /dev/null; }

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

# ---------- 清单 ----------
# 输出：version|file|phase|note
manifest_rows() { grep -vE '^\s*(#|$)' "$MANIFEST"; }

in_phase() {
  local phase="$1"
  if [ ${#PHASES[@]} -eq 0 ]; then
    [ "$phase" = "schema" ]
    return
  fi
  local p
  for p in "${PHASES[@]}"; do
    [ "$p" = "all" ] && return 0
    [ "$p" = "$phase" ] && return 0
  done
  return 1
}

# ---------- schema_version ----------
ensure_table() {
  sql "$DB_NAME" -e "
CREATE TABLE IF NOT EXISTS schema_version (
  version      VARCHAR(16)  NOT NULL PRIMARY KEY COMMENT '迁移序号',
  filename     VARCHAR(160) NOT NULL COMMENT '迁移文件',
  checksum     CHAR(64)     NOT NULL COMMENT '文件 SHA-256',
  phase        VARCHAR(16)  NOT NULL COMMENT '阶段',
  mode         VARCHAR(16)  NOT NULL COMMENT 'apply/adopt/baseline',
  execution_ms INT          NOT NULL DEFAULT 0 COMMENT '执行耗时毫秒',
  applied_at   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '登记时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='已应用迁移登记';
" >/dev/null 2>&1 < /dev/null
}

ensure_db() {
  sql "-" -e "CREATE DATABASE IF NOT EXISTS \`$DB_NAME\` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;" >/dev/null 2>&1 < /dev/null
}

applied_map() {
  q "SELECT CONCAT(version,'|',checksum) FROM schema_version;" 2>/dev/null
}

# ---------- 特征对象探测 ----------
# 输出行：table|t|column|t|c|index|t|i
probe_objects() {
  python3 - "$1" <<'PY'
import re, sys
path = sys.argv[1]
text = open(path, encoding='utf-8', errors='replace').read()
# 去掉行注释，避免注释里的示例语句被当成对象
text = re.sub(r'--[^\n]*', '', text)
text = re.sub(r'/\*.*?\*/', '', text, flags=re.S)

SKIP = {'CONSTRAINT','INDEX','KEY','UNIQUE','PRIMARY','FOREIGN','FULLTEXT','SPATIAL','CHECK','COLUMN_','PARTITION'}

out = []
for m in re.finditer(r'CREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?[`"]?([A-Za-z0-9_]+)[`"]?', text, re.I):
    out.append(('table', m.group(1), ''))
for m in re.finditer(r'CREATE\s+(?:UNIQUE\s+)?INDEX\s+[`"]?([A-Za-z0-9_]+)[`"]?\s+ON\s+[`"]?([A-Za-z0-9_]+)[`"]?', text, re.I):
    out.append(('index', m.group(2), m.group(1)))
for m in re.finditer(r"add_col_if_missing\s*\(\s*'([A-Za-z0-9_]+)'\s*,\s*'([A-Za-z0-9_]+)'", text, re.I):
    out.append(('column', m.group(1), m.group(2)))
for m in re.finditer(r'ALTER\s+TABLE\s+[`"]?([A-Za-z0-9_]+)[`"]?(.*?);', text, re.I | re.S):
    tbl, body = m.group(1), m.group(2)
    for a in re.finditer(r'\bADD\s+(?:COLUMN\s+)?(?:IF\s+NOT\s+EXISTS\s+)?[`"]?([A-Za-z0-9_]+)[`"]?', body, re.I):
        col = a.group(1)
        if col.upper() in SKIP:
            continue
        out.append(('column', tbl, col))

seen = set()
for kind, a, b in out:
    key = (kind, a, b)
    if key in seen:
        continue
    seen.add(key)
    print('|'.join([kind, a, b]))
PY
}

# 返回 0 = 全部对象已存在（可 adopt）；1 = 有缺失；2 = 无可探测对象
probe_state() {
  local file="$1" spec="${2:-}"
  local objs missing=0 total=0
  # 清单写 `-` 表示不做探针：总是按未应用处理，由脚本自身幂等保证
  [ "$spec" = "-" ] && return 2
  if [ -n "$spec" ]; then
    # 清单显式声明：kind:target[,kind:target...]
    objs="$(printf '%s' "$spec" | tr ',' '\n' | tr ':' '|')"
  else
    # 含数据写入的迁移不能只按"对象是否存在"判断：建表可能由别的迁移完成，
    # 但 INSERT 里的基础/演示数据还没写。这类文件一律按未应用处理，由脚本自身幂等保证。
    if grep -qiE '(INSERT|REPLACE)[[:space:]]+(IGNORE[[:space:]]+)?INTO' "$file" 2>/dev/null; then
      return 2
    fi
    objs="$(probe_objects "$file")" || return 2
  fi
  [ -z "$objs" ] && return 2
  while IFS='|' read -r kind a b; do
    [ -z "$kind" ] && continue
    # 未知 kind 不能计入 total：否则拼错的探针会被当成"全部存在"而 ADOPT
    case "$kind" in
      table|column|index) ;;
      *) continue ;;
    esac
    total=$((total + 1))
    local n
    case "$kind" in
      table)
        n="$(q "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$DB_NAME' AND table_name='$a';")" ;;
      column)
        n="$(q "SELECT COUNT(*) FROM information_schema.columns WHERE table_schema='$DB_NAME' AND table_name='$a' AND column_name='$b';")" ;;
      index)
        n="$(q "SELECT COUNT(*) FROM information_schema.statistics WHERE table_schema='$DB_NAME' AND table_name='$a' AND index_name='$b';")" ;;
    esac
    if [ "${n:-0}" = "0" ]; then
      missing=$((missing + 1))
      [ -n "${DK_MIGRATE_VERBOSE:-}" ] && echo "    缺失: $kind $a ${b:-}" >&2
    fi
  done <<< "$objs"
  [ "$total" -eq 0 ] && return 2
  [ "$missing" -eq 0 ] && return 0
  return 1
}

# ---------- 记录 ----------
record() {
  local version="$1" file="$2" phase="$3" mode="$4" ms="$5" sum="$6"
  sql "$DB_NAME" -e "
INSERT INTO schema_version (version, filename, checksum, phase, mode, execution_ms)
VALUES ('$version', '$file', '$sum', '$phase', '$mode', $ms)
ON DUPLICATE KEY UPDATE filename=VALUES(filename), checksum=VALUES(checksum),
  phase=VALUES(phase), mode=VALUES(mode), execution_ms=VALUES(execution_ms), applied_at=NOW();
" >/dev/null 2>&1 < /dev/null
}

# ---------- 命令 ----------
cmd_list() {
  ensure_db
  if ! q "SELECT 1 FROM information_schema.tables WHERE table_schema='$DB_NAME' AND table_name='schema_version';" 2>/dev/null | grep -q 1; then
    echo "(schema_version 不存在：全部按 PENDING 处理，首次执行 apply 会用特征对象自动 adopt)"
    applied=""
  else
    applied="$(applied_map)"
  fi

  printf '%-8s %-8s %-10s %-46s %s\n' VERSION PHASE STATE FILE NOTE
  local fail=0
  while IFS='|' read -r version file phase note probe; do
    local state="PENDING" sum cur
    sum="$(sha256 "$ROOT/db/$file" 2>/dev/null || echo missing)"
    local rec
    rec="$(printf '%s\n' "$applied" | awk -F'|' -v v="$version" '$1==v{print $2}')"
    if [ -n "$rec" ]; then
      if [ "$rec" = "$sum" ]; then state="APPLIED"; else state="MODIFIED"; fail=1; fi
    elif [ ! -f "$ROOT/db/$file" ]; then
      state="FILE_MISSING"; fail=1
    fi
    printf '%-8s %-8s %-10s %-46s %s\n' "$version" "$phase" "$state" "$file" "$note"
  done < <(manifest_rows)
  return $fail
}

cmd_apply() {
  ensure_db
  ensure_table
  local applied
  applied="$(applied_map)"

  local failed=0 ran=0 adopted=0 skipped=0
  while IFS='|' read -r version file phase note probe; do
    in_phase "$phase" || continue
    local path="$ROOT/db/$file" sum rec
    if [ ! -f "$path" ]; then
      echo "FAIL   $version  文件不存在: $file" >&2
      failed=1; continue
    fi
    sum="$(sha256 "$path")"
    rec="$(printf '%s\n' "$applied" | awk -F'|' -v v="$version" '$1==v{print $2}')"
    if [ -n "$rec" ]; then
      if [ "$rec" = "$sum" ]; then skipped=$((skipped + 1)); continue; fi
      echo "WARN   $version  $file 已应用但文件已变更（checksum 不一致），跳过；如需修正请新增迁移" >&2
      skipped=$((skipped + 1)); continue
    fi

    # 特征对象已全部存在 → 自动 adopt，不重复执行
    probe_state "$path" "${probe:-}"
    local ps=$?
    if [ "$ps" -eq 0 ]; then
      echo "ADOPT  $version  $file  （对象已存在，登记为已应用）"
      if [ "$DRY_RUN" -eq 0 ]; then record "$version" "$file" "$phase" adopt 0 "$sum"; fi
      adopted=$((adopted + 1)); continue
    fi
    if [ "$ps" -eq 1 ] && [ "${DK_MIGRATE_STRICT:-}" = "1" ]; then
      echo "FAIL   $version  $file 部分对象已存在，拒绝执行（DK_MIGRATE_STRICT=1）" >&2
      failed=1; continue
    fi

    echo "APPLY  $version  $file  ${note:-}"
    if [ "$DRY_RUN" -eq 1 ]; then ran=$((ran + 1)); continue; fi

    local start end ms
    start="$(python3 -c 'import time;print(int(time.time()*1000))')"
    if ! sql "$DB_NAME" < "$path"; then
      echo "FAIL   $version  $file 执行失败，已停止后续迁移" >&2
      failed=1; break
    fi
    end="$(python3 -c 'import time;print(int(time.time()*1000))')"
    ms=$((end - start))
    record "$version" "$file" "$phase" apply "$ms" "$sum"
    ran=$((ran + 1))
  done < <(manifest_rows)

  echo "----"
  echo "执行 ${ran}，登记 ${adopted}，跳过 ${skipped}，失败 $([ ${failed} -eq 0 ] && echo 0 || echo 1)"
  [ "$failed" -eq 0 ]
}

cmd_baseline() {
  ensure_db
  ensure_table
  local n=0
  while IFS='|' read -r version file phase note probe; do
    local path="$ROOT/db/$file" sum
    [ -f "$path" ] || continue
    sum="$(sha256 "$path")"
    if [ "$DRY_RUN" -eq 0 ]; then record "$version" "$file" "$phase" baseline 0 "$sum"; fi
    n=$((n + 1))
  done < <(manifest_rows)
  echo "已登记 ${n} 条迁移为已应用（baseline，未执行任何 DDL）"
}

cmd_verify() {
  ensure_db
  local applied bad=0 checked=0
  applied="$(applied_map 2>/dev/null)"
  [ -z "$applied" ] && { echo "尚未登记任何迁移（schema_version 为空）"; return 1; }
  while IFS='|' read -r version file phase note probe; do
    local rec
    rec="$(printf '%s\n' "$applied" | awk -F'|' -v v="$version" '$1==v{print $2}')"
    [ -z "$rec" ] && continue
    checked=$((checked + 1))
    probe_state "$ROOT/db/$file" "${probe:-}"
    case $? in
      0) ;;
      2) ;;  # 无可探测对象（纯数据迁移），跳过
      *) echo "MISSING $version  $file  已登记但对象不存在" >&2; bad=$((bad + 1)) ;;
    esac
  done < <(manifest_rows)
  echo "校验 ${checked} 条，异常 ${bad} 条"
  [ "$bad" -eq 0 ]
}

case "$CMD" in
  list) cmd_list ;;
  status) cmd_list ;;
  apply) cmd_apply ;;
  baseline) cmd_baseline ;;
  verify) cmd_verify ;;
  *) echo "用法: $0 {list|status|apply|baseline|verify} [--phase schema|upgrade|repair|demo|all] [--with-demo] [--dry-run]" >&2; exit 2 ;;
esac
