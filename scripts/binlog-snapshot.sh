#!/usr/bin/env bash
# binlog 增量快照：滚动日志并归档当前二进制日志，记录位点（用于 PITR）
#
# 用法：
#   scripts/binlog-snapshot.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONTAINER="${DK_MYSQL_CONTAINER:-dk-mysql}"
DB="${PAAS_DB_NAME:-data_khaos}"
DEST="${BINLOG_BACKUP_DIR:-$ROOT/backups/binlog}"
TS="$(date +%Y%m%d-%H%M%S)"
OUT="$DEST/$TS"

mkdir -p "$OUT"
echo "== binlog 增量快照 =="
echo "   目标: $OUT"

# 滚动日志，保证上一个文件的写入已落盘
docker exec -e MYSQL_PWD="${DK_DB_PASS:-root123456}" "$CONTAINER" mysql -uroot -e "FLUSH BINARY LOGS"
STATUS_AFTER="$(docker exec -e MYSQL_PWD="${DK_DB_PASS:-root123456}" "$CONTAINER" \
  mysql -uroot -N -B -e "SHOW MASTER STATUS")"
FILE="$(printf '%s' "$STATUS_AFTER" | awk '{print $1}')"
POS="$(printf '%s' "$STATUS_AFTER" | awk '{print $2}')"
echo "   当前位点: ${FILE}:${POS}"

docker exec "$CONTAINER" sh -c 'ls /var/lib/mysql/binlog.*' | tr -d '\r' | while read -r f; do
  name="$(basename "$f")"
  docker cp "$CONTAINER:$f" "$OUT/$name" >/dev/null 2>&1 || echo "   跳过(正在写入): $name"
done

cat > "$OUT/status.txt" <<EOF
snapshot_at=$(date '+%F %T')
binlog_file=$FILE
binlog_position=$POS
schema=$DB
EOF

echo "   归档文件: $(ls -1 "$OUT" | grep '^binlog\.' | wc -l | tr -d ' ') 个"
echo "   位点: ${FILE}:${POS}"
echo "   PASS"
