#!/usr/bin/env bash
# binlog 归档看门狗：超过“最老位点年龄/当前日志大小”阈值时触发一次增量快照
#
# 用法（可交给 cron / launchd 每 N 分钟执行）：
#   scripts/binlog-archive-watchdog.sh                      # 默认 30 分钟 / 500MB
#   scripts/binlog-archive-watchdog.sh --max-age-minutes 0  # 强制归档（用于验证）
#   scripts/binlog-archive-watchdog.sh --root <repo>        # LaunchAgent 使用
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOCKER_BIN=""
for c in "$(command -v docker 2>/dev/null || true)" /usr/local/bin/docker /opt/homebrew/bin/docker \
         /Applications/Docker.app/Contents/Resources/bin/docker; do
  [ -n "$c" ] && [ -x "$c" ] && DOCKER_BIN="$c" && break
done
MAX_AGE_MIN="${WATCHDOG_MAX_AGE_MIN:-30}"
MAX_SIZE_MB="${WATCHDOG_MAX_SIZE_MB:-500}"
while [ $# -gt 0 ]; do
  case "$1" in
    --max-age-minutes) MAX_AGE_MIN="$2"; shift 2 ;;
    --max-size-mb) MAX_SIZE_MB="$2"; shift 2 ;;
    --root) ROOT="$2"; shift 2 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

LAST_DIR="$(ls -1dt "$ROOT"/backups/binlog/* 2>/dev/null | head -1 || true)"
if [ -n "$LAST_DIR" ] && [ -f "$LAST_DIR/status.txt" ]; then
  LAST_TS="$(grep '^snapshot_at=' "$LAST_DIR/status.txt" | cut -d= -f2-)"
  LAST_EPOCH="$(date -j -f '%Y-%m-%d %H:%M:%S' "$LAST_TS" '+%s' 2>/dev/null || date -d "$LAST_TS" '+%s' 2>/dev/null)"
  NOW_EPOCH="$(date '+%s')"
  AGE_MIN=$(( (NOW_EPOCH - ${LAST_EPOCH:-$NOW_EPOCH}) / 60 ))
else
  AGE_MIN=999999
fi

CURRENT_SIZE="$("$DOCKER_BIN" exec dk-mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot -N -B -e "SHOW BINARY LOGS"' \
  | tail -1 | awk '{print $2}')"
SIZE_MB=$(( ${CURRENT_SIZE:-0} / 1024 / 1024 ))

echo "   上次归档: ${LAST_DIR:-无}（${AGE_MIN} 分钟前）  当前日志: ${SIZE_MB}MB"

if [ "$AGE_MIN" -ge "$MAX_AGE_MIN" ] || [ "$SIZE_MB" -ge "$MAX_SIZE_MB" ]; then
  echo "   触发归档（阈值 ${MAX_AGE_MIN}min / ${MAX_SIZE_MB}MB）"
  BIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  bash "$BIN_DIR/binlog-snapshot.sh" --root "$ROOT"
else
  echo "   未达阈值，跳过"
fi
