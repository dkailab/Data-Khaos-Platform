# RT-02 Flink 提交失败、回执恢复与同键重放

前置：RT-01 外部化运行。目标：覆盖「明确失败、回执未知、恢复后找到原 Job ID、同键重放」，并验证不会重复启动；同时确认该能力已随存量迁移落地。

## 能力位置

- `FlinkDeploymentService.submit`：同 `requestId` 先查既有运行，命中即返回同一运行（幂等）；派发中持久化 `gateway_session_handle/gateway_operation_handle`。
- 提交读取 Job ID 抛异常时进入 `RECONCILING`；`refresh`/`observe` 用回执查询原始作业句柄，成功后回填 `engine_job_id`，清除临时回执字段，并 `close(session)`。
- 存量迁移：`db/migrate-flink-submission-recovery.sql`（036）增加回执两列。

## 验收脚本

```bash
scripts/verify-flink-recovery.sh        # 确定性模拟网关；真实网关设置 DK_FLINK_SQL_GATEWAY 后追加
```

| 场景 | 对应用例 |
| --- | --- |
| 明确失败且不派发（未生成 INSERT 计划 → FAILED，不创建运行） | `rejectsInvalidInsertBeforeDispatchAndAllowsCorrectedVersion` |
| 同键重放返回同一运行 | 同上（requestKey 幂等） |
| 回执未知 → RECONCILING，可继续 refresh | `recoversOriginalSqlSubmissionReceiptWithoutDispatchingAgain` |
| 恢复原 Job ID 且不重复启动（dispatches=1，最终 FINISHED 无活动运行） | 同上 |

实测 **PASS**（模拟网关用例全绿；真实网关未配置时跳过并在日志说明）。

## 边界

- 真实 Flink 网关路径需要在环境提供 `DK_FLINK_SQL_GATEWAY`/`DK_FLINK_JOBMANAGER` 才会执行。
- 回执查询仍依赖网关可用性；不可用时保持 RECONCILING，等待下一次 refresh，不会盲目重启作业。
