-- 看板收藏（"我收藏的" 列表）
CREATE TABLE IF NOT EXISTS visual_dashboard_favorite (
    id           VARCHAR(32) PRIMARY KEY,
    dashboard_id VARCHAR(32) NOT NULL COMMENT '仪表板ID',
    user_id      VARCHAR(64) NOT NULL COMMENT '用户ID',
    create_time  DATETIME DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uk_dash_fav_user (dashboard_id, user_id),
    INDEX idx_dash_fav_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='仪表板收藏表';
