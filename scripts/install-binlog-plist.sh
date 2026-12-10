#!/usr/bin/env bash
# 安装/卸载 macOS LaunchAgent：定时 binlog 归档（默认每 30 分钟）
#
# 用法：
#   scripts/install-binlog-plist.sh            # 安装并加载
#   scripts/install-binlog-plist.sh --uninstall
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LABEL="com.datakhaos.binlog-archive"
PLIST_DIR="$HOME/Library/LaunchAgents"
PLIST="$PLIST_DIR/$LABEL.plist"
LOG_DIR="$ROOT/backups/logs"
INTERVAL="${ARCHIVE_INTERVAL:-1800}"

if [ "${1:-}" = "--uninstall" ]; then
  launchctl unload "$PLIST" >/dev/null 2>&1 || true
  rm -f "$PLIST"
  echo "已卸载 $LABEL"
  exit 0
fi

SUPPORT="$HOME/Library/Application Support/DataKhaos"
mkdir -p "$PLIST_DIR" "$LOG_DIR" "$SUPPORT/bin" "$SUPPORT/lib"
cp "$ROOT/scripts/binlog-archive-watchdog.sh" "$SUPPORT/bin/"
cp "$ROOT/scripts/binlog-snapshot.sh" "$SUPPORT/bin/"
cp "$ROOT/scripts/lib/dk-mysql.sh" "$SUPPORT/lib/"
sed -e "s|__SCRIPT_PATH__|$SUPPORT/bin|" -e "s|__ROOT_PATH__|$ROOT|" -e "s|__LOG_DIR__|$LOG_DIR|" \
    "$ROOT/scripts/launchd/binlog-archive.plist" > "$PLIST"
/usr/libexec/PlistBuddy -c "Set :StartInterval $INTERVAL" "$PLIST" >/dev/null
launchctl unload "$PLIST" >/dev/null 2>&1 || true
launchctl load "$PLIST"
echo "已安装 ${PLIST}（每 ${INTERVAL}s 检查一次）"
