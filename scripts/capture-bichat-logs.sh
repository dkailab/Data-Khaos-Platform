#!/usr/bin/env bash
# 采集固定配置下 PaaS + BIChat 的共用日志视图（BICHAT-02）
#
# 用法：
#   scripts/capture-bichat-logs.sh                  # 输出到 docs/assets/bichat-02/combined-logs.md
#   scripts/capture-bichat-logs.sh --out /tmp/x.md
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE="${DK_GATEWAY:-http://localhost:8099}"
ADMIN_USER="${ADMIN_USER:-admin}"
ADMIN_PASS="${ADMIN_PASS:-password}"
SINCE="${LOG_SINCE:-3m}"
OUT="$ROOT/docs/assets/bichat-02/combined-logs.md"

while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="$2"; shift 2 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

TOKEN=$(curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
  -d "{\"username\":\"$ADMIN_USER\",\"password\":\"$ADMIN_PASS\"}" \
  | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null)
[ -n "$TOKEN" ] || { echo "登录失败" >&2; exit 1; }

echo "== 固定问答（组合部署）=="
RESP=$(curl -s -m 15 -X POST "$BASE/api/chat/query" -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d '{"question":"2026年11月18日订单成交额是多少，按地区展示"}')
printf '%s' "$RESP" | python3 -c '
import sys,json
d=json.load(sys.stdin); x=d.get("data") or {}
print("status=%s amount=%s publicationId=%s" % (x.get("status"), x.get("amount"), x.get("publicationId")))
'
REQ_ID=$(printf '%s' "$RESP" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("requestId",""))')

mkdir -p "$(dirname "$OUT")"
{
  echo "# PaaS + BIChat 组合日志快照"
  echo
  echo "- 时间：$(date '+%Y-%m-%d %H:%M:%S')"
  echo "- 固定用例：2026年11月18日订单成交额（按地区）"
  echo "- requestId：$REQ_ID"
  echo "- 链路：Web -> gateway(8099) -> chat -> gateway -> mart(登记) / query(已发布分区)"
  echo
  for svc in gateway query mart chat; do
    echo "## dk-${svc}（最近 ${SINCE}，截取关键行）"
    echo
    echo '```'
    lines=$(docker logs "dk-$svc" --since "$SINCE" 2>&1 \
      | grep -v "BeanPostProcessorChecker\|LoadBalancerAutoConfiguration\|loadbalancer" \
      | grep -E "ERROR|\[chat\]|order-region-gmv|问数|契约|网关请求|Started .*Application" \
      | tail -20)
    if [ -z "$lines" ]; then
      echo "# 无请求级日志，附最近 5 行原始日志"
      docker logs "dk-$svc" --tail 5 2>&1
    else
      printf '%s\n' "$lines"
    fi
    echo '```'
    echo
  done
} > "$OUT"

echo "日志快照已写入: $OUT"
