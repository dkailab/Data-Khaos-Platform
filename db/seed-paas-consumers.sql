-- ============================================================
-- PaaS 消费侧演示账号
--
-- 1) lisi（pg_user_002）与 wangwu（pg_user_003）是零售/风险项目组的开发者账号，
--    seed-project-group.sql 只写了占位密码 'x'，无法登录。验收契约时必须用
--    「非内置管理员」账号签发凭据（内置 admin 会被拒绝），且需要两个数据权限不同
--    的账号对比授权与跨项目拒绝：lisi 在 pg_001、wangwu 在 pg_003。
--    这里把演示账号口令对齐到内置管理员，仅用于本地演示环境。
-- 2) 订单 ADS 资产对零售项目组开放 SELECT，供消费侧按资产权限查询。
-- ============================================================

UPDATE sys_user
SET password = (SELECT p FROM (SELECT password AS p FROM sys_user WHERE id = '1') AS t)
WHERE username IN ('lisi', 'wangwu');

INSERT INTO sys_table_permission
    (id, datasource_id, database_name, table_name, permission_type, role_id, user_id, project_group_id, grant_type, status)
VALUES
    ('tp_paas_ads_gmv', 'ds_app', 'data_khaos', 'pr2_ads_region_gmv', 'SELECT',
     NULL, NULL, 'pg_001', 'PROJECT_GROUP', 1),
    -- 质量门禁的快照来源是 DWS 表；证据链会按调用者的数据权限过滤血缘，
    -- 只授 ADS 会让普通成员看不到上游，从而取不到质量快照。
    ('tp_paas_dws_gmv', 'ds_app', 'data_khaos', 'pr2_dws_region_daily', 'SELECT',
     NULL, NULL, 'pg_001', 'PROJECT_GROUP', 1)
ON DUPLICATE KEY UPDATE permission_type = VALUES(permission_type), status = 1;
