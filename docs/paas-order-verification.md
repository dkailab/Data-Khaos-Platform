# 订单双日与质量门禁验收

PAAS-02 的可复跑验收：一条命令跑完 `ODS → DWD → DWS → 质量门禁 → ADS`，核对金额、发布批次与失败注入行为。

前置是 [PAAS-01 部署](deployment.md#22-新装部署) 已验收的环境（`wf_pr2c_orders`、`pr2_orders_src` 两日数据、门禁规则都在迁移里）。

```bash
bash scripts/verify-paas-orders.sh              # 全量：重算 17/18 日、幂等重放、失败注入与恢复
bash scripts/verify-paas-orders.sh --readonly   # 只校验现状与证据链，不触发运行
```

脚本直连 `workflow:8093`、`metadata:8085`，用系统身份头调用，不依赖浏览器登录；需要 `dk-mysql` 容器与 `python3`。

## 断言

**双日产出**：`pr2_ads_region_gmv` 在 `2026-11-17` 为 359.50 元（2 行），`2026-11-18` 为 648.00 元（3 行）。重算后金额与行数不变，相邻日不受影响。

**幂等与重放**：同一 `requestId` 再次触发返回 `state=DUPLICATE` 与原 `runId`，`workflow_run` 里同键只有一条；换请求键触发得到新运行，金额一致。

**证据链**：从 `pipeline_partition_publication`（视图，每个分区取最新一次成功发布）拿到 `publicationId` → `workflowRunId` → `GET /api/meta/run-evidence/{runId}` 拿到 5 个节点、门禁快照与输入输出资产 → `GET /api/meta/assets/mt_pr2_ads_region_gmv/evidence?bizDate=` 反向查回生产该分区的运行与质量来源表。

**门禁阻断**：把 DWS 任务查询改成 `SUM(amount) + 1` 制造金额差异（只改写入逻辑，不动源表），触发 18 日运行后：门禁节点 FAILED、ADS 节点 SKIPPED、该运行没有 ADS 实例、失败运行保留独立快照、已发布分区仍按旧值可读、发布视图仍指向旧批次。还原查询后重跑，金额恢复 648.00，发布视图切到新实例。

## 实测记录

2026-12-04，本机 Docker Desktop，镜像重建后：

| 项 | 17 日 | 18 日 |
| --- | --- | --- |
| 金额 / 行数 | 359.50 / 2 | 648.00 / 3 |
| `runId` | 2128663059960745985 | 2128663143888769025 |
| `publicationId` | 2128663086574981121 | 2128663170406535169 |
| `qualitySnapshotId` | 2128663086300041218（PASS 4/0） | 2128663170173538305（PASS 4/0） |
| 失败注入 `runId` | — | 2128663102889447426（FAILED） |
| 失败快照 | — | 2128663128947724289（FAIL 3/1） |

共 52 项断言全部通过。

## 排查

- **发布字段为空**：`pipeline_instance` 的 `target_datasource_id` / `target_database_name` / `published_at` 由 pipeline 服务写入。镜像旧于代码时这三个字段恒为 `NULL`，发布视图就查不到任何分区，表现为「ADS 有数据、但没有 publicationId」。跑验收前先 `bash scripts/paas-up.sh`（默认重建镜像），或 `--no-build` 前确认镜像构建时间晚于代码提交时间。
- **同日重复触发被拒 `RUN_ALREADY_ACTIVE`**：同一 `(wfId, bizDate)` 只允许一条活跃运行。等前一条到终态，或清理残留 `workflow_bizdate_lock`。
- **重放返回 `ACCEPTED` 而不是 `DUPLICATE`**：请求里的 `requestId` 必须是**原始幂等键**，不是上一次返回的 `runId`。
- **注入后仍能查到旧快照**：`dquality_snapshot` 按运行分别留存，失败运行有自己的快照；查「当前有效」要看发布视图，不是最新快照。
