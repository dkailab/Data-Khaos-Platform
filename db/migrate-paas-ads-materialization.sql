-- ============================================================
-- PaaS 订单示例：为 ADS 任务开启受管物化
--
-- 对外契约（/api/data/v1/order-region-gmv、分区就绪检查、BI 看板）要求
-- 目标分区有 dk_materialization_version 标记，否则查询侧判定「没有可查询的
-- 质量通过发布」。该开关由 DB-Sync 任务配置的 serveMaterialization 决定，
-- 新装环境需要在演示数据里种上，避免每次验收手工改配置。
--
-- 幂等：只补 serveMaterialization，保留任务已有的其它配置键。
-- ============================================================

UPDATE pipeline_task
SET config = JSON_SET(COALESCE(config, JSON_OBJECT()), '$.serveMaterialization', TRUE)
WHERE id = 'pipe_pr2b_ads';
