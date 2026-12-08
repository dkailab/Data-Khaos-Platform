# SQL-01 查询任务归项目与身份

对应 roadmap「接平台的项目、账号和授权后，查询任务需要归属明确」。实现落在 `data-khaos-query` 的查询任务（`query_job`）上。

## 规则

- `query_job.project_id`（迁移 051，可空）：任务同时归属用户与项目组。
- 提交（`POST /api/query/jobs`）带 `projectId` 时，经权限服务校验当前用户是该组成员；不是成员或权限服务不可用分别返回 `404 查询任务不存在` / 明确系统错误，不泄露归属。
- 列表（`GET /api/query/jobs?projectId=...`）与用量（`GET /api/query/jobs/usage?days=&projectId=`）均可按项目过滤，且同样先校验成员身份；不带参数时保持原有“只看自己”的语义（聚合行不带 projectId）。
- 详情/结果/取消继续按 `user_id` 强制归属，跨用户读取得到 404。

## 验收

```bash
scripts/verify-query-job-ownership.sh   # 6 项：成员提交、非成员拒绝、项目过滤、跨用户隔离
```

实测 **6/6 PASS**（lisi/pg_001 可提交并过滤；wangwu 指定 pg_001 被拒；zhangsan 读 lisi 任务 404）。单元测试覆盖同一规则（`QueryJobLifecycleTest.bindsQueryJobToProjectAndFiltersByMembership`），全量 6+23+8+… 通过。

## 验收与边界

脚本 9 项：成员提交、非成员拒绝、项目过滤、跨用户读取隔离，以及项目用量可读/带 projectId/越权拒绝。实测 **9/9 PASS**。

边界：项目成员关系来自权限服务；权限服务不可用时提交带项目的任务会被拒绝（保守失败）。
