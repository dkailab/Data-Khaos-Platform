#!/usr/bin/env bash
# Verifies the second ADS fixture in db/seed-realtime-ads.sql through the gateway.
set -euo pipefail

: "${DK_TOKEN:?set a test project member token with development and ADS SELECT permissions}"
# 观测时间是相对时间：演示数据会随日期变旧，这里按原始偏移把夹具刷新到“当下”，
# 保证 FRESH/STALE 等断言可重复执行（可用 DK_REFRESH_FIXTURE=0 关闭）。
if [ "${DK_REFRESH_FIXTURE:-1}" = "1" ] && command -v docker >/dev/null 2>&1; then
  mysql_c="${DK_MYSQL_CONTAINER:-dk-mysql}"
  if docker ps --format '{{.Names}}' | grep -qx "$mysql_c"; then
    docker exec -i -e MYSQL_PWD="${DK_DB_PASS:-root123456}" "$mysql_c" mysql data_khaos >/dev/null 2>&1 <<'SQL'
SET @o = DATE_ADD(UTC_TIMESTAMP(), INTERVAL 8 HOUR);
UPDATE rt_ads_city_sales SET seen_ts =
  CASE WHEN sale_day = '2026-11-20' THEN @o
       WHEN city_name = 'alpha' THEN @o - INTERVAL 2 DAY
       WHEN city_name = 'bravo' THEN @o - INTERVAL 1 DAY
       ELSE @o - INTERVAL 60 SECOND END
  WHERE sale_day BETWEEN '2026-11-17' AND '2026-11-20';
UPDATE rt_ads_city_sales_batch SET seen_ts =
  CASE WHEN city_name = 'zeta' THEN @o - INTERVAL 2 DAY ELSE @o - INTERVAL 3 DAY END
  WHERE sale_day BETWEEN '2026-11-17' AND '2026-11-20';
UPDATE rt_city_sales_progress SET processed_ts = @o - INTERVAL 1 HOUR
  WHERE source_day IN ('2026-11-17', '2026-11-18');
UPDATE rt_city_sales_progress SET processed_ts = @o WHERE source_day = '2026-11-20';
UPDATE rt_ads_region_day SET observed_at = @o WHERE biz_date = '2026-11-17';
UPDATE rt_ads_region_day_events SET advanced_at = @o WHERE biz_date = '2026-11-17';
UPDATE rt_ads_region_day_batch SET observed_at = @o WHERE biz_date = '2026-11-17';
SQL
  fi
fi

gateway=${DK_GATEWAY:-http://localhost:8099}
project=${DK_PROJECT_ID:-pg_001}
code=${DK_API_CODE:-verify-city-sales-$(date +%s)-$RANDOM}
management="/api/query/warehouse/v1/projects/$project/apis/$code/versions"
data="/api/data/v1/projects/$project/apis/$code/versions"
published=()

request() {
  local method=$1 path=$2
  shift 2
  curl -fsS --max-time 20 -X "$method" -H "Authorization: Bearer $DK_TOKEN" \
    -H 'Content-Type: application/json' "$gateway$path" "$@" |
    jq -ec 'if .code == 0 then .data else error(.msg // "Data Khaos API rejected the request") end'
}

cleanup() {
  local release
  for release in ${published[@]+"${published[@]}"}; do
    request POST "$management/${release%%:*}/offline?revision=${release#*:}" >/dev/null ||
      printf 'Could not offline %s version %s\n' "$code" "${release%%:*}" >&2
  done
}
trap cleanup EXIT

publish_version() {
  local version=$1 max_rows=$2 payload draft release revision
  payload=$(jq -nc --argjson maxRows "$max_rows" '{
    name:"API-02 city sales", maxRows:$maxRows, dataMode:"REALTIME",
    realtimeAssetId:"mt_rt_city_sales", realtimeBatchAssetId:"mt_rt_city_sales_batch",
    observedTimezone:"Asia/Shanghai", freshnessFreshSeconds:1800, freshnessStaleSeconds:7200, quietSeconds:600,
    realtimeMapping:{keyColumn:"city_name", valueColumn:"turnover_yuan", countColumn:"settled_orders",
      observedColumn:"seen_ts", dateColumn:"sale_day", valueDivisor:1, progressTable:"rt_city_sales_progress",
      progressDateColumn:"source_day", progressAdvancedColumn:"processed_ts", progressCountColumn:"event_total",
      progressEventTimeColumn:"last_event_ts"}
  }')
  draft=$(request POST "$management/$version" --data "$payload")
  revision=$(jq -er '.revision' <<< "$draft")
  release=$(request POST "$management/$version/publish?revision=$revision")
  revision=$(jq -er 'select(.status == "PUBLISHED") | .revision' <<< "$release")
  published+=("$version:$revision")
}

expect() {
  local label=$1 body=$2 predicate=$3
  if ! jq -e "$predicate" <<< "$body" >/dev/null; then
    printf 'FAIL %s\n%s\n' "$label" "$body" >&2
    exit 1
  fi
  printf 'PASS %s\n' "$label"
}

publish_version 1 10
publish_version 2 1

full=$(request GET "$data/1?bizDate=2026-11-17")
expect 'custom ADS fields, amount in yuan and separate clocks' "$full" '
  .dataMode == "REALTIME" and .state == "PRODUCED" and .freshness == "FRESH" and .truncated == false
  and (.rowCount | tonumber) == 3 and .observedAt == .regions[2].observedAt
  and (.observedAt | endswith("+08:00")) and .regions[2].region == "zeta" and .regions[2].gmv == "230.50"
  and (.regions[2].orderCount | tonumber) == 3 and (.progress.eventCount | tonumber) == 6
  and .progress.maxEventTime == "2026-11-17T10:00:00.123+08:00"
  and (.processingLagSeconds | tonumber) > (.lagSeconds | tonumber)'

latest=$(jq -er '.observedAt' <<< "$full")
page=$(request GET "$data/2?bizDate=2026-11-17")
expect 'truncated result preserves latest observation beyond returned and lookahead rows' "$page" \
  ".truncated and .freshness == \"FRESH\" and (.rowCount | tonumber) == 1 and .regions[0].region == \"alpha\"
   and .observedAt == \"$latest\" and .observedAt != .regions[0].observedAt"

expect 'empty day has progress and no observation' "$(request GET "$data/1?bizDate=2026-11-18")" '
  .state == "EMPTY" and .freshness == "UNKNOWN" and .observedAt == null and .regions == []
  and .progress.advancedAt != null and (.progress.eventCount | tonumber) == 4'
expect 'unseen day has no progress' "$(request GET "$data/1?bizDate=2026-11-19")" '
  .state == "NOT_YET_PRODUCED" and .freshness == "UNKNOWN" and .observedAt == null and .progress == null'
expect 'quiet window keeps existing rows in progress' "$(request GET "$data/1?bizDate=2026-11-20")" '
  .state == "IN_PROGRESS" and .freshness == "UNKNOWN" and .observedAt != null and (.rowCount | tonumber) == 1'

expect 'strict reconciliation reports the mapped amount difference and both observations' \
  "$(request GET "$management/1/reconcile?bizDate=2026-11-17")" '
  .mode == "STRICT" and .matched == false and .realtime.freshness == "FRESH" and .batch.freshness == "STALE"
  and .realtime.observedAt != .batch.observedAt and .regions[0].verdict == "MATCHED"
  and .regions[2].region == "zeta" and .regions[2].verdict == "MISMATCH"
  and .regions[2].realtimeGmv == "230.50" and .regions[2].batchGmv == "220.50"'
expect 'a matching prefix cannot make a truncated reconciliation match' \
  "$(request GET "$management/2/reconcile?bizDate=2026-11-17")" '
  .matched == false and .realtime.truncated and .batch.truncated and .regions[0].verdict == "MATCHED"'
