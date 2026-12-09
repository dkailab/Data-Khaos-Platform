-- ============================================================
-- 跨域治理：分区指标注册与共享授权（GOV-02）
--
-- gov_zone_metric：同一指标编码在不同区（CORE/SECRET/DEV）分别管理
--                 名称、口径与默认权限；status=DRAFT 表示未发布口径。
-- gov_shared_access：项目对指标的共享授权，apply_id 关联 app_apply，
--                 支持从共享池回查申请来源。
-- 阶段：schema
-- ============================================================

CREATE TABLE IF NOT EXISTS gov_zone_metric (
    id               VARCHAR(32) PRIMARY KEY,
    zone_code        VARCHAR(20) NOT NULL COMMENT 'CORE/SECRET/DEV',
    metric_code      VARCHAR(100) NOT NULL,
    metric_name      VARCHAR(200) NOT NULL,
    definition       VARCHAR(1000) COMMENT '口径定义（不同粒度/过滤条件）',
    default_permission VARCHAR(50) DEFAULT 'PROJECT_MEMBER' COMMENT 'PUB/PROJECT_MEMBER/APPROVAL_REQUIRED',
    status           VARCHAR(20) DEFAULT 'PUBLISHED' COMMENT 'PUBLISHED/DRAFT',
    create_time      DATETIME DEFAULT CURRENT_TIMESTAMP,
    update_time      DATETIME DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uk_zone_metric (zone_code, metric_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='跨域分区指标注册表';

CREATE TABLE IF NOT EXISTS gov_shared_access (
    id               VARCHAR(32) PRIMARY KEY,
    metric_code      VARCHAR(100) NOT NULL,
    project_group_id VARCHAR(32) NOT NULL,
    applicant_id     VARCHAR(32) COMMENT '申请人',
    zone_code        VARCHAR(20) DEFAULT 'CORE',
    permission       VARCHAR(50) DEFAULT 'READ',
    status           VARCHAR(20) DEFAULT 'ACTIVE' COMMENT 'ACTIVE/REVOKED',
    apply_id         VARCHAR(32) COMMENT '共享池申请单号（app_apply.id）',
    create_time      DATETIME DEFAULT CURRENT_TIMESTAMP,
    update_time      DATETIME DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_gov_access_metric (metric_code),
    INDEX idx_gov_access_project (project_group_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='跨域共享授权表';

INSERT INTO gov_zone_metric
    (id, zone_code, metric_code, metric_name, definition, default_permission, status)
VALUES
    ('gzm_core_region_gmv', 'CORE', 'region_gmv', '订单成交额（核心）',
     'SUM(gmv)，按地区汇总，来源 pr2_ads_region_gmv；发布分区日更', 'PROJECT_MEMBER', 'PUBLISHED'),
    ('gzm_secret_region_gmv', 'SECRET', 'region_gmv', '订单成交额（密级）',
     'SUM(gmv)，按地区汇总，含客户维度风险标签；调用需审批', 'APPROVAL_REQUIRED', 'PUBLISHED'),
    ('gzm_dev_region_gmv', 'DEV', 'region_gmv', '订单成交额（开发测试）',
     '开发联调口径，允许天级重算覆盖，不得用于对外发布', 'PROJECT_MEMBER', 'DRAFT'),
    ('gzm_core_city_gmv', 'CORE', 'city_gmv', '订单成交额（城市粒度）',
     'SUM(gmv)，按城市汇总，用于下钻；与地区口径同源不同粒度', 'PROJECT_MEMBER', 'PUBLISHED')
ON DUPLICATE KEY UPDATE
    metric_name = VALUES(metric_name), definition = VALUES(definition),
    default_permission = VALUES(default_permission), status = VALUES(status),
    update_time = NOW();

-- 两个开发项目的共享记录：pg_001 有 ADS 调用授权（回查原申请），pg_002 通过 MART 申请接入城市口径
INSERT INTO gov_shared_access
    (id, metric_code, project_group_id, applicant_id, zone_code, permission, status, apply_id)
SELECT CONCAT('gsa_region_', id), 'region_gmv', 'pg_001', applicant_id, 'CORE', 'READ', 'ACTIVE', id
FROM app_apply WHERE apply_type = 'WAREHOUSE_API' LIMIT 1;

INSERT INTO gov_shared_access
    (id, metric_code, project_group_id, applicant_id, zone_code, permission, status, apply_id)
SELECT CONCAT('gsa_city_', id), 'city_gmv', 'pg_002', applicant_id, 'CORE', 'READ', 'ACTIVE', id
FROM app_apply WHERE apply_type = 'MART' LIMIT 1;
