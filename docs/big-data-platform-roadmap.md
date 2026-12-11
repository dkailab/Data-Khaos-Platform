# Data Khaos 大数据平台路线图

Data Khaos 保持 Git 单仓，按 **PaaS → BI → BIChat** 交付。PaaS 负责生产和发布可信数据，BI 做看板与分析，BIChat 用同一套口径回答业务问题。三个产品可以按需安装和独立升级，通过 PaaS 的版本化接口共享数据、权限和发布证据。

## 开发计划

### 当前体量与生态缺口

2026-12-03 盘点。已提交基线为 `master` 的 `23f042d`。根 POM 有 23 个 Maven 模块，其中 14 个是可运行后端。默认 Compose 定义了 20 个服务（14 个后端、3 个基础设施服务和 3 个 Hive/HDFS 服务），Web 单独运行。Dockerfile 的构建阶段打包整个 Maven reactor，运行镜像取其中一个服务的 JAR。服务默认共享管理库，权限服务直接查询工作流和管道运行表。先缩小安装与构建范围，再按产品划清管理数据的归属。 [根 POM](../pom.xml) · [Compose](../docker/docker-compose.yml) · [Dockerfile](../docker/Dockerfile) · [运行查询](../data-khaos-permission/src/main/java/com/datakhaos/permission/mapper/ProjectWorkspaceActivityMapper.java)

当前规划已覆盖离线数仓的主链路。单团队可以先拿一条 MySQL 订单链路做成可交付的产品。更广的生产生态还需要以下能力，按业务场景逐项验收。

| 领域 | 已有能力与证据 | 缺口和优先级 |
| --- | --- | --- |
| 接入、计算和调度 | 有数据源、同步管道、SQL、DAG、补数和失败恢复。MySQL 离线订单和外置 Flink 流批样例有实测记录。 | **首发**复现双日离线产出和失败恢复。选用 DolphinScheduler 或 Hive 等引擎的项目，各自完成真实环境验收。 |
| 存储与查询 | MySQL 路线最完整。仓库有 Hive/HDFS 参考部署、OneSQL、异步查询、受管 ADS 和语义模型。 | **首发**固定消费 API 与指标口径。出现大规模明细、长期保留或跨引擎查询需求时，再选择湖仓表格式、批处理和交互查询引擎。 |
| 治理与数据共享 | 已有目录、表级血缘、质量门禁、发布证据、项目权限、应用授权和审计。 | **首发**用同一用户身份验证 PaaS、BI、BIChat 的数据范围与撤权。敏感数据试点再验收分级、脱敏、保留期限和列级影响分析。 |
| 消费与分析 | 已有 BI 数据集、图表和看板。订单看板有 API 验收，页面仍待点验。 | **按产品顺序**交付独立 BI 和可追溯的只读 BIChat，让同一业务日的 API、看板和答案可以核对。 |
| 部署与生产运行 | 有 Compose、迁移脚本、服务探测、项目告警和实时样例负载数据。 | **首发**验证独立安装、存量升级和回退。**接真实业务前**演练恢复，测查询与作业容量、并发隔离和告警处理，形成可承诺的运行指标。 |

### 同仓的产品边界

| 产品 | 拥有的数据和功能 | 目标部署与依赖 |
| --- | --- | --- |
| **PaaS** | 项目与身份、接入、加工、调度、质量、治理、OneSQL、指标定义和数仓数据 API。主要入口为 `gateway / auth / permission / approval / datasource / pipeline / schedule / workflow / metadata / dquality / query / mart / notification`。 | 可以单独启动并完成数据生产、授权与发布。Flink 已由外置引擎执行，作业控制、回执和血缘目前归 `workflow`。 |
| **BI** | `visual` 和 Web 的 BI 页面，持有数据集配置、图表、看板及其版本。数据集按稳定 ID 引用 PaaS 的项目、资产、模型或指标。 | BI 后端和 Web 有独立构建及启动入口。BI 使用自己的管理 schema 和账号，经配置的 PaaS 网关查询数据。 |
| **BIChat** | 问题解析、澄清、答案呈现和必要的会话状态。 | 可单独安装到已有 PaaS 环境。数据和指标通过 PaaS 读取，已部署 BI 时可打开同一业务日的看板。 |

```mermaid
flowchart LR
    BI["BI 看板"] -->|版本化查询| GW["PaaS 网关"]
    Chat["BIChat 问数"] -->|版本化查询| GW
    Chat -.->|看板链接| BI
    GW --> Query["query / mart"]
    Query --> ADS["已发布 ADS 与证据"]
    Workflow["PaaS workflow"] -->|质量通过后发布| ADS
    Workflow -->|提交与跟踪作业| Flink["外置 Flink，可选"]
```

根 Maven 工程与 Web 工程继续共用源代码，通过产品级构建目标、配置和产物发布。跨产品使用网关 HTTP 契约，内部服务可沿用所属 `*-api`。API 版本描述接口，`publicationId` 描述结果批次，指标定义描述业务口径。三者分别记录。用户请求携带当前会话，由 PaaS 复核项目、资产和数据权限。机器调用使用现有的应用凭据和逐 API 版本授权。 [架构与数据归属](architecture.md#paas-与-bi-演进) · [数仓数据服务 API](paas-implementation-plan.md#数仓数据服务-api)

### 执行顺序与交付条件

`PAAS-01 → PAAS-02 → PAAS-03 → BI-01 → BI-02 → BI-03 → BICHAT-01 → BICHAT-02`。`OPS-01` 在 PaaS 可复现发行后开展，首个真实业务试点上线前完成。可以先保存现有 BI-01 改动供后续接入。

| 阶段 | 达到以下条件后交接 |
| --- | --- |
| **PaaS → BI** | 新装与存量升级实测通过。订单两日能重算并留存质量证据。独立客户端经真实网关复验授权和撤权。交付可固定的 PaaS 镜像版本、迁移顺序和查询契约。 |
| **BI → BIChat** | 单独部署 BI 到已发行 PaaS。浏览器完成保存、重开、切换日期、刷新、下钻和导出。旧看板迁移与回退实测通过。交付兼容版本和带日期的看板链接。 |
| **BIChat 交付** | 问数、看板和 API 对同一业务日返回同一口径、金额及发布证据。权限拒绝、缺数据与上游超时有清晰反馈。分别验证独立问数和组合部署。 |

### PAAS-01 PaaS 独立部署

从现有 Compose、通用镜像、新装脚本和冒烟入口查起。复用 `DEV-01` 的新库与存量升级证据。 [Compose](../docker/docker-compose.yml) · [Dockerfile](../docker/Dockerfile) · [部署文档](deployment.md) · [冒烟脚本](../docker/scripts/smoke-test.sh)

- 给出一条 PaaS 启动命令和一份服务依赖清单。按 MySQL 离线链路核对网关路由、Nacos 客户端和数据库依赖。将 visual、Hive/HDFS、Flink/Kafka、DolphinScheduler 和 DataX 放在各自按需启动的场景。PaaS 镜像构建只打包所选 Maven 模块及其依赖。Web 提供 PaaS 页面入口。
- 给出初始化、从一个明确支持的旧版本升级、启动检查、回退和演示的命令。将项目组、订单和测试账号作为显式的本地演示准备。沿用用户指定的 `test / test` 做本地页面点验，赋予测试项目所需权限。 [项目种子](../db/seed-project-group.sql)
- 用空卷和有定义、运行、授权记录的存量副本分别验收。已应用的迁移再次执行部署命令时应被识别并跳过，已有工作流可读写且原记录仍可查询。通过网关实际登录、进入项目并调用工作流、资产与查询入口。用同一环境记录启动服务数、到可用的时间和资源占用，附 `docker compose config --services`、`docker compose ps` 与 `docker stats --no-stream` 的结果。

### PAAS-02 双日订单与质量门禁

使用 PAAS-01 的独立测试环境和已有 `wf_pr2c_orders`。源数据、DAG、受管物化和工作台分别沿现有入口验证。 [订单数据](../db/migrate-paas-pr2b.sql) · [质量门禁 DAG](../db/migrate-paas-pr2c.sql) · [受管物化](data-pipeline.md#受管物化与-onesql-预览) · [工作台脚本](../scripts/verify-workflow-studio.sh)

- 验证订单 → ODS → DWD → DWS → 质量门禁 → ADS。资产 `mt_pr2_ads_region_gmv` 在 `2026-11-17` 的总额为 **359.50 元**，在 `2026-11-18` 为 **648.00 元**。从运行详情查到质量快照和目标分区，再从目录查回实际生产该分区的运行。
- 同一 `requestId` 和参数重放返回原运行。用新请求键重算指定日，核对金额一致且相邻日内容和发布记录保持原值。在隔离测试数据上制造质量失败，验收 ADS 节点跳过、此前已发布的版本仍可读取、失败运行保留独立快照。恢复有效测试数据后能重新发布。
- 提交可复跑的造数和校验步骤。记录 `bizDate`、`runId`、`publicationId`、`qualitySnapshotId` 和实际金额。工作台脚本用于回归编排入口，订单门禁和分区比对另按上面的业务断言执行。

### PAAS-03 版本化消费契约

在 PAAS-02 的已发布分区上，沿用 `GET /api/data/v1/order-region-gmv`、分区状态和现有项目版本 API。复用 `mart` 的指标定义，补齐首发订单指标发布口径所需的字段与示例。 [查询控制器](../data-khaos-query/src/main/java/com/datakhaos/query/controller/WarehouseQueryController.java) · [语义查询](../data-khaos-mart/src/main/java/com/datakhaos/mart/controller/MartController.java) · [审批与机器调用](paas-implementation-plan.md#api-01--审批与机器调用复验)

- 交付一份可直接消费的接口说明和响应样例。明确项目、指标或资产、业务日和时区、地区维度、过滤、金额单位与精度、发布 ID、质量快照、发布时间及截断语义。分别约定空分区、未发布、权限拒绝、发布失效和服务暂不可用的行为。汇总结果使用完整数据，截断响应保留其范围标记。
- 使用两个具备不同数据权限的用户和独立应用凭据从网关调用。验证授权、跨项目拒绝、撤权、审批、指定版本下线、配额与审计。重发某日后，响应和调用审计指向新发布。下钻与导出可用授权查询返回的 `publicationId` 核对请求所绑定的发布批次。记录 HTTP 状态和业务 `R.code`。 [API 回归](../scripts/verify-warehouse-api.sh) · [应用回归](../scripts/verify-warehouse-apps.sh)
- 固定一个通过验收的 PaaS 版本并给出镜像、配置和调用命令。BI 通过这套契约联调。接口兼容的新增字段可在原版本发布，破坏性变更用新版本和明确的切换步骤。

### BI-01 完成订单看板验收

使用 PAAS-03 的已验收契约和目前 BI-01 的在制改动。2026-12-03 盘点时，`data-khaos-query-api/` 与 `OrderDashboardService.java` 尚未纳入 Git。交给其他 AI 前先保存包含这两个入口和相关已跟踪文件的可审查提交或补丁。干净克隆的执行者据此接续。 [BI 设计与复验用例](bi-chart-semantic-layer.md#8-bi-01-订单地区成交额看板)

- 用读取账号打开 `dash_pr2_region_gmv`。默认 18 日显示 **648.00 元**，切到 17 日为 **359.50 元**，复制日期链接重开后日期和值一致。18 日华南下钻及 CSV 为 **410.00 元**，证据与 PaaS 匹配。
- 验证未发布日期清空旧结果，受限账号无法预览、下钻和下载。同日重新发布时，旧下钻请求提示刷新，刷新后的页面和导出使用新发布。记录网页操作、实际值和证据 ID，补齐已有 API 验收。

### BI-02 收敛查询与权限

在 BI-01 通过后，逐个核对数据集预览、渲染、刷新、下钻、导出和已保存图表的执行路径。从 `VisualService`、`DatasetService`、看板适配器和前端请求查起。 [BI 后端](../data-khaos-visual/src/main/java/com/datakhaos/visual/service) · [看板请求](../data-khaos-web/src/api/visual.ts) · [前端约定](../data-khaos-web/AGENTS.md)

- 将看板对内网服务名的调用适配为可配置的 PaaS 网关调用，转发当前用户的登录令牌。网关验证身份，PaaS 执行查询和数据授权。沿用 SQL、MODEL 等已有配置格式，逐个把存量数据来源接到受控查询接口，保存可核对的行为与迁移清单。
- 用存量样例验证旧图表和看板保存后仍能重开，预览、下钻与导出权限一致。切换项目或撤权后清空原授权范围的结果。PaaS 不可用时，页面展示查询失败。使用独立网络与数据库账号验证 BI 通过网关获取数据。

### BI-03 独立发布与存量迁移

以 BI-02 的调用路径为前置。复用现有 `visual` 和 Web 工程，按产品配置决定提供的页面和网关路由。 [镜像构建](../docker/Dockerfile) · [BI 配置](../data-khaos-visual/src/main/resources/application.yml) · [看板迁移](../db/migrate-dashboard-v2.sql) · [Web 路由](../data-khaos-web/src/router/index.ts)

- 交付独立的 BI 构建、启动、备份、升级和回退入口。盘点 visual 所有在用表，将 BI 管理数据迁入独立 schema，保留看板、数据集、版本和项目关联 ID。迁移前备份，按有明确写入边界的步骤切换。回退演练须检查切换后新增内容的恢复或补录路径。
- 用空 BI 库和存量副本分别演练。比较迁移前后的记录和旧链接。单独构建、重启和回退 BI 时，在 PaaS 侧实际读取已发布分区并触发一次离线工作流。记录独立镜像和兼容矩阵，首发至少验收一个固定 PaaS 版本及组合入口。

### BICHAT-01 可追溯的只读问数

BI 独立发行后，从订单成交额和地区维度开始。先在专题设计写清问题输入、指标与日期解析、可调用的数据契约和失败响应。以 PAAS-03 的网关接口和同一套订单夹具作为实现与评测入口。

- 把自然语言转换为经过校验的项目、已发布指标、业务日、维度和筛选条件。仅调用已登记的只读查询。用 PaaS 返回的数值生成答案，显示元金额、业务日、指标口径、发布时间与可访问的发布证据链接。可用完整结果计算确定性汇总；部分结果要有明确标识。
- 交付可重复运行的固定问答用例。问「2026 年 11 月 18 日订单成交额是多少，按地区展示」应答 **648.00 元**和同一发布的地区明细。换成 17 日为 **359.50 元**。日期或指标歧义时追问，未产出、数据权限不足、已撤权、上游超时均显示对应状态。用确定性测试替身覆盖回归，用实际配置的模型提供方点验一次完整问答。

### BICHAT-02 独立部署与联合验收

基于 BICHAT-01 交付独立构建与启停入口，使用配置连接已发行的 PaaS。组合部署复用 Web 产品入口。 [部署文档](deployment.md) · [产品导航](../data-khaos-web/src/layouts/ProductDirectory.vue)

- 为调用配置超时和明确的失败响应。以请求 ID 关联问数请求与 PaaS 版本、业务日和发布证据，验收日志只保留诊断需要的元数据。组合入口中，同一会话能从答案打开 PaaS 发布证据和带 `bizDate` 的 BI 看板。
- 验证 PaaS + BIChat 和 PaaS + BI + BIChat 两种部署。相同日期逐项比对金额和发布证据。切换项目、注销与撤权后重新发问，结果应与当前身份的 PaaS 权限一致。停止 BIChat 后重复 PaaS 发布和 BI 查询。

### OPS-01 首个生产试点

用 PAAS-03 发行物和可代表真实业务的测试负载开展。 [平台监控与备份](deployment.md) · [项目实时作业运维](deployment.md#项目实时作业运维)

- 备份管理库、必要配置和数据分区，在独立环境恢复，验证已发布数据、权限、计划任务与审计可以按业务日恢复和查询。记录实际恢复用时与丢失窗口，校验一次升级回退。
- 用两个项目测试任务积压与查询并发。测量数据新鲜度、失败恢复时间、查询延迟和容量，按目标业务确定配额与告警阈值。在一次故障中由告警定位运行、受影响分区及恢复入口。交付可复跑负载和运维处置记录。

2026-12-07 本机完成首轮演练：整库逻辑备份 950KB/2–3s，恢复到独立 schema 3–4s 且 9 项断言通过；两账号 20 路并发 p95≈470ms、金额一致；停 `dk-query` 后问数立即返回 `UPSTREAM_ERROR`，重启后约 17–32s 恢复。回退用备份恢复校验，BI/BIChat 另有行数比对回退。[记录](ops-01-first-production.md)

### 按需求接入的能力

| 触发条件 | 下一项工作 | 接入验收 |
| --- | --- | --- |
| 业务需要分钟级或秒级新鲜度 | 复用外置 Flink、Kafka 与 CDC。已有双表路由、按日对账和恢复样例。 | 用真实源表和更新量核对时延、结构变化、检查点恢复、流批对账与告警。作业控制面确需独立扩容、升级或故障隔离时，再从 `workflow` 抽出部署单元并保持运行关联。 [实时实施](paas/realtime-warehouse.md) |
| 业务已有调度集群或 Hadoop 数仓 | 分别做 DolphinScheduler、MySQL → Hive 的真实试点。 | 验证远端实例唯一、按日覆盖和失败恢复，带同一业务日期、运行 ID 与质量证据回到 PaaS。 [DolphinScheduler 试点](workflow-studio.md#10-dolphinscheduler-离线-dag-试点) · [同步适配](data-pipeline.md) |
| 明细规模、保留成本或跨引擎查询超过当前基线 | 量化瓶颈后选一个对象存储或湖仓试点，按需求接 Spark、Trino 或同类引擎。 | 用同一份数据演练回放、分区替换、查询权限与回退，比较容量、延迟、成本和恢复时间。 [实时存储评估](realtime-module-gap-analysis.md) |
| 涉及多团队、敏感数据或跨域交换 | 先补数据分级、脱敏和列级影响分析，再按需要做租户隔离、企业身份或跨域目录交付。 | 用实际角色和资产样例核对授权、撤权、数据保留及审计，再验收对端身份和数据交付契约。 [权限手册](permission-handbook.md) · [跨域标准](standards/README.md) |

### 交给执行 AI

一次派发一个任务。合入并验收后，用该提交和产物继续派发下一项。每个产品从指定 Git SHA 单独构建，发行记录包含镜像标识、支持的 API、迁移版本，以及实测的上下游组合。按改动模块运行快速回归，共享契约或构建配置有变动时同时验证受影响的消费者。跨产品任务增加真实网关和浏览器检查。涉及数据库迁移先用存量副本演练。 [快速回归](../scripts/test-fast.sh)

按任务在仓库根目录选用下列命令。通过测试网关正常登录，向集成脚本传入 `DK_GATEWAY` 和 `DK_TOKEN`，审批用例另传同项目审批人的 `DK_APPROVER_TOKEN`。数仓 API 用例需要 PAAS-02 的受管发布和相应测试权限。

```bash
bash scripts/test-fast.sh data-khaos-workflow,data-khaos-query
bash scripts/verify-workflow-studio.sh
bash scripts/verify-warehouse-api.sh
bash scripts/verify-warehouse-apps.sh
bash scripts/test-fast.sh data-khaos-query,data-khaos-visual
```

**第一条可以直接复制。**

> 在 Data Khaos 单仓执行 **PAAS-01 PaaS 独立部署**。先读根目录 AGENTS.md 和 `docs/big-data-platform-roadmap.md` 的 PAAS-01。以当前已提交主线为起点，记录 SHA，保留工作区已有 BI-01 改动。沿现有 Compose、Dockerfile、数据库脚本和冒烟入口交付一条 MySQL 离线 PaaS 启动命令。按实际依赖选择服务和 Maven 构建模块，在独立测试环境验证空卷新装、存量升级、重复执行部署、正常登录和项目可用。记录启动服务数、就绪时间和资源占用。提交可复跑的命令、代码或配置、实测结果及待验证项。

每项任务的交接包含以下内容。

1. 任务编号、起始和交付 SHA，改动文件和可安装产物。
2. 入口、配置参数、支持的上下游版本，涉及迁移时附升级与回退步骤。
3. 实际运行的命令、环境版本、成功与失败用例结果，及可用的运行或发布证据。
4. 尚未验证的条件和复验命令，下一任务需要的 URL、业务日期、样例 ID 与权限。

## 历史计划与验收记录

以下为 2026-11-30 从 `d6a93ab` 开始的任务和后续实测记录。当前派发顺序见上面的开发计划。早期需求、接口和迁移细节见 [PaaS 实施计划](paas-implementation-plan.md)。

### 平台模块与开发内容

| 模块 | 已有能力 | 接下来交付 |
| --- | --- | --- |
| 项目空间与权限 `auth / permission / approval / gateway` | 登录、项目角色、行列权限、审批、按项目查看运行。 | 用两个项目核对任务、运行、查询结果和资产证据的访问范围。发布与恢复沿用现有权限和审批版本。 |
| 数据接入与同步 `datasource / pipeline` | JDBC 连接、DB-Sync、DataX 和 SeaTunnel 适配、MySQL 按日覆盖。 | 验证存量任务和双日重算。扩展 CDC 前先明确表路由、字段变化和重放行为。 |
| 离线开发与调度 `schedule / workflow` | Cron、任务领取与租约、DAG、运行版本、区间补数、DolphinScheduler 试点。 | 打通真实远端的触发、失败恢复与本地下游续跑。用订单 DAG 验证分区写入、质量阻断和重跑。 |
| 实时计算与数仓 `workflow / examples/realtime-orders` | Flink SQL/JAR 作业、保存点、运行诊断、表级血缘，以及订单 CDC 样例。 | 接续远程分支上的提交回执恢复和按日对账。先完成单表基线，再扩到多表。 |
| 数据资产与质量 `metadata / dquality` | 数据地图、表级血缘、按日发布证据、质量快照和管道计数规则。 | 从一次运行查到产出资产与质量结果，从资产查到实际生产当前分区的运行。 |
| 查询与数据服务 `query / mart / gateway` | OneSQL、后台查询、模型与指标、数仓 API 版本、应用凭据、配额和审计。 | 用同一订单口径验收 OneSQL、批实时 API 和版本授权。区分发布失败、结果过期、空数据和未产出。 |
| BI 消费 `visual / data-khaos-web` | 数据集、图表和仪表板。 | 用一个看板消费现有指标与授权，核对预览、下钻和导出的一致性。 |
| 部署与运维 `docker / db / notification` | Compose、数据库初始化与增量迁移、服务监控和站内告警。 | 跑通新装与存量升级，记录可复现命令。让告警能定位到具体项目、作业和运行。 |

### 第一批 · 部署、离线和恢复

| 任务 | 代码或文档入口 | 交付与验收 |
| --- | --- | --- |
| **DEV-01 开发环境和 MySQL 升级验收** | [部署文档](deployment.md)、[Compose](../docker/docker-compose.yml)、[DolphinScheduler 升级脚本](../db/upgrade-workflow-dolphinscheduler.sql)、[冒烟脚本](../docker/scripts/smoke-test.sh) | 在隔离环境分别用新卷和升级前的测试库走一遍。新卷启动后网关可登录、工作流可读写。存量库执行升级脚本两次仍能读取已有工作流和运行记录。写下版本、命令和结果。若发现可复现问题，在对应脚本或文档修复。 |
| **WF-01 DolphinScheduler 补数验收** | [工作流试点](workflow-studio.md#10-dolphinscheduler-离线-dag-试点)、[双日补数脚本](../scripts/verify-dolphinscheduler-pilot.sh) | 在 DolphinScheduler 3.4.3 的测试 DAG 验证两个业务日各产生一个远端实例。同一请求重发返回原本地运行和远端实例。定义版本不匹配时停止提交。记录业务日及两侧运行 ID。 |
| **WF-02 DolphinScheduler 失败恢复验收** | [恢复服务](../data-khaos-workflow/src/main/java/com/datakhaos/workflow/service/WorkflowRecoveryService.java)、[恢复链路测试](../data-khaos-workflow/src/test/java/com/datakhaos/workflow/executor/DolphinSchedulerRecoveryFlowTest.java)、[工作流试点](workflow-studio.md#10-dolphinscheduler-离线-dag-试点) | 在真实测试 DAG 让远端节点失败一次，恢复沿用原实例，本地下游在远端成功后仅运行一次。用可控故障验证提交回执不确定时进入待核查，重复请求不触发新的远端执行。记录状态和审计证据。 |
| **WF-03 离线订单回归** | [离线实施记录](paas-implementation-plan.md#pr-2b--按日重算订单数仓)、[工作台验收脚本](../scripts/verify-workflow-studio.sh)、[双日订单数据](../db/migrate-paas-pr2b.sql)、[质量门禁 DAG](../db/migrate-paas-pr2c.sql) | 复用订单 DAG 和两日数据，按日核对 DWD、DWS、ADS 的数量和金额。同日重跑结果一致，另一日分区保持原值。质量不通过时 ADS 保留上一发布，运行详情能查到失败快照。 |
| **RT-01 Flink 分支评估** | `origin/codex/flink-warehouse-reconciliation`、[Flink 开发工作区](paas/flink-studio.md)、[订单样例](paas/realtime-warehouse.md) | 对比 `master` 和分支上的改动，列出提交回执恢复、诊断、按日重算和迁移各自的文件、冲突与测试。标出已有等价实现和建议复用的提交。本任务交付评估结果。 |

`DEV-01` 先建立测试环境，`RT-01` 可以同时开始。`WF-01` 通过后执行 `WF-02`，`WF-03` 可在另一套订单测试数据上独立执行。第一批完成时应能给出新装、升级、离线门禁和远端恢复四类证据。真实环境验收受环境依赖阻塞时，可先完成其他任务并记录剩余用例。

#### 本轮进度（2026-11-30 至 2026-12-01）

| 任务 | 开发与验收结果 |
| --- | --- |
| `DEV-01` | 隔离 MySQL 8.0.46 新卷完成初始化。用升级前的表结构造数，DolphinScheduler 升级两次均保留工作流、运行和节点外部引用。用本机打包的 JAR 和缓存镜像验证 Nacos、网关登录、工作流创建和读取。改进 MySQL 就绪探测、冒烟等待及运行时版本约定。 [复现入口](deployment.md#工作流外部恢复与-flink-回执升级) |
| `WF-03` | 经网关运行订单 DAG，核对 ODS、DWD、DWS、ADS 的双日行数与金额。ADS 总额分别为 `359.50` 和 `648.00`。同日重算保留相邻分区。注入 DWS 金额差异后，运行留下 `FAIL` 快照，ADS 节点跳过且两日旧结果保持。修复后以新请求重算成功。 [样例](../db/migrate-paas-pr2c.sql) |
| `WF-01` / `WF-02` | 本地模拟远端的提交、拒绝、待核查和失败后续跑测试通过。真实 DolphinScheduler 3.4.3 的两日补数和失败恢复仍待绑定测试 DAG 后执行。 [试点验收](workflow-studio.md#10-dolphinscheduler-离线-dag-试点) |
| `RT-01` | 评估远程分支的 6 个独有提交。取 `edbae36` 的回执与活动运行逻辑，适配主线的 SQL 预检、JAR 和血缘。`04cbebc` 的版本比对和诊断改动与主线界面重叠，现有入口已覆盖版本比对、检查点和算子指标。由 `RT-03` 接续该提交的样例 SQL 和重算逻辑，以及 `a067afc`、`b681eb4`、`fe827b6` 的冷启动与超时回归。`13c6dd7` 记录分支的历史验收，当前主线接入时重新运行订单样例。 |
| `RT-02` | SQL 提交回执先落库，刷新可找回原 Job ID。模拟回执读取超时、短暂失联、同键重放和异键冲突，验证只发送一次 INSERT。MySQL 新装及存量迁移重复执行通过。全仓 192 个 Maven 测试通过，其中包含 Flink 1.20.3 真实引擎的提交、检查点、保存停机和同版本恢复。前端构建通过，Chrome 通过真实网关验证待核查状态、禁止重复提交和历史分页中的刷新入口。 [运行手册](paas/flink-studio.md#手动提交与运行记录) |
| `RT-03` | 订单样例支持按业务日输出流批差异，以及用独立快照和暂存表重算。实测 MySQL 8.0.46、Kafka 3.9.1 和 Flink 1.20.3 全链路通过。将 `2026-11-17` 的 `north` 成交额由 `12000` 分更正为 `13000` 分，旧批结果出现一处金额差异，重算后差异清零。当日与相邻日已发布行及 `observed_at` 保持原值。验收还覆盖 CLI 空结果、差异退出码和暂存表清理，12 个脚本测试通过。 [按日对账命令](paas/realtime-warehouse.md#按业务日对账与重算) |
| `API-02` | 第二份城市 ADS 经真实网关验证自定义列、元金额、独立推进表和四种结果状态。截断到首行时，顶层 `observedAt` 仍取整日最新值，明细保留各自观测时间。批流对账报告 `zeta` 的 `230.50` 元与 `220.50` 元差异，两侧截断时返回 `matched=false`。查询模块 53 项测试和网关 7 项验收通过。 [复验命令](paas-implementation-plan.md#api-02--第二份实时-ads) |
| `GOV-01` | 通过真实网关从订单 DAG 运行查到输入、输出资产和质量快照，再由 ADS 分区回查同一发布。失败重跑保留原发布、运行和 PASS 快照，失败运行可查到 FAIL 快照。两次真实 Flink 运行均可按运行 ID 查询提交时的版本血缘，手动刷新版本后两份快照仍可读取。资产目录可见同一条 FLINK 上下游关系，跨项目读取被拒绝。MySQL 迁移连续执行两次通过，工作流模块 108 项测试通过。 [运行血缘接口和迁移](realtime-lineage-scheduler.md#15-接口与入口) |
| `IAM-01` | 通过独立 MySQL 和真实网关运行双项目、四账号验收，33 项断言通过。覆盖运行分页、当前和历史归属、项目切换、版本创建与回建、恢复读写、只读成员及成员撤权。被拒绝的请求未产生恢复或版本记录。工作流模块 110 项通过、1 项外置 Flink 用例跳过，权限模块 6 项通过。恢复流程通过模拟远端回归，真实 DolphinScheduler 3.4.3 试点待绑定测试 DAG。 [访问规则](paas/project-workspace-design.md#工作流运行版本与恢复) |
| `API-01` | 用独立 MySQL、Redis、审批服务和真实网关跑通订单 ADS 受管发布。基础调用 22 项、应用验收 28 项、双版本补充验收 16 项通过。跨项目审批和自审被拒，改稿后重新审批。两个已发布版本分别授权，撤销一个版本的授权后另一版本仍可调用。两个响应及调用审计均核对同一发布和质量快照。 [复验方法](paas-implementation-plan.md#api-01--审批与机器调用复验) |
| `SQL-01` | 在开启表权限检查的独立环境，通过真实网关用两个账号执行 15 项断言。获授权账号的预览、同步和后台查询逐地区金额一致。无授权账号无法读取数据，后台任务失败且无可下载结果。账号只可查看自己的任务和结果，运行中的任务由提交者取消，取消后的结果被丢弃。查询模块 54 项测试通过。 [部署与入口](deployment.md#25-查询任务中心与本地验收) |
| `BI-01` | 订单看板按业务日读取受管 ADS，和数仓 API、目录证据核对了 `2026-11-17` 的 `359.50` 元及 `2026-11-18` 的 `648.00` 元。真实网关双账号的 20 项断言覆盖五张卡片的读取权限、地区下钻、CSV 证据、重发后拒绝旧发布及刷新后读取新发布。查询模块 54 项测试和前端构建通过。浏览器登录待授权，页面内切换和下载待点验。 [看板与复验入口](bi-chart-semantic-layer.md#8-bi-01-订单地区成交额看板) |

### 第二批 · 实时生产、治理与消费

| 任务 | 前置和入口 | 交付与验收 |
| --- | --- | --- |
| **RT-02 Flink 提交恢复** | `RT-01`，从 [FlinkDeploymentService](../data-khaos-workflow/src/main/java/com/datakhaos/workflow/service/FlinkDeploymentService.java) 查起。 | 按评估结果复用回执恢复和活动运行改动。覆盖明确失败、回执未知、恢复后找到原 Job ID 和同键重放，验证没有重复启动。补齐该改动实际需要的存量迁移。 |
| **RT-03 实时 ADS 按日重算和对账** | `RT-01`，复用 [订单样例](../examples/realtime-orders/verify.py) 与远程分支。 | 按指定日逐地区比较流批两侧的金额和笔数，输出缺行、多行与值差异。用历史订单更正验证重算可收敛，并记录当日和相邻日期已发布数据的状态。 |
| **GOV-01 资产与质量追溯** | `WF-03`，先读 [运行证据接口](../data-khaos-metadata/src/main/java/com/datakhaos/metadata/controller/RunEvidenceController.java) 和 [DAG 发布证据](paas-implementation-plan.md#pr-3--运行证据数据地图与-bi)。 | 离线先跑通一次从运行查资产、从资产回查发布和质量快照的路径。确认一次失败重跑不会改写上一发布的来源。再依据 `RT-02` 的运行关联补实时作业版本与表级血缘。 |
| **IAM-01 工作流项目隔离** | `WF-01`，复用 [项目空间设计](paas/project-workspace-design.md)。 | 用两个项目验证工作流运行详情、版本和恢复入口。项目成员按角色处理本项目数据，另一项目的用户没有访问权限。 |
| **API-01 批 ADS 发布与机器调用** | `WF-03`，复用 [版本验收脚本](../scripts/verify-warehouse-api.sh) 和 [应用验收脚本](../scripts/verify-warehouse-apps.sh)。 | 验证发布、版本审批、不同版本授权、吊销、配额及审计。响应关联正确的发布和质量快照。 |
| **API-02 实时 ADS 查询契约** | `RT-03`，从 [数仓数据服务](paas-implementation-plan.md#数仓数据服务-api) 查起。 | 用另一份 ADS 核对配置化列映射、时效和批流对账。客户端能区分已产出、空结果和未产出，并保留最新观测时间。 |
| **SQL-01 OneSQL 查询权限回归** | [查询任务中心](deployment.md#25-查询任务中心与本地验收)、[权限手册](permission-handbook.md)。 | 用两个账号核对同一授权资产在预览、同步及后台查询中的可见范围，测试取消任务和查询结果的归属。 |
| **BI-01 订单指标消费** | `GOV-01` 和 `API-01`，复用 [BI 语义层设计](bi-chart-semantic-layer.md)。 | 选一个现有地区成交额看板，核对业务日、金额和发布证据。用两个权限不同的账号验证预览、下钻和导出。 |

`RT-02` 和 `RT-03` 可以分开交付。`GOV-01` 先交付离线追溯，再加实时关联。订单的业务日期、金额精度和地区维度沿用现有样例契约。

### 第三批 · 生产接入

- **CDC 多表与结构演进**。在单表回放和实时对账基线通过后，加第二张源表和独立目标路由，分别验收兼容加列、破坏性变更阻断、告警以及恢复后逐键对账。见 [实时数仓实施计划](paas/realtime-warehouse.md)。

  2026-12-01 在隔离的 MySQL 8.0.46、Kafka 3.9.1、Flink 1.20.3 和 Flink CDC 3.6.0 环境通过双表验收。订单和退款分别按主键写入各自 topic。新增非投影可空列后，退款仍按原字段同步。三个作业恢复检查点后逐键对账通过。删除 `reason` 后，首笔退款更新触发 Flink 投影异常，两个 topic 停在原偏移，下游行比对一致。完整单表回归和 15 项脚本测试通过。样例输出 `CDC_SCHEMA_CHANGE_BLOCKED`，平台通知接入及其他 DDL 类型待验收。 [复验命令](paas/realtime-warehouse.md#cdc-双表路由与结构变更)

- **运行容量和告警**。先在现有项目运维页核对任务并发、积压、失败、时效与通知关联。用一组真实负载记录确定配额和容量指标。见 [部署与运维](deployment.md)。

  2026-12-01 实时运维页增加项目运行概览，汇总活动运行、提交与待核查、近 24 小时失败、Kafka 积压和水位线滞后。未恢复告警关联站内通知投递状态及对应运行诊断。隔离订单样例的 3 个作业占用 4 个 slot 中的 3 个，16 批共 16,000 条增量在末批提交后 6.59 秒完成对账。TaskManager 停机期间写入的额外 1,000 条记录，在发起重启后 77.26 秒完成检查点恢复及对账。生产配额待按实际集群复测。 [指标口径与实测](deployment.md#项目实时作业运维)

  2026-12-07 OPS-01 首轮演练：整库备份 2–3s / 恢复 3–4s 且 9 项断言通过；两账号 20 路并发 p95≈470ms；停 `dk-query` 后问数返回 `UPSTREAM_ERROR`、恢复约 17–32s；新增常驻阈值引擎（延迟/失败率/新鲜度）与告警闭环脚本，6/6 PASS。[记录](ops-01-first-production.md)
- **引擎生态与部署拆分**。有确定接入场景后再安排独立 Hive Metastore、Spark、Trino 或 Ranger 的兼容性验证。BI 独立部署在查询权限和消费契约验收后推进。见 [架构与边界](architecture.md#paas-与-bi-演进)。
  2026-12-10 决定：本机无 Hive/Spark/Trino/Ranger 环境，该项**暂缓**；待提供引擎集群后按真实场景验收（湖仓 PoC 可先做设计与离线样例）。

## 大厂对标

- 阿里云 DataWorks 对标任务开发、提交发布、调度和质量的完整流程。首发可以用一条订单任务从开发到上线作为演示。 [阿里云 DataWorks 数据开发](https://www.alibabacloud.com/help/en/dataworks/user-guide/data-development-process-guidance/)
- 美团公开实践可以对标故障影响分析。目标是由失效任务定位下游指标和看板，优先实现可复现的影响分析。 [美团技术团队](https://tech.meituan.com/2022/06/16/Recommendation-System-Quality-Model.html)
- 火山引擎 DataLeap 对标多引擎之上的研发、治理、资产和指标体验。先完成一组引擎，再以可测试的适配协议扩展。 [火山引擎 DataLeap](https://docs.volcengine.com/docs/big-data-research-and-development-governance-suite/introduction-to-dataleap?lang=zh)

个人技术产出以仓库内可复现演示、设计决策、故障和恢复测试、运行数据及基准记录为主。性能数据包含运行环境、数据量、配置和结果。首个公开发行以可复现的批链路为验收，发行说明按实际验证范围列出能力。

## 可复跑证据索引（RT/GOV/API/SQL + OPS-01）

| 能力 | 验证入口 | 结果 |
| --- | --- | --- |
| RT-02 提交失败/回执恢复/同键重放 | `scripts/verify-flink-recovery.sh` | PASS（模拟网关；真实网关可选） |
| RT-03 实时 ADS 对账与按日重算 | `examples/realtime-orders/verify.py --reconcile-project ...` | 见 [realtime-warehouse.md](paas/realtime-warehouse.md) |
| API-02 实时 ADS 契约（已产出/空/未产出） | `scripts/verify-warehouse-realtime.sh` | PASS |
| GOV-01 离线血缘影响分析 | `scripts/verify-impact-analysis.sh` | 8/8 PASS |
| SQL-01 查询任务归项目与身份 | `scripts/verify-query-job-ownership.sh` | 9/9 PASS |
| 看板列表元数据与协作权限 | API `/api/visual/dashboard/page`（adminName/projectName/lastEditor/collaborators）+ `/dashboard/{id}/collaborators` | 已验证 |
| 图表工作台（市场/推荐/样式→聚合→保存组件） | `scripts/verify-chart-builder.sh` | 10/10 PASS |
| IAM-01 工作流项目隔离 | `scripts/verify-project-isolation.sh` | 7/7 PASS |
| RT-03 DML/DDL 类型扩展 | `scripts/verify-flink-dml-types.sh` | 4/4 PASS |
| RT-03 告警→站内通知 | `scripts/verify-flink-alert-notify.sh` | 4/4 PASS |
| BIChat 只读问数 | `scripts/verify-bichat.sh`、`verify-bichat-combos.sh`、`verify-bichat-permission.sh`、`verify-bichat-addresses.sh` | 19+12+2+4 全 PASS |
| OPS-01 备份恢复/负载/告警 | `scripts/paas-backup.sh`、`paas-restore.sh`、`verify-ops-load.sh`、`verify-ops-alerts.sh`、`verify-biz-alarms.sh` | 9+7+6+6 项断言 PASS |
| 订单看板端到端 | `scripts/verify-order-dashboard.sh` | 14/14 PASS |
| 全量回归门 | `scripts/verify-all.sh` | 15 套件全 PASS，单测 216（报告见 `docs/assets/release-check-*.md`） |
| OPS-01 增量备份/PITR | `scripts/verify-pitr.sh` | 6/6 PASS（基线+binlog 重放，克隆含标记行） |
| 跨域治理 GOV-02 | `scripts/gov-up.sh` + `scripts/verify-cross-domain.sh` | 12/12 PASS（服务已启动 :8094） |
| BI 项目范围/撤权清空 | `scripts/verify-bi-project-scope.sh` | 6/6 PASS |
| 通用 SQL 表权限 | `scripts/verify-query-permission.sh` | 3/3 PASS |
