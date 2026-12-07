# 故障影响分析

对应 roadmap「由失效任务定位下游指标和看板」的可复现目标。入口服务：`data-khaos-metadata`，接口 `GET /api/meta/impact/{assetId}`（经网关 `/api/meta/**`）。

## 1. 能查到什么

从一张资产表出发，只读聚合四类下游引用：

| 分块 | 来源 | 说明 |
| --- | --- | --- |
| 下游表 | `meta_table_lineage`（source=资产） | ETL/SQL 血缘的下一跳 |
| 指标 | `mart_metric.expression` / `model_id` 关联 `mart_model.fact_table`、`datasource_id` | 命中即代表该指标依赖这张表 |
| 问数口径 | `mart_chat_query.metric_code` | 指标 -> 已登记问数契约 |
| 看板 | `visual_dashboard_item.datasource_id` 关联 `visual_dashboard` | 组合部署有效；BI 独立库时为空 |

权限沿用数据地图可见性：无授权用户得到 `404 NOT_FOUND`，不泄露资产存在性。

## 2. 使用与样例

```bash
curl -H "Authorization: Bearer $TOKEN" \
  http://localhost:8099/api/meta/impact/mt_pr2_ads_region_gmv
```

对 ADS 表的回答包含 `region_gmv` 指标、问数登记 `cq_pr2_region_gmv` 与看板 `dash_pr2_region_gmv`；对上游 DWS 表的回答会列出下游 `pr2_ads_region_gmv`。

典型排障路径：

1. 作业/节点失败 → 用节点的输出表 id 调本接口；
2. 看 `metrics` 找到受影响指标与口径，`chatQueries` 确认是否已被问数消费；
3. 看 `dashboards` 通知看板负责人；必要时把 `downstreamTables` 逐个下钻。

## 3. 验收

```bash
scripts/verify-impact-analysis.sh   # 6 项：ADS 全链路引用、上游下游表、跨项目隔离
```

实测 **8/8 PASS**（含实时血缘关联与跨项目隔离）。

## 4. 实时血缘关联（GOV-01）

`realtimeJobs` 分块依赖 RT-02 的运行关联：从 `flink_table_lineage`（Flink 资产版本解析出表级上下游）按 `target_asset_id/source_asset_id` 回查，并左连 `flink_deployment` 带出运行状态与 `engine_job_id`。故障处置时可以看到“哪些实时作业在读/写这张表、最近一次运行什么状态”。

`scripts/verify-impact-analysis.sh` 第 5 段会自动创建/复用示例实时资产（`pg_001/gov01_rt_orders`）、触发血缘解析，并断言影响分析返回该作业（当前共 8 项检查）。

## 4. 边界

- 实时作业（Flink）与表级血缘尚未接入；当前只覆盖离线表血缘。
- 指标匹配基于表达式/模型定义中的表名与数据源，未解析动态 SQL。
- BI 独立库（`data_khaos_bi`）与主库分离部署时，看板分块为空并给出提示；需要时可在 BI 侧做同样的聚合后合并。
