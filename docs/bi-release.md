# BI 独立发布与存量迁移（BI-03）

前置：[BI 查询网关](bi-query-gateway.md)（BI-02）。BI 的所有取数已统一经 PaaS 网关执行，本文只解决「BI 管理数据独立成库、可单独构建/启停/备份/升级/回退」的问题。

## 1. 范围与边界

复用现有 `data-khaos-visual` 服务与 `data-khaos-web` 工程，不新造前端与后端。

- **独立 schema**：BI 管理表迁到独立库 `data_khaos_bi`；PaaS 仍用 `data_khaos`。
- **独立网络**：BI 的 MySQL 同时挂在 PaaS 网络 `dk-net`（供 visual 连接）和隔离管理网络 `data-khaos-bi-net`，账号与数据卷独立。
- **独立账号**：`bi_app` 只授予 `data_khaos_bi` 的 SELECT/INSERT/UPDATE/DELETE，看不到 `data_khaos`。
- **单实例不冲突**：`docker/docker-compose.bi.yml` 是主 compose 的**覆盖文件**，复用同一个 `dk-visual` 容器与应用名 `data-khaos-visual`——BI 版不是第二个 visual，只是同一个实例换数据源。任何时刻只有一个实例注册 Nacos，`/api/visual/**` 不存在多实例负载均衡。切换用 `bi-up.sh` / `paas-up.sh --with-visual`，不会并存。
- **不覆盖**：多项目隔离的权限语义（当前 `project_id` 仅落列，未参与查询过滤）；DM8 实测；Web 静态资源的 BI 专用打包（继续复用现有前端工程）。

## 2. visual 在用表盘点

盘点方式：枚举 `data-khaos-visual` 的 `@TableName` 实体与 Mapper，再与库内实际表核对。

| 表 | 用途 | BI-03 处理 |
| --- | --- | --- |
| `visual_dashboard` | 仪表板 | 迁入 `data_khaos_bi`，新增 `project_id` |
| `visual_dashboard_version` | 版本快照 | 迁入 |
| `visual_dashboard_item` | 组件 | 迁入 |
| `visual_board` / `visual_dashboard_board` | 分析板（两套并存，与主栈一致） | 迁入 |
| `visual_dataset` | 数据集 | 迁入，新增 `project_id` |
| `visual_item_linkage` | 组件联动 | 迁入 |
| `visual_dashboard_template` | 模板 | 迁入 |
| `visual_adhoc_query` / `visual_adhoc_history` | 即席查询收藏与历史 | 迁入 |
| `portrait_tag_category` / `portrait_tag` / `portrait_user_tag` | 用户画像（visual 服务运行时依赖） | 一并迁入；产品页可由模块配置开关 |
| `visual_dashboard_page` | 历史遗留，无实体、无数据 | **不迁**（0 行且无代码引用） |

`project_id` 由迁移 `db/migrate-bi-project-id.sql` 同时加到主库与 BI 库，保证双向同步列清单一致；存量行留空，由管理端补录。

## 3. 迁移与搬迁

- 结构：`db/migrate-bi-schema.sql`（阶段 `bi`）建库建表；`db/migrate-bi-project-id.sql`（阶段 `schema`）补项目列。两处登记：主清单 `db/migrations.tsv`（044/045）与 BI 清单 `db/migrations.bi.tsv`。
- BI 库只用 BI 清单：`DK_MIGRATIONS=db/migrations.bi.tsv DK_DB_NAME=data_khaos_bi bash scripts/db-migrate.sh apply --phase bi`，避免在 BI 库重建 PaaS 表。
- 数据：**迁移脚本不搬数据**，由 `scripts/bi-cutover.sh` 在明确写入边界下拷贝并逐表比对（见第 5 节）。

## 4. 构建 / 启动 / 备份 / 升级 / 回退入口

```bash
# 构建 + 启动（空 BI 库）
bash scripts/bi-up.sh

# 从 PaaS 源库搬存量数据后启动（会先停写、备份、逐表比对）
bash scripts/paas-up.sh --no-smoke            # 先把主栈 visual 停掉也可，避免双注册
bash scripts/bi-up.sh --copy-from

# 切回组合部署（visual 指回 data_khaos）
bash scripts/bi-down.sh
bash scripts/paas-up.sh --with-visual

# 升级：备份 → 迁移 → 校验 → 重启
bash scripts/bi-upgrade.sh --restart

# 回退：恢复最近备份并逐表比对行数（--yes 跳过确认）
bash scripts/bi-rollback.sh --yes

# 切换/补录
bash scripts/bi-cutover.sh --stop dk-visual              # 源库 → BI 库
bash scripts/bi-cutover.sh --sync-back --stop dk-visual  # BI 库 → 源库（回退补录）
bash scripts/bi-cutover.sh --rehearse-empty                 # 空库演练

# 账号与授权核对
bash scripts/bi-db-account.sh --check
```

镜像与构建：`scripts/bi-up.sh` 用主 compose + 覆盖文件构建/启动（`--profile visual`），镜像与组合部署同为 `data-khaos-visual`。覆盖文件把 `MYSQL_HOST/MYSQL_DATABASE/MYSQL_USERNAME/MYSQL_PASSWORD` 指向 `dk-bi-mysql` 与 `bi_app`，`PAAS_GATEWAY_URL` 仍为网关服务名；本机开发可改 `http://127.0.0.1:8099`，Linux 部署保持服务名或改为可达网关地址。

## 5. 写入边界与回退路径

切换（`--copy`）固定顺序：停写（`--stop`）→ 目标建结构 → 源库行数快照 → 源库 BI 表备份（gzip）→ `INSERT IGNORE` 拷贝 → 逐表行数比对 → 打印旧链接清单 → 恢复写入方。任何一步失败即中止并自动拉起先前停掉的容器。

回退分两种，均需先备份：

1. **BI 版本回退**：`bi-rollback.sh` 停 `dk-visual` → 重建 `data_khaos_bi` → 灌入备份 → 按备份的行数快照逐表比对 → 重启服务。备份里自带当时的 `schema_version`，恢复到旧备份后应再跑一次 `bi-upgrade.sh --restart` 把迁移登记对齐到当前清单（结构本身由迁移幂等保证）。
2. **切换回滚（BI → 源库）**：先用 `bi-cutover.sh --sync-back` 把切换后 BI 侧新增的行补录回 `data_khaos`（`INSERT IGNORE`，已有行不覆盖），再决定源库侧是否需要停 BI 服务改指回 `data_khaos`。

## 6. 兼容矩阵与发行记录

| 项 | 值 |
| --- | --- |
| BI 版本 | bi-1.0（2026-12-04，工作区基于 Git `01deddc`，含 BI-03 未提交改动） |
| 镜像 | 与组合部署共用 `data-khaos-visual`（同一 `MODULE=data-khaos-visual`）；BI 版差异只在环境变量与独立数据源 |
| 支持的 PaaS 版本 | PaaS 1.0.0（PAAS-03 契约：`GET /api/data/v1/order-region-gmv`、`POST /api/query/execute`） |
| 数据库 | MySQL 8.0（实测）；达梦 DM8 未实测，需按 `db/init.sql` 另行验证 |
| JDK / 基础镜像 | temurin 17-jre-jammy |
| 依赖的外部能力 | Nacos 注册、PaaS 网关 `/api/visual/**` 路由、Redis（可选） |

组合入口（同一会话同时使用 PaaS 与 BI）：PaaS 主栈保持 `--profile visual` 关闭，只让 BI 版注册 `data-khaos-visual`，避免网关在两实例间负载均衡；Web 仍走现有前端工程（`data-khaos-web`）。

## 7. 验收记录（2026-12-04 本机，Docker Desktop 11.67GB）

### 7.1 空库演练

- `bi-up.sh`：起 `dk-bi-mysql`、建 `bi_app`、迁移建表、用覆盖文件重建 `dk-visual` 指向 BI 库（全程只有一个 visual 实例）。
- 结果：迁移 044 应用 1 条；`dashboard/page` 返回 `code=0 total=0`；旧链接 `dash_pr2_region_gmv` 返回 `code=404 仪表板不存在`（预期）。
- 账号隔离：`bi_app` 可见库仅 `data_khaos_bi/information_schema/performance_schema`，不可见 `data_khaos`。

### 7.2 存量副本演练

- `bi-cutover.sh --stop dk-visual`：源 `data_khaos` → 目标 `data_khaos_bi`，13 张表逐表行数一致（3/5/1/9/0/22/5/4/3/0/6/16/59），133 条 INSERT。
- 旧链接：`/api/visual/dashboard/dash_pr2_region_gmv` 返回 `code=0`，名称「PR2 订单地区成交额」。
- Web 复核：浏览器打开 `/visual/dashboard/view/dash_pr2_region_gmv` 显示 648.00 与发布证据（[截图](../assets/bi-03/dashboard-independent.png)）。
- 订单全链路：`scripts/verify-order-dashboard.sh` **14/14 PASS**（648.00 / 359.50 / 华南 410.00 / CSV 同发布 / 未发布 404 / 旧发布 5001 / 受限账号拒绝）。

### 7.3 重启 / 回退 / 升级期间的 PaaS 联动

- 在 BI 版实例上重启 `dk-visual` 后：经网关读取已发布分区 `2026-11-18`，`publicationId=2128680435994710017`、`qualitySnapshotId=2128680435698798593`、合计 648.00。
- 同一窗口触发一次离线工作流：`POST /api/workflow/wf_pr2c_orders/trigger`（bizDate=2026-11-17）→ runId `2128758837530120194`，最终 `SUCCESS`。
- 回退演练：BI 库恢复到基线备份，13 张表行数与快照全部一致；恢复后 `verify-order-dashboard.sh` 仍 14/14 PASS。
- 升级入口：`bi-upgrade.sh --restart` 执行成功（备份 + 迁移跳过 + 校验异常 0 + 重启）。

### 7.4 切换后新增内容的补录路径

- 在 BI 库插入演练看板 `dash_bi03_rollback_drill`（BI 库 dashboard 9→10，源库仍 9）。
- `bi-cutover.sh --sync-back`：源库 9→10，其余 12 张表行数不变（只补不覆盖）。
- 再次回退 BI 后该看板从 BI 库消失（9），但源库保留（10），补录路径成立；演练数据已清理。

## 8. 已知边界

- `project_id` 目前只落列，未参与 BI 侧过滤或鉴权；项目切换/撤权清空结果仍需后续任务实现。
- 迁移 SQL 为 MySQL 方言；DM8 需另行验证（含 `DELIMITER` 存储过程写法）。
- `bi-up.sh` 的空库模式不装演示数据；需要样例看板时用 `--copy-from` 或在 BI 库执行 `db/seed-datasets.sql`、`db/seed-dashboards.sql`。
- 网关 `/api/visual/**` 是共享路由：BI 独立部署期间不要同时启用主栈的 `--profile visual`。
