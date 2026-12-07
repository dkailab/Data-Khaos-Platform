# OPS-01 首个生产试点

前置：PAAS-03 契约、BI-02 查询收敛、BICHAT-01/02。本文记录本机可复现的备份恢复、升级回退、负载容量与故障处置证据。

## 1. 环境与账号

- Docker Desktop（macOS），Compose 主栈 + `--profile chat`（独立留痕库）+ `--profile edge`。
- 两个项目、四个账号：`pg_001 PG_RETAIL`（zhangsan 负责人）、`pg_002 PG_MARKET`（lisi 负责人，同时是 pg_001 成员）；受限账号 wangwu 无 PR2C 发布可见性。
- 关键库：`data_khaos`（管理+分区+审计）、`data_khaos_chat`（问数留痕）、`data_khaos_bi`（BI 独立库）。

## 2. 备份与恢复

```bash
scripts/paas-backup.sh                 # 整库逻辑备份 + 行数快照 + schema_version 清单
scripts/paas-restore.sh                # 恢复到 data_khaos_restore，逐项断言
```

实测（2026-12-07）：备份 950KB / **2–3s**；恢复到独立 schema **3–4s**；断言 **9/9 PASS**：

- `pr2_ads_region_gmv` 两日总额 `359.50` / `648.00`；
- 项目组 4 个、`pgm_002` 授权行、`mart_chat_query(region_gmv)` 登记均在；
- `pipeline_partition_publication` 可按业务日查到已发布记录；调用审计非空；
- `schema_version` 条目数一致且最新迁移 049 在册。

**丢失窗口**：当前为逻辑备份快照，RPO = 备份周期；未接入 binlog/增量复制，需另行补齐。

**升级回退**：`db-migrate.sh apply` 重复执行只跳过已应用条目（幂等）；结构回退用 `paas-restore.sh --from <旧备份>` 恢复到任意 schema 验证，BI/BIChat 另有 `bi-rollback.sh` / `chat-rollback.sh` 的行数比对回退。

## 3. 负载、新鲜度与容量

入口：`scripts/verify-ops-load.sh`（两账号分摊并发），报告见 [load-report.md](../assets/ops-01/load-report.md)。

| 项 | 结果 |
| --- | --- |
| 顺序基线（10 次） | OK=10/10，均值 ~100ms，p95 ~110ms |
| 并发 20 路 | OK=20/20，均值 ~400ms，p95 ~470ms，最长 ~500ms |
| 发布证据时效 | 响应含 `publishedAt`，与 `bizDate` 对应 |
| 金额一致性 | 并发下所有回答均为 `648.0`（同一发布批次） |

建议阈值（待真实业务校准）：问数 p95 > 1500ms 或错误率 > 1% 告警；单实例并发 ≤ 20 路；离线日更数据超 24h 未更新告警；单点服务恢复目标 ≤ 5 分钟。

## 4. 故障处置记录（停 dk-query）

1. 现象：停止 `dk-query` 后，BIChat 立即返回 `status=UPSTREAM_ERROR`（HTTP 200，R.code=0，日志有 `[chat] 契约调用失败`），不伪装可用。
2. 定位：组合日志（`scripts/capture-bichat-logs.sh`）显示链路在 `GET /api/data/v1/order-region-gmv` 中断；网关请求日志与 chat 留痕同 `requestId` 对齐。
3. 影响面：PaaS 契约与 BI 看板同样不可用；问数登记（mart）不受影响。
4. 恢复：重启 `dk-query`，Nacos 注册生效后问数回到 OK，**从停服到恢复约 17–32s**（脚本实测区间）。

## 5. 告警闭环（站内通知）

真实故障注入后自动产出可定位的站内告警，恢复后补发恢复通知：

```bash
scripts/verify-ops-alerts.sh   # 6 项；停 dk-query -> UPSTREAM_ERROR -> 告警 -> 恢复 -> 收件箱核对
```

告警内容包含：项目（pg_001）、影响分区（bizDate）、指标（region_gmv）、PaaS 版本、基线 `requestId` 与发布批次、故障服务与契约路径、恢复命令（`docker compose ... up -d query`）。实测 **6/6 PASS**：告警与恢复通知均可在 `/api/notify/inbox` 查到，推送记录 `status=1` 可审计。

同时修正了契约调用的异常映射：网关负载均衡等待、连接中断等非 `RestClientException` 也会被折叠为 `UPSTREAM_ERROR`，页面/接口不再返回笼统的「系统繁忙」。

## 6. 已知边界

- 未做真实 DolphinScheduler/Flink 集群容量测试；并发基线来自本机容器规格。
- 告警目前由演练脚本在探测到故障/恢复时发送，尚未做常驻阈值采集器；通知渠道（站内信）与模板已验证可用。
- 增量备份（binlog）与跨机容灾未纳入本次演练。
