-- ============================================================
-- 业务告警规则与事件（OPS-01 常驻阈值层）
--
-- biz_alarm_rule：延迟、错误率、新鲜度等阈值规则
-- biz_alarm_event：规则触发/恢复的事件，关联站内通知
-- 阶段：schema（PaaS 主库；通知服务读取）
-- ============================================================

CREATE TABLE IF NOT EXISTS biz_alarm_rule (
    id               VARCHAR(32) PRIMARY KEY,
    rule_code        VARCHAR(100) NOT NULL COMMENT '规则编码',
    rule_name        VARCHAR(200) NOT NULL,
    metric_type      VARCHAR(20) NOT NULL COMMENT 'LATENCY/ERROR_RATE/FAILURE_COUNT/FRESHNESS',
    window_minutes   INT DEFAULT 10 COMMENT '统计窗口（分钟）',
    threshold        DECIMAL(18,4) NOT NULL COMMENT '阈值：延迟ms / 错误率% / 滞后分钟',
    enabled          TINYINT DEFAULT 1,
    cooldown_minutes INT DEFAULT 15 COMMENT '恢复后冷却期，避免抖动重开',
    description      VARCHAR(500),
    create_time      DATETIME DEFAULT CURRENT_TIMESTAMP,
    update_time      DATETIME DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uk_biz_alarm_rule_code (rule_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='业务告警规则表';

CREATE TABLE IF NOT EXISTS biz_alarm_event (
    id               VARCHAR(32) PRIMARY KEY,
    rule_code        VARCHAR(100) NOT NULL,
    severity         VARCHAR(20) DEFAULT 'WARN' COMMENT 'CRITICAL/WARN',
    status           VARCHAR(20) DEFAULT 'OPEN' COMMENT 'OPEN/RECOVERED',
    actual_value     DECIMAL(18,4) COMMENT '触发时实际值',
    threshold        DECIMAL(18,4) COMMENT '触发阈值',
    context          VARCHAR(1000) COMMENT '定位信息（项目/分区/服务/契约）',
    opened_at        DATETIME DEFAULT CURRENT_TIMESTAMP,
    recovered_at     DATETIME,
    acknowledged_at  DATETIME,
    acknowledged_by  VARCHAR(32),
    create_time      DATETIME DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间（对齐 BaseEntity）',
    INDEX idx_biz_alarm_event_status (status),
    INDEX idx_biz_alarm_event_rule (rule_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='业务告警事件表';

INSERT INTO biz_alarm_rule
    (id, rule_code, rule_name, metric_type, window_minutes, threshold, enabled, cooldown_minutes, description)
VALUES
    ('bar_latency_order', 'ORDER_QUERY_P95', '订单查询延迟 p95', 'LATENCY', 10, 1500, 1, 15,
     '近 10 分钟订单契约查询 p95 超过 1500ms 触发'),
    ('bar_error_order', 'ORDER_QUERY_ERROR', '订单查询失败次数', 'FAILURE_COUNT', 5, 3, 1, 15,
     '近 5 分钟订单查询失败超过 3 次触发（避免成功率稀释）'),
    ('bar_freshness_ads', 'ADS_REGION_FRESHNESS', '地区 ADS 新鲜度', 'FRESHNESS', 60, 48, 1, 60,
     '地区成交额 ADS 最新发布时间滞后超过 48 小时触发')
ON DUPLICATE KEY UPDATE
    rule_name = VALUES(rule_name), metric_type = VALUES(metric_type),
    window_minutes = VALUES(window_minutes), threshold = VALUES(threshold),
    enabled = VALUES(enabled), cooldown_minutes = VALUES(cooldown_minutes),
    description = VALUES(description), update_time = NOW();
