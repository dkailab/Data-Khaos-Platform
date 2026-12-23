-- BI P0 加固：受控分享表 + 版本快照唯一约束

CREATE TABLE IF NOT EXISTS visual_dashboard_share (
    id            VARCHAR(32) NOT NULL PRIMARY KEY COMMENT '主键ID',
    dashboard_id  VARCHAR(32) NOT NULL COMMENT '仪表板ID',
    token         VARCHAR(64) NOT NULL COMMENT '分享令牌',
    password_hash VARCHAR(128) DEFAULT NULL COMMENT '提取码SHA-256哈希（空=无需提取码）',
    expire_at     DATETIME DEFAULT NULL COMMENT '失效时间（空=长期有效）',
    revoked       TINYINT DEFAULT 0 COMMENT '是否取消 0:有效 1:已取消',
    create_by     VARCHAR(64) DEFAULT NULL COMMENT '创建人ID',
    create_time   DATETIME DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    UNIQUE KEY uk_share_token (token),
    INDEX idx_share_dashboard (dashboard_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='看板受控分享链接表';

-- 同一看板版本号唯一（幂等创建）
SET @uk_exists := (
    SELECT COUNT(1) FROM information_schema.statistics
    WHERE table_schema = DATABASE()
      AND table_name = 'visual_dashboard_version'
      AND index_name = 'uk_dv_dashboard_version'
);
SET @ddl := IF(@uk_exists = 0,
    'ALTER TABLE visual_dashboard_version ADD UNIQUE KEY uk_dv_dashboard_version (dashboard_id, version)',
    'SELECT 1');
PREPARE dk_stmt FROM @ddl;
EXECUTE dk_stmt;
DEALLOCATE PREPARE dk_stmt;
