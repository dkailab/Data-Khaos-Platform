#!/usr/bin/env bash
# 把单个归档 binlog 文件重放到目标 schema（供 pitr-restore 调用）
# 优先使用宿主机 mysql-client 的 mysqlbinlog；容器内没有该工具。
set -uo pipefail
FILE="$1"; TARGET="$2"; STOP="${3:-}"
name="$(basename "$FILE")"
MBL=""
for candidate in "$(command -v mysqlbinlog 2>/dev/null || true)" \
                 /opt/homebrew/opt/mysql-client/bin/mysqlbinlog \
                 /usr/local/opt/mysql-client/bin/mysqlbinlog; do
  [ -n "$candidate" ] && [ -x "$candidate" ] && MBL="$candidate" && break
done
[ -n "$MBL" ] || { echo "未找到 mysqlbinlog（brew install mysql-client）" >&2; exit 1; }
args=(--database=data_khaos "--rewrite-db=data_khaos->${TARGET}")
[ -n "$STOP" ] && args+=(--stop-position="$STOP")
"$MBL" "${args[@]}" "$FILE"
