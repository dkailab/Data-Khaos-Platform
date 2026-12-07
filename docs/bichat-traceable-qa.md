# BIChat 可追溯的只读问数（BICHAT-01）

前置：[BI 查询网关](bi-query-gateway.md) / [BI 独立发布](bi-release.md)。问数不直连数据库，只经 PaaS 网关调用**已登记**的只读契约。

## 1. 范围

首发只支持一个口径：**订单成交额（按地区）**，契约 `GET /api/data/v1/order-region-gmv`，业务日与 [PAAS-03 契约](paas-implementation-plan.md) 一致。

不做：写操作、任意 SQL、多轮对话状态、自然语言生成。解析器只做确定性收敛，歧义一律追问。

## 2. 问题输入与解析

服务 `POST /api/chat/query {"question": "...", "projectId": "..."}`（`projectId` 目前仅入审计）。

| 元素 | 规则 |
| --- | --- |
| 指标 | 「订单成交额 / 成交额 / GMV」→ `region_gmv`；其余一律 `CLARIFY`（未识别指标） |
| 日期 | `YYYY年M月D日`、`YYYY-MM-DD`、`YYYY/M/D`、`YYYY.M.D` |
| 维度 | 「按地区 / 分地区 / 各地区 / 地区」→ `pr2_region`；出现类别/品类/渠道等 → `CLARIFY`（未开放维度） |

歧义与拒绝追问的场景：

| 场景 | 状态 | 提示 |
| --- | --- | --- |
| 没有日期 | CLARIFY | 请补充业务日期（例如 2026-11-18） |
| 只有「X月X日」，缺年份 | CLARIFY | 同上（不猜年份） |
| 出现多个日期 | CLARIFY | 请指定一个业务日 |
| 日期非法（如 2026-02-30） | CLARIFY | 请按 yyyy-MM-dd 或「YYYY年M月D日」提供 |
| 未识别指标 / 未开放维度 | CLARIFY | 换问法或改用已开放维度 |

## 3. 可调用契约（白名单）

- 登记表：`mart_chat_query`（PaaS `data_khaos`），由 `db/migrate-bichat-registry.sql` 建表并播种首发口径；读写接口 `GET /api/mart/chat/queries`（只读、返回 `status=1` 的条目）。
- BIChat 侧 `ChatQueryRegistry` 每次问数前校验指标编码是否登记、契约路径是否为安全相对路径；未登记直接 `NOT_REGISTERED`，**不会**退化为任意地址调用。登记表 30 秒本地缓存。
- 取数实现 `HttpMetricProvider` 当前只接受 `metric_code=region_gmv`，转发调用方 `Authorization` 到登记路径，超时/异常直接映射为明确状态（不重试）。

配置项：

| 配置 | 环境变量 | 默认值 |
| --- | --- | --- |
| `data-khaos.chat.gateway-url` | `PAAS_GATEWAY_URL` | `http://data-khaos-gateway` |
| `data-khaos.chat.registry-path` | `CHAT_REGISTRY_PATH` | `/api/mart/chat/queries` |
| `data-khaos.chat.web-base-url` | `CHAT_WEB_BASE_URL` | `http://localhost:5173` |
| `data-khaos.chat.connect-timeout` | — | `2000` ms |
| `data-khaos.chat.read-timeout` | — | `8000` ms |
| `data-khaos.chat.paas-version` | `PAAS_VERSION` | `1.0.0` |

## 4. 回答结构与失败响应

```json
{
  "requestId": "uuid",
  "status": "OK",
  "answerText": "2026年11月18日订单成交额为 648.00 元（按地区：华东 150.00、华北 88.00、华南 410.00）。指标口径 ...；发布时间 ...；发布批次 ...；质量快照 ...。 http://.../visual/dashboard/view/dash_pr2_region_gmv?bizDate=2026-11-18",
  "amount": 648.00,
  "unit": "元",
  "bizDate": "2026-11-18",
  "metricCode": "region_gmv",
  "metricName": "订单成交额",
  "paasVersion": "1.0.0",
  "publicationId": "2128680435994710017",
  "qualitySnapshotId": "2128680435698798593",
  "publishedAt": "...",
  "evidenceUrl": "http://localhost:5173/visual/dashboard/view/dash_pr2_region_gmv?bizDate=2026-11-18",
  "complete": true,
  "rows": [{"region": "华南", "amount": 410.00}]
}
```

金额一律使用上游返回的原始数值求和（`BigDecimal`，展示层格式化），保证确定性；`complete=false` 表示契约结果被截断，回答文本会显式提示「仅基于返回范围内汇总」。

| 状态 | 触发 | 展示 |
| --- | --- | --- |
| `OK` | 命中已发布分区 | 金额 + 口径 + 发布时间 + 发布证据链接 |
| `CLARIFY` | 第 2 节的歧义 | 具体追问 |
| `NOT_REGISTERED` | 指标不在登记表 | 指标未登记 |
| `NO_DATA` | 该业务日无质量通过发布（上游 404） | 没有可查询的发布 |
| `NO_PERMISSION` | 上游 403/401，或 404 +「资产发布不可见」（撤权/受限账号） | 没有权限或发布不可见 |
| `UPSTREAM_ERROR` | 连接/读超时、5xx、响应为空 | 问数上游暂不可用，请稍后重试 |

## 5. 可追溯与留痕

- 每次问数生成 `requestId`（UUID），写入 `chat_qa_record`：用户、原始问题、状态、指标、业务日、金额、**PaaS 版本**（迁移 049）、`publicationId`、`qualitySnapshotId`、实际契约路径、上游码、耗时、错误信息。回答与证据链接都带 `bizDate`，可一步跳到对应日期的 BI 看板。
- 查询接口：`GET /api/chat/records?current=&size=`（当前用户）；`GET /api/chat/queries` 列出可用口径。
- 日志只记录指标编码、业务日、状态、契约路径与耗时，不打印问题原文或令牌。

## 6. 固定问答用例与回归入口

```bash
ADMIN_PASS=admin123 bash scripts/verify-bichat.sh     # 19 项：口径、两日金额、歧义、失败状态、留痕
mvn -pl data-khaos-chat -am test                      # 14 个单测（解析器 8 + 服务 6，含确定性替身）
```

用例覆盖：18 日 648.00（含华南 410.00）、17 日 359.50；缺日期/缺年份/多日期/非法日期/未开放维度/未识别指标均追问；未产出 `NO_DATA`；受限账号 `NO_PERMISSION`；截断标识与上游失败用固定替身（`FixedMetricProvider`）覆盖。

## 7. 验收记录（2026-12-04 本机）

- 真实链路：`dk-chat` → 网关 → `dk-mart`（登记）→ 网关 → `dk-query`（已发布分区）。
- `scripts/verify-bichat.sh` **19/19 PASS**（admin）；lisi 问 18 日得 648.00，wangwu 同一问题得 `NO_PERMISSION`（「资产发布不可见」）。
- 留痕表累计记录可查（脚本断言 total ≥ 8）。
- 单元测试 14/14 通过。

## 8. 已知边界

- 只支持单一指标与地区维度；新增指标需先在 `mart_chat_query` 登记并在 `HttpMetricProvider` 接入契约。
- 请求 ID 目前写在问数留痕与日志里，尚未与网关审计流水打通。

## 9. BICHAT-02 组合部署与联合验收

### 9.1 问数页面

模块配置 `svc_chat`（迁移 047）决定「数据服务 → 只读问数」入口，路径 `/chat/qa`，与既有服务页面共用工作区导航：

- 页面：[ChatConsole.vue](../data-khaos-web/src/views/chat/ChatConsole.vue)，支持提问、快捷示例、状态标签、金额/口径/发布批次/质量快照、地区明细表、证据链接与「我的问数记录」。
- 截图：[chat-console.png](../assets/bichat-02/chat-console.png)。

### 9.2 BIChat 独立部署入口

沿用 BI-03 的单实例原则：覆盖文件复用同一个 `dk-chat` 容器与应用名，只把留痕数据源切到独立 schema + 专用账号；不存在第二个实例抢注册。

```bash
bash scripts/chat-up.sh                 # 建 data_khaos_chat + chat_app -> 迁移 -> 启动 -> 冒烟
bash scripts/chat-down.sh               # 停止（保留数据）
bash scripts/chat-backup.sh             # 逻辑备份 + 行数快照
bash scripts/chat-upgrade.sh --restart  # 备份 -> 迁移 -> 校验 -> 重启
bash scripts/chat-rollback.sh --yes     # 恢复最近备份并比对行数
bash scripts/chat-db-account.sh --check # 账号可见范围核对
```

- 覆盖文件：[docker-compose.chat.yml](../docker/docker-compose.chat.yml)；迁移清单 `db/migrations.chat.tsv`（048）。
- 隔离粒度：schema `data_khaos_chat` + 账号 `chat_app`（仅该库读写，看不到 `data_khaos`）；问数登记仍在 PaaS 库，经网关读取。
- 切回组合模式（留痕写主库）：`docker compose -f docker/docker-compose.yml --profile chat up -d chat`。

### 9.3 权限撤回 / 恢复联合验收

```bash
scripts/verify-bichat-permission.sh   # 基线 OK -> 撤权 NO_PERMISSION -> 恢复 OK（trap 保证还原）
```

演练对象为项目组授权行 `pgm_002`（lisi ↔ pg_001），等待查询服务 30s 证据缓存失效（默认 35s）。

### 9.4 自定义前缀与域名

对外前缀/域名由前置边缘代理 `[dk-edge]`（nginx，`--profile edge`）改写：`/ask/**` → `/api/chat/**`，主网关内部前缀保持不变。

```bash
docker compose -f docker/docker-compose.yml --profile edge up -d edge
EDGE_DOMAIN=chat.data-khaos.local EDGE_CHAT_PREFIX=ask \
  docker compose -f docker/docker-compose.yml --profile edge up -d edge   # 注册自定义域名
ADMIN_PASS=admin123 bash scripts/verify-bichat-addresses.sh               # 4 项地址验收
```

实测新地址 `http://chat.data-khaos.local:8097/ask/queries` 可用（`--resolve` 模拟 DNS），默认 `8099/api/chat` 不受影响。

### 9.5 组合日志视图

```bash
scripts/capture-bichat-logs.sh         # 固定用例 + gateway/query/mart/chat 日志快照
```

最新快照见 [combined-logs.md](../assets/bichat-02/combined-logs.md)，可看到 `POST /api/chat/query -> GET /api/mart/chat/queries -> GET /api/data/v1/order-region-gmv` 的完整链路。

### 9.7 组合部署联合验收

```bash
scripts/verify-bichat-combos.sh    # 12 项；会短暂停止/恢复 BIChat 与 visual，结束后还原原模式
```

覆盖 BICHAT-02 的切换要求：

- **组合 A（PaaS + BI + BIChat）** 与 **组合 B（PaaS + BIChat，暂停 BI）**：同一业务日的 BIChat 金额与发布批次，逐项等于 PaaS 契约（`order-region-gmv`）。
- **身份切换**：受限账号重问得到 `NO_PERMISSION`，与当前身份的 PaaS 权限一致（撤权/恢复细节见 9.3）。
- **停止 BIChat**：问数明确失败；PaaS 已发布分区读取与 BI 看板不受影响；恢复后问数回到 OK。

### 9.6 验收记录（2026-12-04 本机）

| 验收项 | 结果 |
| --- | --- |
| 固定问答回归 `verify-bichat.sh` | 19/19 PASS |
| 权限撤回/恢复 `verify-bichat-permission.sh` | 2/2 PASS（NO_PERMISSION → 恢复 OK） |
| 地址验收 `verify-bichat-addresses.sh` | 4/4 PASS（默认前缀 / 自定义前缀 / 自定义域名） |
| 订单看板回归 `verify-order-dashboard.sh` | 14/14 PASS（同一栈并存无冲突） |
| 组合部署联合验收 `verify-bichat-combos.sh` | 12/12 PASS（两种组合 + 身份切换 + 停服切换） |
| 单元测试 | 14/14 PASS |
| BIChat 独立库 | `data_khaos_chat.chat_qa_record` 写入正常，`data_khaos` 不受影响 |
| 备份/升级/回退 | backup PASS、upgrade PASS、rollback 行数比对通过 |
