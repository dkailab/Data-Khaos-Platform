-- ============================================================
-- BICHAT-01 问数登记与留痕
--
-- mart_chat_query：BIChat 允许执行的只读契约登记（白名单）
-- chat_qa_record ：问数留痕，串起「谁 / 问什么 / 命中哪个发布批次」
-- 阶段：schema（主库执行；BIChat 独立库在 BICHAT-02 单独处理）
-- ============================================================

CREATE TABLE IF NOT EXISTS mart_chat_query (
    id               VARCHAR(32) PRIMARY KEY COMMENT '登记项ID',
    metric_code      VARCHAR(100) NOT NULL COMMENT '指标编码（mart_metric.metric_code）',
    metric_name      VARCHAR(200) COMMENT '指标名称',
    query_name       VARCHAR(200) NOT NULL COMMENT '问法名称',
    contract_path    VARCHAR(300) NOT NULL COMMENT '已登记的只读契约路径（相对网关）',
    dimensions       VARCHAR(300) COMMENT '允许维度（逗号分隔）',
    default_dimension VARCHAR(100) COMMENT '默认维度',
    unit             VARCHAR(20) COMMENT '金额单位',
    status           TINYINT DEFAULT 1 COMMENT '1 可用 0 停用',
    description      VARCHAR(500) COMMENT '口径说明',
    create_time      DATETIME DEFAULT CURRENT_TIMESTAMP,
    update_time      DATETIME DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uk_chat_query_metric (metric_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='问数登记查询表';

CREATE TABLE IF NOT EXISTS chat_qa_record (
    id                VARCHAR(32) PRIMARY KEY COMMENT '主键ID',
    request_id        VARCHAR(64) NOT NULL COMMENT '问数请求ID',
    user_id           VARCHAR(64) COMMENT '提问用户',
    question          VARCHAR(500) NOT NULL COMMENT '原始问题',
    status            VARCHAR(32) COMMENT 'OK/CLARIFY/NOT_REGISTERED/NO_DATA/NO_PERMISSION/UPSTREAM_ERROR',
    metric_code       VARCHAR(100) COMMENT '解析指标编码',
    biz_date          VARCHAR(20) COMMENT '业务日',
    amount            DECIMAL(18,4) COMMENT '汇总金额',
    publication_id    VARCHAR(64) COMMENT '命中发布批次',
    quality_snapshot_id VARCHAR(64) COMMENT '质量快照',
    answer_text       TEXT COMMENT '展示回答',
    contract_path     VARCHAR(300) COMMENT '实际调用契约',
    upstream_code     INT COMMENT '上游业务码',
    cost_ms           BIGINT COMMENT '耗时(ms)',
    error_message     VARCHAR(1000) COMMENT '失败原因',
    create_time       DATETIME DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uk_chat_qa_request (request_id),
    INDEX idx_chat_qa_user (user_id),
    INDEX idx_chat_qa_pub (publication_id),
    INDEX idx_chat_qa_create (create_time)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='问数留痕表';

INSERT INTO mart_chat_query
    (id, metric_code, metric_name, query_name, contract_path, dimensions, default_dimension, unit, status, description)
VALUES
    ('cq_pr2_region_gmv', 'region_gmv', '订单成交额', '订单成交额（按地区）',
     '/api/data/v1/order-region-gmv', 'pr2_region', 'pr2_region', '元', 1,
     'PR2 示例：按业务日与地区汇总的订单成交额，取自已发布的 ADS 地区成交额分区')
ON DUPLICATE KEY UPDATE
    metric_name = VALUES(metric_name), query_name = VALUES(query_name),
    contract_path = VALUES(contract_path), dimensions = VALUES(dimensions),
    default_dimension = VALUES(default_dimension), unit = VALUES(unit),
    status = VALUES(status), description = VALUES(description), update_time = NOW();
