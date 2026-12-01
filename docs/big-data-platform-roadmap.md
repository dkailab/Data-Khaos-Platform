# Data Khaos 大数据平台路线图

Data Khaos 的首个核心产品是离线数据开发与运维平台。PaaS 管理从数据同步、数仓加工、编排与质量到查询服务的生命周期。BI 独立消费数据服务。Hadoop、Spark、Trino 等由独立引擎提供执行能力。国家数据技术文件保留为[跨域互通与 AI 数据集扩展参考](standards/README.md)。

## 开发计划

规划基线为 2026-11-30 的 `master`（`d6a93ab`）。首轮选用 MySQL 和合成订单，从同一个业务日串起离线产出、实时对账和数据消费。继续沿用现有模块和接口。基线已通过 Maven 测试和前端构建，真实 Flink 用例因缺少配置跳过，容器部署和真实 DolphinScheduler 联调仍待本轮验证。早期需求、接口和迁移记录见 [PaaS 实施计划](paas-implementation-plan.md)。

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

- **引擎生态与部署拆分**。有确定接入场景后再安排独立 Hive Metastore、Spark、Trino 或 Ranger 的兼容性验证。BI 独立部署在查询权限和消费契约验收后推进。见 [架构与边界](architecture.md#paas-与-bi-演进)。

### 交给执行 AI

一次分派一个任务编号。参数或数据契约仍有歧义时，先在对应专题文档写清楚再改实现。新模块沿用仓库 PRD 和功能设计入口。跨服务或含迁移的任务分开验证现有入口、失败路径和存量数据。常规验证使用 [test-fast.sh](../scripts/test-fast.sh)，Docker 或外部引擎用例记录实际执行的命令、环境和结果。

第一条可直接复制给执行 AI。

> 在 Data Khaos 仓库执行 **DEV-01**。先读根目录 `AGENTS.md`，再读平台路线图中的 DEV-01 和该行列出的文件。基线是 `d6a93ab`。使用独立测试库验证新装、已有工作流数据升级和第二次执行升级脚本，记录网关登录和升级前后工作流及运行记录检查结果。遇到问题先定位到具体脚本或文档，再提交最小修复。环境不可用时完成静态核对，并标出缺少的运行条件和可复现命令。交付时列出修改文件、实跑命令、结果和待验证项。

## 大厂对标

- 阿里云 DataWorks 对标任务开发、提交发布、调度和质量的完整流程。首发可以用一条订单任务从开发到上线作为演示。 [阿里云 DataWorks 数据开发](https://www.alibabacloud.com/help/en/dataworks/user-guide/data-development-process-guidance/)
- 美团公开实践可以对标故障影响分析。目标是由失效任务定位下游指标和看板，优先实现可复现的影响分析。 [美团技术团队](https://tech.meituan.com/2022/06/16/Recommendation-System-Quality-Model.html)
- 火山引擎 DataLeap 对标多引擎之上的研发、治理、资产和指标体验。先完成一组引擎，再以可测试的适配协议扩展。 [火山引擎 DataLeap](https://docs.volcengine.com/docs/big-data-research-and-development-governance-suite/introduction-to-dataleap?lang=zh)

个人技术产出以仓库内可复现演示、设计决策、故障和恢复测试、运行数据及基准记录为主。性能数据包含运行环境、数据量、配置和结果。首个公开发行以可复现的批链路为验收，发行说明按实际验证范围列出能力。
