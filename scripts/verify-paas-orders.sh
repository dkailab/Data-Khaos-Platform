#!/usr/bin/env bash
# PAAS-02 双日订单与质量门禁验收
#
# 覆盖 roadmap 的三组断言：
#   1. ODS → DWD → DWS → 门禁 → ADS 跑通，17 日 359.50、18 日 648.00；
#      运行详情能查到质量快照与发布实例，目录能查回生产该分区的运行。
#   2. 同一 requestId 重放返回原运行；换请求键重算金额一致、相邻日不变。
#   3. 注入质量失败后 ADS 不发布、旧分区仍可读、失败快照独立；恢复后重新发布。
#
# 用法：
#   bash scripts/verify-paas-orders.sh            # 全量（会重算 17/18 日）
#   bash scripts/verify-paas-orders.sh --readonly # 只校验现状与证据链，不触发运行
#
# 需要：MySQL 容器 dk-mysql、workflow/metadata 服务可访问、python3。
set -uo pipefail

WF="${WF:-http://localhost:8093}"
META="${META:-http://localhost:8085}"
DAG="${DAG:-wf_pr2c_orders}"
D17=2026-11-17
D18=2026-11-18
G17_EXPECT=359.50
G18_EXPECT=648.00
READONLY=0

while [ $# -gt 0 ]; do
  case "$1" in
    --readonly) READONLY=1; shift ;;
    -h|--help) sed -n '2,18p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

HS=(-H "Content-Type: application/json" -H "X-User-Id: 1" -H "X-Username: system" -H "X-Roles: SUPER_ADMIN")
PASS=0
FAIL=0
chk() { # name expect actual
  if [ "$2" = "$3" ]; then printf '  \033[32m✓\033[0m %s\n' "$1"; PASS=$((PASS+1));
  else printf '  \033[31m✗\033[0m %s | 期望=%s 实际=%s\n' "$1" "$2" "$3"; FAIL=$((FAIL+1)); fi
}
info() { printf '\n\033[36m[ %s ]\033[0m %s\n' "$1" "$2"; }

MYSQL_PW="${MYSQL_ROOT_PASSWORD:-root123456}"
q() { docker exec -i dk-mysql mysql -uroot -p"$MYSQL_PW" --default-character-set=utf8mb4 -N -B data_khaos -e "$1" 2>/dev/null; }
jget() { printf '%s' "$1" | python3 -c 'import sys,json,re
try: d=json.load(sys.stdin)
except Exception: print(""); raise SystemExit
cur=d
for k in sys.argv[1].split("."):
    if not k: continue
    if isinstance(cur,list):
        try: cur=cur[int(k)]
        except Exception: print(""); raise SystemExit
    elif isinstance(cur,dict): cur=cur.get(k)
    else: print(""); raise SystemExit
print("" if cur is None else cur)' "$2"; }

trigger() { # requestId bizDate -> "state|runId"
  local resp
  resp=$(curl -s -m 30 -X POST "$WF/api/workflow/$DAG/trigger?triggerType=MANUAL&requestId=$1&bizDate=$2" "${HS[@]}")
  echo "$(jget "$resp" data.state)|$(jget "$resp" data.runId)"
}
wait_run() { # runId timeout
  local id=$1 t=${2:-240} i=0 st=""
  while [ "$i" -lt "$t" ]; do
    st=$(jget "$(curl -s -m 10 "$WF/api/workflow/run/$id" "${HS[@]}")" data.runStatus)
    case "$st" in SUCCESS|FAILED|STOP) echo "$st"; return ;; esac
    sleep 3; i=$((i+3))
  done
  echo TIMEOUT
}
node_status() {
  curl -s -m 10 "$WF/api/workflow/run/$1/nodes" "${HS[@]}" | python3 -c 'import sys,json
d=json.load(sys.stdin)["data"]
print(next((n["status"] for n in d if n["nodeCode"]==sys.argv[1]),""))' "$2"; }
node_ref() {
  curl -s -m 10 "$WF/api/workflow/run/$1/nodes" "${HS[@]}" | python3 -c 'import sys,json
d=json.load(sys.stdin)["data"]
print(next((n.get("refId") or "" for n in d if n["nodeCode"]==sys.argv[1]),""))' "$2"; }
ads_gmv() { q "SELECT FORMAT(IFNULL(SUM(gmv),0),2) FROM pr2_ads_region_gmv WHERE stat_date='$1';"; }
ads_rows() { q "SELECT COUNT(*) FROM pr2_ads_region_gmv WHERE stat_date='$1';"; }
snap_row() { q "SELECT CONCAT(conclusion,'|',rule_pass,'|',rule_fail,'|',IFNULL(workflow_node_run_id,'')) FROM dquality_snapshot WHERE id='$1';"; }

# ---------- 前置 ----------
info PRE "核对双日现状与服务"
chk "workflow 可达" "200" "$(curl -s -o /dev/null -w '%{http_code}' -m 5 "$WF/api/workflow/page?current=1&size=1" "${HS[@]}")"
chk "metadata 可达" "200" "$(curl -s -o /dev/null -w '%{http_code}' -m 5 "$META/api/meta/assets/page?current=1&size=1" "${HS[@]}")"
chk "ADS $D17 总额" "$G17_EXPECT" "$(ads_gmv "$D17")"
chk "ADS $D17 行数" "2" "$(ads_rows "$D17")"
chk "ADS $D18 总额" "$G18_EXPECT" "$(ads_gmv "$D18")"
chk "ADS $D18 行数" "3" "$(ads_rows "$D18")"

# ---------- 一、17 日重算 + 幂等重放 ----------
REQ17="paas02-d17-$(date +%Y%m%d%H%M%S)"
R17=""
R17B=""
if [ "$READONLY" = 0 ]; then
  info RUN "17 日重算（requestId=${REQ17}）"
  ACC=$(trigger "$REQ17" "$D17")
  chk "首次触发 state" "ACCEPTED" "${ACC%%|*}"
  R17="${ACC##*|}"
  chk "17 日运行终态" "SUCCESS" "$(wait_run "$R17")"
  chk "17 日金额重算一致" "$G17_EXPECT" "$(ads_gmv "$D17")"
  chk "17 日行数一致" "2" "$(ads_rows "$D17")"

  info IDEM "同 requestId 重放"
  DUP=$(trigger "$REQ17" "$D17")
  chk "重放 state=DUPLICATE" "DUPLICATE" "${DUP%%|*}"
  chk "重放返回原 runId" "$R17" "${DUP##*|}"
  chk "该 requestId 仅一条运行" "1" "$(q "SELECT COUNT(*) FROM workflow_run WHERE wf_id='$DAG' AND request_id='${REQ17}';")"

  info RERUN "换请求键重算 17 日"
  ACC2=$(trigger "paas02-d17b-$(date +%Y%m%d%H%M%S)" "$D17")
  if [ "${ACC2%%|*}" != "ACCEPTED" ]; then
    echo "      拒绝原因：$(q "SELECT CONCAT(IFNULL(reject_code,''),' ',IFNULL(reject_message,'')) FROM workflow_run ORDER BY create_time DESC LIMIT 1;")"
  fi
  chk "新请求键 state" "ACCEPTED" "${ACC2%%|*}"
  R17B="${ACC2##*|}"
  chk "新请求键 runId 不同" "1" "$([ "$R17B" != "$R17" ] && echo 1 || echo 0)"
  chk "新请求键运行终态" "SUCCESS" "$(wait_run "$R17B")"
  chk "重算后 17 日金额" "$G17_EXPECT" "$(ads_gmv "$D17")"
  chk "重算未影响 18 日" "$G18_EXPECT" "$(ads_gmv "$D18")"
else
  R17=$(q "SELECT id FROM workflow_run WHERE wf_id='$DAG' AND biz_date='$D17' AND run_status='SUCCESS' ORDER BY create_time DESC LIMIT 1;")
  R17B="$R17"
  info SKIP "只读模式：跳过触发，使用最近一次成功运行 $R17"
fi

# ---------- 二、证据链 ----------
info EVIDENCE "目录反查 17 日有效发布 → 运行详情 → 质量快照"
PUBINST=$(q "SELECT id FROM pipeline_partition_publication WHERE target_table='pr2_ads_region_gmv' AND biz_date='${D17}';")
PUBRUN=$(q "SELECT workflow_run_id FROM pipeline_partition_publication WHERE id='${PUBINST}';")
chk "17 日存在生效发布" "1" "$([ -n "$PUBINST" ] && echo 1 || echo 0)"
chk "发布分区行数" "2" "$(q "SELECT \`rows\` FROM pipeline_partition_publication WHERE id='${PUBINST}';")"
chk "发布记录指向本次运行之一" "1" "$([ "$PUBINST" = "$(node_ref "$R17" n_ads)" ] || [ "$PUBINST" = "$(node_ref "${R17B:-$R17}" n_ads)" ] && echo 1 || echo 0)"

EV=$(curl -s -m 10 "$META/api/meta/run-evidence/${PUBRUN}" "${HS[@]}")
chk "运行证据 bizDate" "$D17" "$(jget "$EV" data.bizDate)"
chk "运行证据含 5 个节点" "5" "$(printf '%s' "$EV" | python3 -c 'import sys,json
try: print(len(json.load(sys.stdin)["data"]["nodes"]))
except Exception: print(0)')"
SNAP=$(printf '%s' "$EV" | python3 -c 'import sys,json
d=json.load(sys.stdin)["data"]["nodes"]
print(next((n.get("refId") or "" for n in d if n["nodeType"]=="QUALITY"),""))')
chk "门禁节点带快照 ID" "1" "$([ -n "$SNAP" ] && echo 1 || echo 0)"
chk "门禁节点快照详情非空" "1" "$(printf '%s' "$EV" | python3 -c 'import sys,json
d=json.load(sys.stdin)["data"]["nodes"]
print(1 if next((n for n in d if n["nodeType"]=="QUALITY"),{}).get("quality") else 0)')"
SROW=$(snap_row "$SNAP")
chk "快照结论 PASS" "PASS" "${SROW%%|*}"
IFS='|' read -r _ SP SF _ <<< "$SROW"
chk "快照规则 4 通过 0 失败" "4/0" "$SP/$SF"

chk "运行详情 n_ads 指向发布实例" "$PUBINST" "$(node_ref "$PUBRUN" n_ads)"
chk "发布实例已写入目标库信息" "ds_app" "$(q "SELECT IFNULL(target_datasource_id,'') FROM pipeline_instance WHERE id='${PUBINST}';")"

ASSET=$(curl -s -m 10 "$META/api/meta/assets/mt_pr2_ads_region_gmv/evidence?bizDate=${D17}" "${HS[@]}")
chk "目录反查发布实例" "$PUBINST" "$(jget "$ASSET" data.publishedInstance.id)"
chk "目录反查生产运行" "$PUBRUN" "$(jget "$ASSET" data.publishedInstance.workflowRunId)"
chk "目录反查质量来源" "pr2_dws_region_daily" "$(jget "$ASSET" data.qualitySourceTable)"

# ---------- 三、质量失败注入（18 日隔离） ----------
if [ "$READONLY" = 0 ]; then
  info INJECT "注入 DWS 金额差异（仅改 18 日写入，不改源表）"
  PUB18=$(q "SELECT id FROM pipeline_partition_publication WHERE target_table='pr2_ads_region_gmv' AND biz_date='${D18}';")
  chk "18 日注入前有生效发布" "1" "$([ -n "$PUB18" ] && echo 1 || echo 0)"
  ORIG_B64=$(q "SELECT TO_BASE64(source_query) FROM pipeline_task WHERE id='pipe_pr2b_dws';")
  chk "已备份原 DWS 查询" "1" "$([ -n "$ORIG_B64" ] && echo 1 || echo 0)"
  BAD='SELECT order_date AS stat_date, region, COUNT(*) AS order_cnt, SUM(amount) + 1 AS amount_sum FROM pr2_dwd_orders WHERE order_date = '"'"'${bizDate}'"'"' GROUP BY order_date, region'
  BAD_B64=$(printf '%s' "$BAD" | base64 | tr -d '\n')
  q "UPDATE pipeline_task SET source_query=FROM_BASE64('$BAD_B64') WHERE id='pipe_pr2b_dws';"

  ACC_F=$(trigger "paas02-d18fail-$(date +%Y%m%d%H%M%S)" "$D18")
  chk "注入后触发被受理" "ACCEPTED" "${ACC_F%%|*}"
  RF="${ACC_F##*|}"
  chk "注入后运行终态 FAILED" "FAILED" "$(wait_run "$RF")"
  chk "ODS 节点成功" "SUCCESS" "$(node_status "$RF" n_ods)"
  chk "DWS 节点成功（差异已写入）" "SUCCESS" "$(node_status "$RF" n_dws)"
  chk "门禁节点失败" "FAILED" "$(node_status "$RF" n_quality)"
  chk "ADS 节点跳过" "SKIPPED" "$(node_status "$RF" n_ads)"
  chk "失败运行无 ADS 实例" "" "$(node_ref "$RF" n_ads)"

  FSNAP=$(node_ref "$RF" n_quality)
  chk "失败运行保留独立快照" "1" "$([ -n "$FSNAP" ] && [ "$FSNAP" != "$SNAP" ] && echo 1 || echo 0)"
  chk "失败快照结论 FAIL" "FAIL" "$(snap_row "$FSNAP" | cut -d'|' -f1)"
  chk "旧分区仍可读（18 日金额不变）" "$G18_EXPECT" "$(ads_gmv "$D18")"
  chk "旧发布仍有效" "$PUB18" "$(q "SELECT IFNULL(id,'') FROM pipeline_partition_publication WHERE target_table='pr2_ads_region_gmv' AND biz_date='${D18}';")"

  info RESTORE "恢复 DWS 查询并重新发布"
  q "UPDATE pipeline_task SET source_query=FROM_BASE64('$ORIG_B64') WHERE id='pipe_pr2b_dws';"
  chk "DWS 查询已还原" "1" "$([ -n "$(q "SELECT source_query FROM pipeline_task WHERE id='pipe_pr2b_dws';")" ] && echo 1 || echo 0)"

  ACC_OK=$(trigger "paas02-d18fix-$(date +%Y%m%d%H%M%S)" "$D18")
  chk "恢复后触发被受理" "ACCEPTED" "${ACC_OK%%|*}"
  ROK="${ACC_OK##*|}"
  chk "恢复后运行终态" "SUCCESS" "$(wait_run "$ROK")"
  chk "恢复后 18 日金额" "$G18_EXPECT" "$(ads_gmv "$D18")"
  chk "恢复后 18 日行数" "3" "$(ads_rows "$D18")"
  NEWINST=$(node_ref "$ROK" n_ads)
  chk "重新发布登记新的发布实例" "1" "$([ -n "$NEWINST" ] && [ "$NEWINST" != "$PUB18" ] && echo 1 || echo 0)"
  chk "当前有效发布指向新实例" "$NEWINST" "$(q "SELECT IFNULL(id,'') FROM pipeline_partition_publication WHERE target_table='pr2_ads_region_gmv' AND biz_date='$D18';")"
fi

# ---------- 汇总 ----------
echo
info RESULT "通过 ${PASS} 项，失败 ${FAIL} 项"
[ "$FAIL" = 0 ] || exit 1
