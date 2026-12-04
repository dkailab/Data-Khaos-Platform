#!/usr/bin/env bash
# 停止 BI 版：停掉独立 MySQL 与 dk-visual（默认保留 BI 数据卷）
#
# 用法：
#   scripts/bi-down.sh                 # 停 dk-bi-mysql + dk-visual，保留数据卷
#   scripts/bi-down.sh --purge-bi      # 额外删除 BI 数据卷（data-khaos-bi-mysql-data）
#
# 说明：BI 版与组合部署共用同一个 dk-visual 容器，所以「关掉 BI 版」只是把它停掉，
# 不存在第二个实例抢 Nacos 注册。恢复时用主栈命令重建并指回 data_khaos。
set -uo pipefail

if [ "${1:-}" = "--purge-bi" ]; then
  docker rm -f dk-bi-mysql dk-visual >/dev/null 2>&1 || true
  docker volume rm data-khaos-bi-mysql-data >/dev/null 2>&1 \
    && echo "已删除 BI 数据卷（data-khaos-bi-mysql-data）" \
    || echo "BI 数据卷不存在或已被删除"
  echo "已停止 BI 栈并清理数据卷"
elif [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  sed -n '2,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
else
  if [ "${1:-}" != "" ]; then echo "未知参数: $1" >&2; exit 2; fi
  docker rm -f dk-bi-mysql >/dev/null 2>&1 || true
  docker stop dk-visual >/dev/null 2>&1 || true
  docker volume inspect data-khaos-bi-mysql-data >/dev/null 2>&1 && echo "BI 数据卷保留（--purge-bi 可删）"
  echo "BI 版已停止；恢复组合部署：bash scripts/paas-up.sh --with-visual"
fi
