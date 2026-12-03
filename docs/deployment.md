# Data Khaos 部署运维文档

## 1. 部署架构

开发环境通过 Docker Compose 部署网关、13 个业务服务和 MySQL、Redis、Nacos。默认编排也提供 Hive/HDFS 参考环境。

| 组件 | 容器名 | 端口 | 说明 |
|------|--------|------|------|
| MySQL 8 | dk-mysql | 3306 | 业务库（开发默认），自动执行 `db/mysql-init.sql` |
| Redis 7 | dk-redis | 6379 | 网关限流、会话/验证码缓存 |
| Nacos | dk-nacos | 8848 / 9848 | 服务注册与发现（standalone） |
| 网关 | dk-gateway | 8099 | 统一入口 + JWT 鉴权 + 路由 |
| 认证中心 | dk-auth | 8081 | 登录 / SSO / 验证码 / 用户 / 角色 |
| 权限服务 | dk-permission | 8082 | RBAC、行/列/表权限、组织 |
| 审批服务 | dk-approval | 8083 | 权限申请 / 审批流 |
| 数据源服务 | dk-datasource | 8084 | 数据源接入（8 种连接器） |
| 元数据中心 | dk-metadata | 8085 | 元数据采集 / 血缘 / 搜索 |
| 数据集市 | dk-mart | 8086 | 模型 / 指标 / 维度 |
| SQL 查询平台 | dk-query | 8087（容器内） | 通过网关访问在线查询和 SQL 审核 |
| 可视化引擎 | dk-visual | 8088 | 仪表板 / 分析板 |
| 调度系统 | dk-schedule | 8089 | 定时任务 / DAG / 重试 |
| 推送系统 | dk-notification | 8090（容器内） | 通过网关访问模板、通知和平台监控 |
| 数据质量 | dk-dquality | 8091 | 规则、任务和质量快照 |
| 数据管道 | dk-pipeline | 8092 | 数据同步与分区发布 |
| 工作流 | dk-workflow | 8093（主机回环） | 离线 DAG、Flink 与 DolphinScheduler 试点 |

## 本机快速验证

准备 JDK 17、Maven、Node.js `^20.19.0 || >=22.12.0` 和前端依赖（`npm --prefix data-khaos-web ci`）。下面的入口并行执行后端测试和前端生产构建，日志保存在命令输出的临时目录。

```bash
# 提交前验证全部模块
bash scripts/test-fast.sh

# 只修改了 Flink 开发相关代码
bash scripts/test-fast.sh data-khaos-workflow,data-khaos-permission

# 首次缺少 Maven 依赖时允许下载
bash scripts/test-fast.sh --online
```

依赖和接口逻辑用本机测试验证。Flink、Kafka 或跨服务行为需要引擎验收时，先用 Maven 按模块打包 JAR，再使用已有容器镜像启动所需依赖。实时数仓样例见[订单链路](paas/realtime-warehouse.md)。

## 2. 快速部署（Docker Compose）

### 2.1 环境要求

- Docker 20.10+ / Docker Compose v2（`docker compose` 带 BuildKit）
- 内存：PaaS 默认栈 16 个容器实测约 6~7GB；同机再起 BI、实时栈或第二套环境时每套再加 3~4GB。Docker Desktop 只给 8GB 又同时跑两套时，JVM 会因内存不足在类加载阶段失败（日志里 `NoClassDefFoundError`，表现为进程在、端口却连不上），先把闲置环境 `docker stop` 掉再启动。

### 2.2 新装部署

一条命令完成环境检查、迁移、启动、冒烟和入口打印：

```bash
cp docker/.env.example docker/.env   # 按需修改密码/密钥
bash scripts/paas-up.sh              # PaaS：13 个后端 + MySQL/Redis/Nacos
bash scripts/paas-up.sh --with-demo  # 追加演示项目组、订单链路与看板
```

首次会构建镜像，只编译所选 Maven 模块及其依赖（`MVN_MODULES`）；之后重跑命中构建缓存。脚本结束时打印运行服务数、到可服务的耗时、冒烟结果和入口地址。

需要手工控制时按同一顺序分步执行：

```bash
docker compose -f docker/docker-compose.yml up -d --wait mysql redis nacos
bash scripts/db-migrate.sh apply
docker compose -f docker/docker-compose.yml up -d --build
bash docker/scripts/smoke-test.sh
```

启动范围由 profile 决定，未选中的场景不启动也不占资源：

| 范围 | 服务 | 何时需要 |
| --- | --- | --- |
| 默认（PaaS） | 网关 + 12 个 PaaS 服务 + MySQL/Redis/Nacos | 接入、编排、质量、发布、查询 |
| `visual` | `data-khaos-visual` | BI 数据集、图表与看板 |
| `realtime` | Hive 4 + 单节点 HDFS | 实时/湖仓表样例、DataX 的 HDFS 读写 |

```bash
docker compose -f docker/docker-compose.yml --profile visual --profile realtime up -d
```

停服务时带上同样的 profile，`down` 默认只清理没设 profile 的服务，否则 `visual`、`hive` 等容器会残留并占着网络和端口：

```bash
docker compose -f docker/docker-compose.yml --profile visual --profile realtime down
```

新库默认没有项目组，登录后所有项目页会提示「暂无具备数据开发权限的项目」。演示或验收环境用 `--with-demo` 装载演示数据（含 `pg_001`~`pg_003`、测试成员与订单链路）；生产环境按实际组织建项目组，并给成员分配含 `task:develop` 的项目角色。

### 2.3 验证

- 网关就绪：`curl http://localhost:8099/api/auth/captcha` 返回 `"code":0`
- 登录：`curl -X POST -H 'Content-Type: application/json' -d '{"username":"admin","password":"password"}' http://localhost:8099/api/auth/login`
- 服务注册：浏览器打开 `http://localhost:8848/nacos`（默认无鉴权），核对已启动的服务是否注册
- 接口文档（网关下发的各服务 Knife4j）：`http://localhost:8099/doc.html`

### 2.4 补数批次与分区追溯升级

已有 MySQL 数据卷执行 `bash scripts/db-migrate.sh apply` 即可：清单已把回填批次、发布实例和 PR 3 排在前述迁移之后，已应用的自动跳过。PR 3 脚本会刷新示例看板和资产配置，重复执行结果一致。迁移顺序与规则见 [2.8](#28-迁移升级与回退)。

补数重试使用原键、原区间和原参数。历史补数请求从原来的按日运行中恢复批次信息，已有歧义的历史键需要换新键。数据地图的资产详情可按业务日查看发布记录和运行，示例看板可从业务日期打开相同的证据页。当前追溯覆盖 MySQL DB-Sync 的 InnoDB 按日覆盖，旧运行缺少写入目标快照，重算后才会出现发布证据。示例使用 `ds_dw` 与 `ds_app` 两个数据源配置，均指向平台 MySQL 的 `data_khaos` 库。目标提交后由管道服务确认发布。若进程在这两步之间中断，先核对目标分区写入状态，再按原业务日期重跑。

#### 工作流外部恢复与 Flink 回执升级

新卷随 `db-migrate.sh apply` 初始化。存量卷在更新 workflow 服务前执行 `bash scripts/db-migrate.sh apply --phase upgrade`，补齐 DolphinScheduler 恢复审计、Flink SQL 回执字段和运行版本血缘。这些脚本可重复执行，已应用的会被跳过。更早版本先对照工作台和 Flink 文档补齐缺少的前置迁移。 [工作台迁移](workflow-studio.md#8-迁移与验证) · [Flink 运行迁移](paas/flink-studio.md#手动提交与运行记录)

新装后可通过冒烟脚本验证登录和各服务基础路由。存量升级后通过工作流详情与作业运行列表核对已有记录。单独复现离线订单验收时，在测试库配置 `ds_dw` 和 `ds_app` 指向 MySQL，触发 `wf_pr2c_orders` 的 `2026-11-17` 和 `2026-11-18` 业务日。期望 ADS 总额依次为 `359.50` 和 `648.00`。 [双日订单数据](../db/migrate-paas-pr2b.sql) · [质量门禁 DAG](../db/migrate-paas-pr2c.sql)

### 2.5 查询任务中心与本地验收

从 **数据开发 → SQL 开发编辑器** 提交后台查询。任务列表支持筛选、取消排队、停止接收运行结果、恢复 SQL 和查看结果。运行中的取消保留数据库请求，服务收到结果后丢弃它。同步执行和 CSV 仍走工作台的现有入口。

`POST /api/query/jobs` 接收 `requestId`（UUID）、`datasourceId`、可选的 `databaseName` 和一条普通 `SELECT`。相同账号和请求标识重复提交返回原任务，改动参数后需用新标识。用 `GET /api/query/jobs` 分页筛选，`GET /api/query/jobs/{id}` 读取状态，`GET /api/query/jobs/{id}/result` 读取成功结果，`POST /api/query/jobs/{id}/cancel` 取消。所有接口按当前登录用户访问其个人任务。

在 query 服务设置 `PERMISSION_CHECK=true` 可开启同步和后台 `SELECT` 的表权限校验。每张引用表均需显式 `SELECT` 或 `ALL` 授权。SQL 里省略库名时使用数据源配置的默认库。后台任务在真正执行时以提交者身份校验，权限被拒的任务进入 `FAILED` 且无可读结果。受管物化预览同时核对目标表授权和质量发布证据。

每个查询服务实例同时运行最多两个后台任务。等待超过 15 分钟的任务标记失败。执行中断后，超过 10 分钟的运行标记失败并可手动重提。结果沿用数据源的返回行数限制，任务最多留存 1 MiB 的结果，保留 24 小时。任务记录保留 30 天。

#### 查询用量

在查询任务栏展开「查询用量」，可查看最近 7、14 或 30 天的后台查询趋势。选择日期后任务列表按当日提交时间筛选，可以继续按状态过滤。空白日期仍保留在趋势里。统计按查询服务的本地日历，以提交日归组并读取任务的当前状态，成功任务的平均执行耗时只用有完整起止时间的记录，排除排队时间。

`GET /api/query/jobs/usage?days=7` 返回按日期升序排列的每日状态计数、成功任务计时样本数和执行总秒数。`days` 接受 1 至 30，含当天。`GET /api/query/jobs?submittedOn=YYYY-MM-DD` 返回同一日期口径的任务明细，支持原有的状态筛选和分页。两个接口都按登录账号隔离，复用查询任务表与已有索引。上线沿用查询任务中心的迁移。同步查询、引擎扫描量、资源账单与团队归因需要独立采集。

在仓库根目录执行下面的模块构建和前端编译。Java 测试自带内存库，首次准备依赖时去掉 `-o`。

```bash
mvn -o -pl data-khaos-query -am package
npm --prefix data-khaos-web run build
```

已有可用的 Compose 查询镜像时，可以把本地打包的 JAR 挂载到查询容器。已有数据卷先执行 `db/migrate-query-jobs.sql`，新建 MySQL 数据卷由 Compose 自动执行。下面的命令在仓库根目录运行。

```bash
docker compose -f docker/docker-compose.yml exec -T mysql \
  sh -c 'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" data_khaos' < db/migrate-query-jobs.sql

docker compose -f docker/docker-compose.yml -f docker/compose.query-dev.yml \
  up -d --no-build --no-deps --force-recreate query
```

后续迭代重复打包和重建 query 容器即可。联调结束后，用基础 Compose 文件重新创建 query 容器可恢复镜像内的 JAR。

### 2.6 平台监控告警

以平台管理员登录，进入 **监控运维 → 平台监控告警**。服务状态基于 Nacos 注册信息和 TCP 连通性，页面显示最近探测时间。连续三次出现实例缺失或不可达时生成告警与站内通知，连续两次完全可达时记录恢复并通知。注册中心查询异常时标记为未知，同一采样时间窗口内只计一次。管理员确认告警会保存确认时间，恢复由探测结果决定。首版覆盖 10 个 PaaS 服务的网络可用性，任务运行、引擎就绪、资源指标及邮件告警另行接入。

现有 MySQL 数据卷需执行 `db/migrate-platform-monitor.sql`。新建 Compose 数据卷会自动执行。通知服务与网关使用相同的 `JWT_SECRET`，探测可以通过 `PLATFORM_MONITOR_ENABLED=false` 暂停。

```bash
mvn -o -pl data-khaos-notification -am package
npm --prefix data-khaos-web run build
```

后端测试用内存数据库检查采样去重、恢复、告警与通知的事务一致性，以及管理员鉴权。平台监控首版的数据库验收目标为 MySQL，达梦环境待适配。

#### 项目实时作业运维

有项目 `task:develop` 权限的成员可以在 **实时运维 → 作业运维** 查看项目运行概览。接口为 `GET /api/workflow/flink/projects/{projectId}/operations`。活动运行按持有作业运行锁的记录计数，引擎运行中按最后保存的 `RUNNING` 状态统计。提交中包括准备和提交阶段。失败数按状态更新时间统计最近 24 小时。

Kafka 积压和输入水位线滞后分别取最近 120 秒有效样本的最大值，并显示上报的运行数。Kafka 读取已开启规则的最大分区积压。水位线滞后按后台巡检的采样时刻与输入水位线计算。界面区分零值、无有效样本和巡检未启用。

当前告警最多显示 20 条，按开启时间倒序排列。每条记录可以打开其运行的检查点诊断或运行指标。站内通知状态按同一运行的告警开启事件查询投递记录。已有库按监控启用范围执行对应迁移，开启通知使用与通知服务匹配的 `FLINK_ALERT_NOTIFICATION_TOKEN`。 [Flink 巡检与迁移](paas/flink-studio.md#检查点持续告警)

2026-12-01 使用隔离的 MySQL 8.0.46、Kafka 3.9.1、Flink 1.20.3 和 Flink CDC 3.6.0 实测订单链路。一个 TaskManager 提供 4 个 slot。启动 CDC、订单数仓和退款明细三个并行度为 1 的作业后，剩余 1 个 slot。在单个事务写入 1,000 笔支付订单和 1,000 笔退款，从发起写入到 DWD、DWS、ADS 与退款明细逐键对账完成耗时 5.64 秒。 [订单样例](paas/realtime-warehouse.md#cdc-双表路由与结构变更)

同一配置运行持续负载验收，16 批写入合计 16,000 条增量，提交耗时 75.69 秒。每批采样均剩 1 个 slot，订单和退款待落库峰值分别为 652 条和 814 条。末批提交后 6.59 秒完成对账，CDC、订单数仓和退款明细最近成功检查点的状态分别为 4,450、765,039 和 656,087 字节。TaskManager 停机期间额外写入 1,000 条记录，从发起启动到三个作业恢复检查点并完成对账耗时 77.26 秒。结果用于样例容量基线，生产配额待按实际集群和状态规模复测。 [持续负载复验](paas/realtime-warehouse.md#持续负载与恢复)

工作流模块 113 项测试通过，1 项外置 SQL Gateway 用例跳过。Chrome 隔离预览使用模拟接口验证了显示零积压、站内通知状态、打开告警诊断、项目切换、权限失败和 390 px 窄屏。

### 2.7 历史乱码修复

旧库若出现 `PR2C-è®¢å•†...`、`åœ°åŒº` 这类中文，是导入时客户端按 latin1 读取 UTF-8 文件导致的双重编码。执行一次修复脚本即可，脚本只命中双重编码值，可重复执行：

```bash
docker compose -f docker/docker-compose.yml exec -T mysql \
  sh -ec 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql --default-character-set=utf8mb4 -uroot' < db/migrate-fix-mojibake.sql
```

后续导入 SQL 统一加 `--default-character-set=utf8mb4`；`db/mysql-init.sql` 已内置 `SET NAMES utf8mb4` 兜底。

### 2.8 迁移、升级与回退

`db/migrations.tsv` 是唯一的迁移清单，按文件顺序记录版本、阶段、说明和特征对象探针；`scripts/db-migrate.sh` 按清单执行，并把版本、checksum、执行方式和耗时写入 `schema_version` 表。

```bash
bash scripts/db-migrate.sh list                    # 清单与状态
bash scripts/db-migrate.sh status                  # 附 checksum 异常（MODIFIED）
bash scripts/db-migrate.sh apply                   # 执行 schema 阶段未应用的迁移
bash scripts/db-migrate.sh apply --phase upgrade   # 存量升级阶段
bash scripts/db-migrate.sh verify                  # 校验已登记迁移的特征对象真实存在
```

- 已登记且 checksum 未变的迁移直接跳过，重复执行部署命令不会重复建表建列。
- 特征对象已存在但未登记时按 `ADOPT` 补登记，不重放 DDL，避免存量卷报「表已存在」。
- 已发行迁移的内容不得修改，否则 status 报 `MODIFIED`；需要修正时新增一条迁移。
- 执行失败不登记，修好后重跑即可，半途中断的步骤不会被当成已完成。

存量升级：

```bash
docker exec dk-mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysqldump -uroot \
  --single-transaction --routines --databases data_khaos' > backup-$(date +%Y%m%d-%H%M%S).sql
bash scripts/paas-up.sh --upgrade
```

回退：迁移不自动回退。回退到旧版本镜像时保留数据卷直接启动即可，新增列和新增表对旧代码无影响。涉及删列改名的破坏性变更必须随发布说明提供降级迁移，按 `schema_version` 记录的版本逐条执行后，再切回旧镜像。

### 2.9 安装验收指标

新装和存量升级都按同一组指标留档，便于比较版本和环境：

```bash
docker compose -f docker/docker-compose.yml config --services        # 启动范围
docker compose -f docker/docker-compose.yml ps                        # 容器状态
docker stats --no-stream                                              # 资源占用
```

`scripts/paas-up.sh` 结束时会直接输出运行服务数、到可服务耗时和冒烟通过项；耗时从启动基础设施开始计时，到网关 `/api/auth/captcha` 返回 `code: 0` 为止。冒烟账号默认 `admin / password`，存量环境改过密码时用 `ADMIN_USER`/`ADMIN_PASS` 指定。

`scripts/verify-paas-install.sh` 把两种验收串起来，证据写到 `/tmp/dk-install-<时间戳>/`（启动范围、`compose ps`、`docker stats`、迁移与冒烟日志）：

```bash
ADMIN_PASS=<存量密码> bash scripts/verify-paas-install.sh              # 空卷 + 存量
bash scripts/verify-paas-install.sh --scenario empty --yes            # 只验证空卷新装
```

空卷场景会临时 down 主栈（主数据卷不动），用独立空卷 `dk-verify-mysql-data` 起一套，结束后自动清理并恢复主栈。

2026-12-03 本机实测（Docker Desktop，11.67GB 内存，镜像已构建）：

| 场景 | 结果 |
| --- | --- |
| 空卷新装 | 16 个容器；迁移登记 49 条（schema 41 + demo 8），失败 0；重复执行 0 条；对象校验异常 0；冒烟 16/16；常驻内存约 7.2GB（Nacos 1.05GB、MySQL 0.47GB、13 个 JVM 各约 0.42GB） |
| 存量升级 | 迁移全部跳过（登记数 49 → 49）；项目组 4 个保留；`pr2_ads_region_gmv` 在 `2026-11-18` 仍为 `648.00`；冒烟 16/16 |
| 到可服务 | 容器已创建时约 20 秒；`down` 后整套重建约 3 分钟 |

## 3. 生产部署（达梦 DM8）

### 3.1 差异点

| 维度 | 开发 | 生产 |
|------|------|------|
| 数据库 | MySQL 8（application.yml 默认） | 达梦 DM8 |
| 构建 | `mvn clean install` | `mvn clean install -Pprod`（引入 `DmJdbcDriver18`） |
| 连接配置 | `MYSQL_HOST/...` 环境变量 | 指向 DM8 实例的 JDBC 连接 |
| 密钥 | 默认值 | 必须更换 `JWT_SECRET` / `AES_KEY` |

### 3.2 达梦连接示例

```yaml
spring:
  datasource:
    driver-class-name: dm.jdbc.driver.DmDriver
    url: jdbc:dm://<dm8-host>:5236/DATA_KHAOS
    username: data_khaos
    password: <强密码>
```

> 达梦初始化脚本见 `db/init.sql`；主键采用雪花算法 `VARCHAR(32)`，避免达梦自增序列性能问题。

## 4. 运维手册

### 4.1 常用命令

```bash
# 查看全部服务状态
docker compose ps

# 跟踪某服务日志
docker compose logs -f -t <service>

# 重启单个服务（改配置后）
docker compose up -d <service>

# 全部停止（保留数据）
docker compose down

# 全部停止并重置数据（重建数据库）
docker compose down -v

# 健康检查：服务进程
docker exec dk-gateway sh -c 'jps'
```

### 4.2 故障排查

| 症状 | 排查步骤 |
|------|----------|
| 服务反复重启（restarting） | `docker compose logs <svc>`，多为数据库/Nacos 未就绪，等待 infra 健康后再拉起 |
| 登录失败 / 401 | 确认 MySQL 种子数据已初始化（admin 存在）；确认 `JWT_SECRET` 各服务一致 |
| 服务注册不上 | 确认 `NACOS_ADDR` 指向 `nacos:8848`；`nc -zv nacos 8848` 可通；查看 nacos 控制台 |
| 网关 503 | 目标服务未注册到 Nacos，检查对应服务日志 |
| 限流触发 429 | `/api/query` 默认 10 req/s，调大 `replenishRate` 或确认 Redis 连通 |
| 时区错乱 | 镜像已内置 `-Duser.timezone=Asia/Shanghai`，如需调整改 `docker/Dockerfile` 的 `JAVA_OPTS` |

### 4.3 数据备份

- MySQL：`docker exec dk-mysql sh -c 'exec mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --all-databases' > backup.sql`
- Nacos 配置：Nacos 数据挂载在 `nacos-data` 卷，备份该卷即可。

## 5. 安全加固清单（上线前）

- [ ] 更换 `JWT_SECRET`、`AES_KEY`（`.env` / 环境变量），长度 ≥ 32 字符
- [ ] 修改 MySQL root 密码与默认管理员 `admin` 密码
- [ ] 启用 Nacos 鉴权（`NACOS_AUTH_ENABLE=true` + 配置用户名密码）
- [ ] 网关白名单仅保留 `/api/auth/login`、`/api/auth/captcha`、接口文档
- [ ] 数据源密码字段已 AES 加密落库，确认 `AES_KEY` 托管于密钥管理服务
- [ ] 生产启用达梦 DM8 + `mvn -Pprod` 构建
