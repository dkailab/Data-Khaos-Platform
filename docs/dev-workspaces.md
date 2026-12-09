# 实时开发与离线开发（入口整理）

统一在「作业开发」工作区，按运行模式划分。历史原因存在过两个“SQL 作业”列表（一个全模式、一个仅流式），展示的是同一份 Flink 资产，已去重。

## 实时开发（STREAMING）

| 入口 | 路由 | 产物 |
| --- | --- | --- |
| 实时 SQL 作业 | `/jobs/realtime/sql` | Flink SQL 作业（FlinkDefinition/SQL） |
| 实时程序作业 | `/jobs/realtime/jar` | JAR 程序（entryClass/参数/UDF 依赖） |

调试链路：格式化 → 调试校验（本地语法；绑定网关后追加运行时 prepare）→ 血缘 → 执行选中/全部 → 运行记录。运行要求项目已绑定 Flink SQL Gateway（或 `FLINK_RUN_SIMULATE=true` 模拟）。

## 离线开发（BATCH）

| 入口 | 路由 | 产物 |
| --- | --- | --- |
| 批处理 SQL 作业 | `/jobs/offline/sql` | Flink SQL（批模式） |
| 批处理程序作业 | `/jobs/offline/jar` | 批 JAR 程序 |
| 调度工作流 | `/jobs/offline` | 工作流定义与实例（DAG） |

## 项目与工具

| 入口 | 路由 | 用途 |
| --- | --- | --- |
| OneSQL 取数 | `/jobs/onesql` | 自然语言/模板化取数与物化 |
| SQL 开发编辑器 | `/query/query` | 即席 SQL 与查询任务（query_job，含项目归属） |
| 函数库 | `/jobs/functions` | Flink UDF 资产（实时/离线共用） |
| 项目空间 | `/project-workspace` | 项目总览：成员、授权、任务与运行汇总 |

> 注意：`SQL 开发编辑器`（即席查询）与 `OneSQL 取数` 是两件事——前者面向人写 SQL，后者面向按需取数/物化。

## 已去重

- `/jobs/flink/sql`、`/jobs/flink/jar` 原“全部模式 SQL 作业/程序作业”入口已**重定向**到 `/jobs/realtime/*`，避免与专用列表重复。
- 菜单只保留上表入口；同一资产只有一处编辑/版本/运行视图。
