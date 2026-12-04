# 数仓消费契约（PAAS-03）

面向 BI 与外部消费方的最小接口约定，首发资产为订单地区成交额 `mt_pr2_ads_region_gmv`。
契约版本 v1，路径包含 `/v1/`。实现入口：[查询控制器](../data-khaos-query/src/main/java/com/datakhaos/query/controller/WarehouseQueryController.java)
· [契约模型](../data-khaos-query-api/src/main/java/com/datakhaos/query/api/model/OrderRegionGmv.java)
· [受管查询](../data-khaos-query/src/main/java/com/datakhaos/query/service/MaterializationQueryService.java)。

## 1. 身份与入口

| 调用方 | 请求头 | 适用场景 |
|---|---|---|
| 登录用户 | `Authorization: Bearer <JWT>` | 工作台、BI 页面、下钻与导出 |
| 应用凭据 | `Authorization: Bearer dkwh_...` | 服务间/外部应用，受配额与调用审计约束 |

- 入口为网关，默认 `http://localhost:8099`；生产按部署域名替换。
- 应用凭据明文只在签发时返回一次，之后只保留摘要；凭据可并存多枚用于滚动轮换，共用同一应用配额。
- 内置管理员（`system`）不能签发机器凭据，签发人必须是项目成员且具备 `task:develop`。

## 2. 固定资产契约：`GET /api/data/v1/order-region-gmv`

```
GET /api/data/v1/order-region-gmv?bizDate=2026-11-17
Authorization: Bearer <JWT 或 dkwh_ 凭据>
```

| 字段 | 类型 | 说明 |
|---|---|---|
| `bizDate` | string | 业务日 `YYYY-MM-DD`，原样回显；缺省或非法返回 `400` |
| `publicationId` | string | 生产该分区的发布实例 ID（`pipeline_instance.id`）；下钻与导出据此绑定发布批次 |
| `qualitySnapshotId` | string | 该运行质量门禁的快照 ID，结论为 `PASS` |
| `publishedAt` | string | 发布提交时间，**UTC**，不带偏移后缀（如 `2026-12-04T01:46:48.773496` 即北京时间 09:46:48） |
| `truncated` | boolean | 是否因行数上限截断；当前上限 100 行，多查 1 行仅用于判断截断 |
| `rows[].region` | string | 地区维度，按 `region` 升序 |
| `rows[].gmv` | string | 成交额，单位**元**，固定两位小数（目标列 `DECIMAL(14,2)`） |

实测响应（2026-12-04，账号 `lisi`，项目 `pg_001`）：

```json
{
  "code": 0, "msg": "操作成功",
  "data": {
    "bizDate": "2026-11-17",
    "publicationId": "2128667304354500610",
    "qualitySnapshotId": "2128667304125698049",
    "publishedAt": "2026-12-04T01:46:48.773496",
    "truncated": false,
    "rows": [
      { "region": "华东", "gmv": "300.50" },
      { "region": "华北", "gmv": "59.00" }
    ]
  }
}
```

18 日为 `华东 150.00 + 华北 88.00 + 华南 410.00`，合计 **648.00 元**；
17 日合计 **359.50 元**。两日 `publicationId` / `qualitySnapshotId` 均可在运行证据中回查。

## 3. 分区状态：`GET /api/query/warehouse/v1/materializations/{assetId}/status`

```
GET /api/query/warehouse/v1/materializations/mt_pr2_ads_region_gmv/status?bizDate=2026-11-17
```

返回 `assetId`、`bizDate`、`publicationId`、`qualitySnapshotId`、`publishedAt`，不返回业务行。
成功表示：存在质量通过的发布、调用者有资产可见性、目标版本的物化标记与发布一致。
该接口用于「查询前探活」，与固定契约的元数据必须指向同一次发布。

## 4. 版本化 API（项目内）

| 用途 | 路径 |
|---|---|
| 消费 | `GET /api/data/v1/projects/{projectId}/apis/{apiCode}/versions/{version}` |
| 管理 | `/api/query/warehouse/v1/projects/{projectId}/apis`（草稿、发布、下线、授权） |

草稿不可调用；发布后才可签发凭据；下线或回收授权后立即失效。版本号单调递增，破坏性变更必须升版本。

## 5. 行为约定

业务异常统一返回 HTTP 200 + 非 0 的 `R.code`（配额例外，与 HTTP 一致）。

| 场景 | HTTP | `R.code` | `msg` / 客户端动作 |
|---|---|---|---|
| 已发布空分区（当日零行） | 200 | 0 | `rows: []`，仍带 `publicationId`/`qualitySnapshotId`/`publishedAt` |
| 未发布、质量未通过、发布早于质量门禁 | 200 | 404 | `该业务日没有可查询的质量通过发布`；提示等待当日发布 |
| 跨项目 / 资产不可见 | 200 | 404 | `资产发布不可见`；不得回退到旧值 |
| 目标表存在行列策略 | 200 | 403 | `目标表存在行列策略，暂无受管物化查询` |
| 发布后目标版本标记不一致 | 200 | 5001 | `物化版本正在更新，请刷新后重试`；可重试一次 |
| 凭据伪造、吊销、过期 | 200 | 401 | 重新签发，不得复用旧明文 |
| 应用停用或授权已回收 | 200 | 403 | 联系项目管理员重新授权 |
| 超出应用配额 | 429 | 429 | 按 `Retry-After` 等待下一窗口 |
| API 版本已下线 | 200 | 404 | 升级到在售版本 |
| 网关/查询服务不可用 | 502/503 | — | 按可重试失败处理，禁止使用缓存的旧结果 |

补充约定：

- **时区**：`bizDate` 为业务本地日（`Asia/Shanghai`），`publishedAt` 为 UTC；跨时区消费方自行换算。
- **精度**：金额以字符串返回，保留两位小数，避免浮点误差；单位统一为元。
- **顺序与截断**：按地区升序稳定排序；`truncated=true` 时响应只覆盖前 100 行，需按地区拆分查询。
- **发布一致性**：读前读后各校验一次物化标记，发布期间不返回跨版本混合结果。

## 6. 审计与发布绑定

- 每次应用调用记录 `requestId`、`appId`、API 版本、`resultCode` 与发布证据（`publicationId`、`qualitySnapshotId`）。
- 按 `requestId` 可追回到授权结果、版本与发布批次；超额调用同样留痕（`resultCode=429`）。
- 同日重发后，新请求返回新的 `publicationId`，审计指向新发布；持有旧 `publicationId` 的下钻/导出应提示刷新，刷新后绑定新批次。
- 查询接口拒绝返回与发布记录不一致的分区：先查目标版本标记，再执行查询，最后复核标记。

## 7. 验收记录（2026-12-04）

| 项 | 命令 / 动作 | 结果 |
|---|---|---|
| 契约与凭据（审批关闭） | `DK_PASSWORD=admin123 bash scripts/verify-warehouse-api.sh` | 19/19 通过（签发、机器调用、固定契约、伪造拒绝、跨项目、吊销、下线、回收） |
| 契约与凭据（审批开启） | 同上，加 `DK_APPROVER_TOKEN=<zhangsan JWT>`，并把 query 的 `DATA_KHAOS_WAREHOUSE_APPROVAL_REQUIRED` 置 `true` | 22/22 通过（未审批发布被拒 403、提交审批、拒绝自审、审批人批准、发布成功） |
| 应用与配额 | `DK_PASSWORD=admin123 bash scripts/verify-warehouse-apps.sh` | 27 项通过（双应用、429、额度独立、轮换、停用、撤权、审计、委派凭据） |
| 空分区 | 触发 `wf_pr2c_orders` 于 `2026-11-16`（源订单无行） | 全链路 SUCCESS；契约 `code=0`、`rows=[]`，`publicationId=2128668229395664897`、快照 `2128668229120724993` |
| 有权限用户 | `lisi`（`pg_001`）调固定契约 | `code=0`，17 日 359.50 元 / 18 日 648.00 元 |
| 跨项目用户 | `wangwu`（`pg_003`）调固定契约 | `code=404`，`资产发布不可见` |

未实测项（按第 5 节约定实现，需专门造数）：

- 截断：需要单日超过 100 个地区才会出现 `truncated=true`，当前样例只有 3 个地区。
- 服务不可用：需要停用 query 或断开网关，属于部署级演练。
- 发布后物化标记不一致：需要直接篡改 `dk_materialization_version`，验收脚本未包含。

验收前置由迁移保证：`042-migrate-paas-ads-materialization.sql` 为 `pipe_pr2b_ads` 开启受管物化，
`809-seed-paas-consumers.sql` 提供 `lisi`/`wangwu`/`zhangsan` 演示口令（`zhangsan` 为同项目审批人）
与 `pg_001` 的 ADS/DWS 表授权。未授权用户看不到上游 DWS 表时，证据链会因血缘不可见而缺少质量快照，
因此两侧都要授权。

## 8. 固定版本与调用命令

本契约在下列版本通过验收（2026-12-04）：

| 组件 | 镜像 | 镜像 ID |
|---|---|---|
| 查询 | `data-khaos-query:latest` | `9bda937ad536` |
| 管道 | `data-khaos-pipeline:latest` | `d1e554936cf6` |
| 工作流 | `data-khaos-workflow:latest` | `3fafff11364b` |
| 元数据 | `data-khaos-metadata:latest` | `7242dd44b658` |

代码基线：`ee3338d`（含 `fc9300d` 的双日验收脚本）。启动与升级：

```bash
scripts/paas-up.sh              # 构建并启动 PaaS（13 个服务）
bash scripts/db-migrate.sh apply --with-demo   # 结构 + 演示数据（含 042/809）
```

最小调用：

```bash
TOKEN=$(curl -s -X POST -H 'Content-Type: application/json' \
  -d '{"username":"lisi","password":"admin123"}' \
  http://localhost:8099/api/auth/login | jq -r .data.token)

curl -s "http://localhost:8099/api/data/v1/order-region-gmv?bizDate=2026-11-17" \
  -H "Authorization: Bearer $TOKEN" | jq .
```

## 9. 兼容性策略

- v1 内允许新增字段（消费方必须忽略未知字段）；字段语义、单位、精度、错误码不改。
- 破坏性变更（改路径、改金额单位、移除字段、改变权限边界）发布 v2，并保留 v1 至少一个发布周期；
  切换步骤：新版本并行发布 → 消费方切换 → 观察审计无 v1 调用 → 下线 v1。
- 发布/下线以 API 版本为单位；指定版本下线后，旧凭据立即失效，不自动降级到其它版本。
