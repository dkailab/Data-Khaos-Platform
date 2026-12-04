-- ============================================================
-- BIChat 独立留痕库（data_khaos_chat）
--
-- 只建 BIChat 自有的留痕表；问数登记（mart_chat_query）仍在 PaaS 库，
-- 由服务经网关读取。BIChat 独立部署时执行：
--   DK_MIGRATIONS=db/migrations.chat.tsv DK_DB_NAME=data_khaos_chat \
--     bash scripts/db-migrate.sh apply --phase chat
-- 阶段：chat
-- ============================================================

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

-- 允许旧部署把 048 登记进主清单（PaaS 默认不跑 chat 阶段）
