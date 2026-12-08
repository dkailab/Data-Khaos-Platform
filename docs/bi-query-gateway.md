# BI 查询经 PaaS 网关受控执行

维护者 **dkailab**。本文记录 BI-02「收敛查询与权限」的调用链、配置、迁移清单和验收结果。

## 1. 目标与边界

BI 的数据集预览、图表渲染/刷新、下钻、即席查询和导出，统一改为：

1. BI 不持有数据源执行能力，也不在本地改写行/列权限；
2. BI 把当前用户的 `Authorization` 转发给可配置的 PaaS 网关；
3. 网关校验 JWT，重写 `X-User-Id / X-Username` 并剥离客户端传入的角色头；
4. PaaS 查询服务完成 SQL 审核、表权限校验、行/列策略改写、数据源执行和查询历史；
5. 订单看板沿用 `GET /api/data/v1/order-region-gmv` 契约，读取已发布分区与质量证据。

```
浏览器 ──Bearer JWT──► BI（visual）
                         │  Authorization 原样转发
                         ▼
                  PaaS 网关（AuthGlobalFilter）
                         │  X-User-Id / X-Username
                         ▼
                  data-khaos-query
                    ├─ SqlAuditUtil
                    ├─ 表权限（PERMISSION_CHECK=true 时）
                    ├─ SqlRewriteEngine 行/列策略
                    └─ DatasourceApiClient.executeRaw
                         │
                         ▼
                      目标数据源
```

BI 侧不再直接调用 `DatasourceApiClient.executeRaw`，也不再自行查询权限策略或改写 SQL。

## 2. 配置

| 配置项 | 环境变量 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `data-khaos.bi.gateway-url` | `PAAS_GATEWAY_URL` | `http://data-khaos-gateway` | 无点号的主机名按注册中心服务名解析；IP、域名、`localhost` 按绝对地址使用 |
| `data-khaos.bi.query-path` | `PAAS_QUERY_PATH` | `/api/query/execute` | 受控 SQL 查询入口 |

Compose 的 `visual` 服务已显式声明这两个变量（[docker-compose.yml](../docker/docker-compose.yml)）。本地直接运行 JVM 时，注册中心返回的是容器内网地址，宿主机不可达，需要改为端口映射地址：

```bash
PAAS_GATEWAY_URL=http://127.0.0.1:8099 \
  java -jar data-khaos-visual/target/data-khaos-visual-1.0.0-SNAPSHOT.jar
```

容器部署保持默认服务名即可；独立部署 BI 时把 `PAAS_GATEWAY_URL` 指向独立 PaaS 网关的地址。

## 3. 迁移清单

| 入口 | 原执行方式 | 现执行方式 |
| --- | --- | --- |
| `DatasetService.preview` | `VisualService.executeAdhoc` → 本地审核/权限 → 直连数据源 | `BiGatewayClient.execute` → 网关 → `/api/query/execute` |
| `DatasetService.queryChart` | 同上 | 同上 |
| `VisualService.executeItem`（普通图表） | 直连数据源，本地权限改写 | `executeOnDataSource` → `BiGatewayClient.execute` |
| `VisualService.drillItem`（普通图表下钻） | 直连数据源 | 同上 |
| `VisualService.executeAdhoc` | 本地 SQL 审核 + 表权限 + 行/列改写 + 直连 | 本地仅做 `SqlAuditUtil`/参数解析，其余交给 PaaS；失败也写入即席历史 |
| `VisualService.exportAdhoc` | 复用 `executeAdhoc` 结果 | 复用同一受控查询结果 |
| `OrderDashboardService.execute/drill/trend` | 直连查询服务并自行校验 JWT | `BiGatewayClient.orderRegionGmv` → 网关 `/api/data/v1/order-region-gmv` |
| `VisualService.exportOrderDrill` | 复用订单下钻 | 复用同一发布校验后的下钻结果 |
| 前端 `src/api/visual.ts` | 仍按原路径请求 BI | 路径不变；权限与查询失败由统一响应拦截器提示 |

对应删除的本地能力：

- `VisualService` 中的 `DatasourceApiClient`、`PermissionApiClient`、`SqlRewriteEngine`、表名提取与表权限校验；
- `OrderDashboardService` 中的 JWT 解析、`MetadataHolder` 用户校验和 `WarehouseQueryClient` 直连；
- `DatasetService.preview` 吞掉查询异常的逻辑，改为向上返回具体错误。

`OrderRegionGmv` 和 `WarehouseQueryClient` 仍保留在 `data-khaos-query-api`，但只作为网关契约客户端使用，不再由 BI 直连查询服务。

## 4. 错误映射

| PaaS/网关结果 | BI 行为 |
| --- | --- |
| 401 / 令牌过期 | 返回 `401`，前端跳转登录 |
| 403 / 无表权限、无发布权限 | 返回 `403`，提示无查询权限 |
| 404 / 业务日无发布 | 返回 `404`，提示该业务日没有可查询发布 |
| 5xx / 连接失败 / 超时 | `5000`，`PaaS 查询暂不可用，请稍后重试`（订单契约：`暂时无法读取数仓发布，请重试`） |
| SQL 审核或 PaaS 业务错误 | 原样透传 `code`/`msg` |

看板组件加载失败时会清空该组件的旧结果并展示错误；刷新和分析板切换不会复用上一授权范围的结果。

## 5. 验收记录（2026-12-04）

环境：Compose 容器 `dk-visual` 经服务名 `http://data-khaos-gateway` 访问 PaaS；同一套断言也已在本地 JVM（`PAAS_GATEWAY_URL=http://127.0.0.1:8099`）复跑。前端 `http://localhost:5173`，账号 `lisi/admin123`、`zhangsan/admin123`、受限账号 `wangwu/admin123`。

| 场景 | 请求 | 结果 |
| --- | --- | --- |
| 订单看板经网关读取发布 | `POST /api/visual/item/it_pr2_01/execute?bizDate=2026-11-18` | `648.00`；页面截图见下 |
| 订单地区明细 | `it_pr2_02` | 华东 150.00 / 华北 88.00 / 华南 410.00 |
| 订单下钻 + 导出 | `POST /api/visual/item/it_pr2_02/drill`、`.../drill/export` | 返回同一 `publicationId`，CSV 166 字节 |
| 普通图表渲染 | `POST /api/visual/item/it_d1_01/execute` | `amount=8039769893` |
| 图表下钻 | `POST /api/visual/item/it_d1_05/drill` | 返回 `channel=官网直营` 的单行结果 |
| 数据集预览 | `POST /api/visual/dataset/preview` | 返回 `amount` 字段与聚合值 |
| 数据集图表聚合 | `POST /api/visual/dataset/query` | 生成聚合 SQL 并返回类目金额 |
| 即席查询 | `POST /api/visual/analysis/execute` | `cnt=27528` |
| 已保存图表重开 | 临时看板创建组件 → 重新读取 → 执行 | 配置、SQL 与结果均可恢复，测试后删除 |
| 用户身份透传 | `lisi` 与 `zhangsan` 分别执行普通图表 | `query_history.user_id` 分别为 `pg_user_002` / `pg_user_001` |
| 未登录 | 不带 `Authorization` 调用 | 网关返回 `401 登录已过期或未登录` |
| PaaS 不可用 | `PAAS_GATEWAY_URL=http://127.0.0.1:9999` 重启 BI 后刷新看板 | 每个组件展示「暂时无法读取数仓发布，请重试」，旧结果不保留 |
| 订单看板全量回归 | `DK_PASSWORD=admin123 bash scripts/verify-order-dashboard.sh` | 14/14 通过：18 日 648.00、17 日 359.50、趋势双点、华南下钻 410.00、CSV 同发布、未发布 404、旧发布 5001；受限账号 `wangwu` 的预览/下钻/导出均为 404 |

![订单看板经网关读取 648.00](assets/bi-02/order-dashboard-gateway.png)

![PaaS 不可用时看板展示查询失败](assets/bi-02/order-dashboard-paas-unavailable.png)

构建与测试：

```bash
mvn -q -pl data-khaos-visual -am -DskipTests package
mvn -q -pl data-khaos-query -am test
docker compose -f docker/docker-compose.yml --profile visual build visual
docker compose -f docker/docker-compose.yml --profile visual up -d visual
DK_PASSWORD=admin123 bash scripts/verify-order-dashboard.sh
```

## 6. BI 项目范围与撤权清空

看板/数据集带 `project_id`（BI-03 迁移），现在真正参与访问控制：

- `POST/PUT /api/visual/dashboard` 携带 `projectId` 时校验当前用户的项目组成员身份；
- `GET /api/visual/dashboard/page?projectId=` 只返回该项目下的看板；撤权后过滤立即收紧为无权限（403），即“原授权范围结果被清空”；
- 通用 SQL 表权限 `PERMISSION_CHECK=true` 已复验：授权用户放行、无授权 403、超管绕过。

```bash
scripts/verify-bi-project-scope.sh    # 6 项：归属创建、过滤可见、非成员拒绝、撤权清空、恢复
scripts/verify-query-permission.sh    # 3 项：lisi 放行 / wangwu 403 / admin 绕过
```

## 7. 未覆盖与后续

- BI 的看板、数据集和版本表当前没有 `projectId` 字段，项目切换与撤权后的结果清理需要在 BI-03 引入项目关联后，按项目上下文重新加载并清空旧结果；当前已验证身份切换、401 和查询失败时组件结果会被清空。
- `PERMISSION_CHECK` 默认仍为 `false`（沿用现有部署配置）。订单契约的受限账号已在上一节验证；通用 SQL 的 403 与行/列策略一致性应在打开该开关后，用两个具备不同表授权的账号复验。
- 独立网络、独立数据库账号的隔离验收属于 BI-03 独立发布范围，需在独立 Compose/网络中复跑本页第 5 节的请求。

## 8. 回滚

本次改动没有数据库迁移。回滚时恢复 `data-khaos-visual` 与 `data-khaos-query-api` 的代码并重建镜像即可；若只是临时切回旧网关，可通过 `PAAS_GATEWAY_URL`/`PAAS_QUERY_PATH` 调整目标，不涉及数据变更。
