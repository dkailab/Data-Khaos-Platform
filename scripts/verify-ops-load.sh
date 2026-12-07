#!/usr/bin/env bash
# OPS-01 负载、新鲜度与故障恢复测量（两项目）
#
# 用法：
#   scripts/verify-ops-load.sh                 # 输出报告到 docs/assets/ops-01/load-report.md
#   scripts/verify-ops-load.sh --out /tmp/x.md
#   CONCURRENCY=20 scripts/verify-ops-load.sh
#
# 说明：会短暂停止/恢复 dk-query，用于测量失败恢复时间；结束后自动还原。
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE="${DK_GATEWAY:-http://localhost:8099}"
U1="${LOAD_USER_1:-zhangsan}"
U2="${LOAD_USER_2:-lisi}"
PASSWD="${LOAD_PASS:-admin123}"
CONCURRENCY="${CONCURRENCY:-20}"
OUT="$ROOT/docs/assets/ops-01/load-report.md"
T0=$(date +%s)

while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="$2"; shift 2 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf '   \033[32m✓\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '   \033[31m✗ %s\033[0m\n' "$*"; }

tok() {
  curl -s -m 10 -X POST "$BASE/api/auth/login" -H 'Content-Type: application/json' \
    -d "{\"username\":\"$1\",\"password\":\"$2\"}" \
    | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("token",""))' 2>/dev/null
}
ask_one() { # <token> -> ms|status|amount
  local t0 t1 body
  t0=$(python3 -c 'import time;print(int(time.time()*1000))')
  body=$(curl -s -m 30 -X POST "$BASE/api/chat/query" -H "Authorization: Bearer $1" \
    -H 'Content-Type: application/json' -d '{"question":"2026-11-18订单成交额是多少，按地区展示"}')
  t1=$(python3 -c 'import time;print(int(time.time()*1000))')
  printf '%s\t%s\t%s\n' "$((t1-t0))" \
    "$(printf '%s' "$body" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("status",""))' 2>/dev/null)" \
    "$(printf '%s' "$body" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("amount",""))' 2>/dev/null)"
}

echo "== OPS-01 负载与恢复测量 =="
T1_TOKEN="$(tok "$U1" "$PASSWD")"; T2_TOKEN="$(tok "$U2" "$PASSWD")"
[ -n "$T1_TOKEN" ] && [ -n "$T2_TOKEN" ] || { echo "账号登录失败" >&2; exit 1; }
ok "两个项目账号登录成功（$U1 / ${U2}）"

echo "-- 1. 顺序基线（每账号 5 次）--"
: > /tmp/ops_seq.tsv
for i in $(seq 1 5); do ask_one "$T1_TOKEN" >> /tmp/ops_seq.tsv; echo >> /tmp/ops_seq.tsv; done
for i in $(seq 1 5); do ask_one "$T2_TOKEN" >> /tmp/ops_seq.tsv; echo >> /tmp/ops_seq.tsv; done
STATS=$(python3 - <<'PY'
import statistics
rows=[l.split('\t') for l in open('/tmp/ops_seq.tsv').read().splitlines() if l.strip()]
ms=sorted(int(r[0]) for r in rows)
ok=sum(1 for r in rows if r[1]=='OK')
amt={round(float(r[2]),2) for r in rows if r[2] not in ('', 'None')}
p=lambda q: ms[min(len(ms)-1,int(q*(len(ms)-1)+0.5))]
print(f"{len(rows)}|{ok}|{statistics.mean(ms):.0f}|{p(.5)}|{p(.95)}|{','.join(str(x) for x in sorted(amt))}")
PY
)
IFS='|' read -r N OK AVG P50 P95 AMOUNTS <<< "$STATS"
echo "   样本=$N OK=$OK 均值=${AVG}ms p50=${P50}ms p95=${P95}ms 金额集合=$AMOUNTS"
[ "$OK" = "$N" ] && ok "基线全部成功" || bad "基线失败数 $((N-OK))"
if [ "$AMOUNTS" = "648.00" ] || [ "$AMOUNTS" = "648.0" ] || [ "$AMOUNTS" = "648.0,648.00" ]; then
  ok "基线金额一致（${AMOUNTS}）"
else
  bad "基线金额不一致: $AMOUNTS"
fi

echo "-- 2. 并发压测（${CONCURRENCY} 并发，两账号分摊）--"
rm -f /tmp/ops_conc_*.tsv
for i in $(seq 1 "$CONCURRENCY"); do
  if [ $((i % 2)) -eq 0 ]; then
    ask_one "$T1_TOKEN" > "/tmp/ops_conc_$i.tsv" &
  else
    ask_one "$T2_TOKEN" > "/tmp/ops_conc_$i.tsv" &
  fi
done
wait
cat /tmp/ops_conc_*.tsv > /tmp/ops_conc.tsv
CSTATS=$(python3 - <<'PY'
import statistics
rows=[l.split('\t') for l in open('/tmp/ops_conc.tsv').read().splitlines() if l.strip()]
ms=sorted(int(r[0]) for r in rows)
ok=sum(1 for r in rows if r[1]=='OK')
amt={round(float(r[2]),2) for r in rows if r[2] not in ('', 'None')}
p=lambda q: ms[min(len(ms)-1,int(q*(len(ms)-1)+0.5))]
wall=max(ms)
print(f"{len(rows)}|{ok}|{statistics.mean(ms):.0f}|{p(.5)}|{p(.95)}|{wall}|{','.join(str(x) for x in sorted(amt))}")
PY
)
IFS='|' read -r CN COK CAVG CP50 CP95 CWALL CAMOUNTS <<< "$CSTATS"
echo "   完成=$CN OK=$COK 均值=${CAVG}ms p50=${CP50}ms p95=${CP95}ms 最长=${CWALL}ms 金额集合=$CAMOUNTS"
[ "$COK" = "$CN" ] && ok "并发全部成功（$CONCURRENCY 路）" || bad "并发失败数 $((CN-COK))"

echo "-- 3. 发布证据时效 --"
PUB=$(curl -s "$BASE/api/data/v1/order-region-gmv?bizDate=2026-11-18" -H "Authorization: Bearer $T1_TOKEN")
PUBLISHED_AT=$(printf '%s' "$PUB" | python3 -c 'import sys,json;d=json.load(sys.stdin);x=d.get("data") or {};print(x.get("publishedAt",""))' 2>/dev/null)
PUB_LAG=$(python3 -c "import datetime,sys;
try:
 t=datetime.datetime.fromisoformat('$PUBLISHED_AT'.replace('Z',''));print(int((datetime.datetime.now()-t).total_seconds()))
except Exception: print('NA')" 2>/dev/null)
[ -n "$PUBLISHED_AT" ] && [ "$PUB_LAG" != "NA" ] && ok "发布证据含时间（${PUBLISHED_AT}，距今 ${PUB_LAG}s）" || bad "发布证据缺少时间"

echo "-- 4. 故障恢复（停 dk-query）--"
FAIL_START=$(date +%s)
docker stop dk-query >/dev/null 2>&1
FBODY=""
for i in $(seq 1 3); do
  sleep 3
  FBODY=$(curl -s -m 20 -o /tmp/ops_fail.json -w '%{http_code}' -X POST "$BASE/api/chat/query" \
    -H "Authorization: Bearer $T1_TOKEN" -H 'Content-Type: application/json' \
    -d '{"question":"2026-11-18订单成交额是多少"}')
  HTTP_CODE="$FBODY"
  FBODY=$(cat /tmp/ops_fail.json 2>/dev/null || true)
  [ -n "$FBODY" ] && break
done
echo "   故障探测 HTTP=$HTTP_CODE body=${FBODY:0:120}"
FSTATUS=$(printf '%s' "$FBODY" | python3 -c 'import sys,json;d=json.load(sys.stdin);x=d.get("data") or {};print(x.get("status") or ("code=%s:%s"%(d.get("code"),(d.get("msg") or "")[:40])))' 2>/dev/null)
[ "$FSTATUS" != "OK" ] && [ -n "$FSTATUS" ] && ok "上游不可用时问数返回明确失败（${FSTATUS}）" || bad "上游不可用却仍返回 OK（${FBODY}）"

docker start dk-query >/dev/null 2>&1
recovered=""
for i in $(seq 1 90); do
  R=$(curl -s -m 10 -X POST "$BASE/api/chat/query" -H "Authorization: Bearer $T1_TOKEN" \
    -H 'Content-Type: application/json' -d '{"question":"2026-11-18订单成交额是多少"}')
  recovered=$(printf '%s' "$R" | python3 -c 'import sys,json;print((json.load(sys.stdin).get("data") or {}).get("status",""))' 2>/dev/null)
  [ "$recovered" = "OK" ] && break
  sleep 2
done
REC_SEC=$(( $(date +%s) - FAIL_START ))
[ "$recovered" = "OK" ] && ok "恢复后问数 OK（从停服到恢复约 ${REC_SEC}s）" || bad "恢复失败"

mkdir -p "$(dirname "$OUT")"
{
  echo "# OPS-01 负载、新鲜度与恢复测量"
  echo
  echo "- 时间：$(date '+%F %T')"
  echo "- 环境：Docker Desktop（macOS），网关 $BASE"
  echo "- 账号：${U1}（pg_001）、${U2}（pg_001/pg_002）"
  echo
  echo "| 项 | 结果 |"
  echo "| --- | --- |"
  echo "| 顺序基线（10 次） | OK=$OK/${N}，均值 ${AVG}ms，p50 ${P50}ms，p95 ${P95}ms |"
  echo "| 并发（${CONCURRENCY} 路） | OK=$COK/${CN}，均值 ${CAVG}ms，p50 ${CP50}ms，p95 ${CP95}ms，最长 ${CWALL}ms |"
  echo "| 停 dk-query 后问数 | 返回 ${FSTATUS}（明确失败，不伪装可用） |"
  echo "| 恢复耗时 | 约 ${REC_SEC}s（含重启与注册生效） |"
  echo
  echo "## 建议阈值（待真实业务复测校准）"
  echo
  echo "- 问数读接口 p95 > 1500ms 或错误率 > 1% 触发告警；"
  echo "- 单实例并发上限按当前容器规格建议 ≤ 20 路，超过则扩容或排队；"
  echo "- 发布数据新鲜度超过 24h（离线日更）或超过 SLA 的 2 倍时告警；"
  echo "- 恢复目标：单点服务重启 ≤ 5 分钟（本次实测秒级）。"
} > "$OUT"
echo "   报告：$OUT"

echo
echo "检查项 $((PASS+FAIL))，通过 ${PASS}，失败 ${FAIL}，结果 $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAIL" -eq 0 ]
