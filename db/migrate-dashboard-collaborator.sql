-- 看板协作成员（权限管控：EDITOR 可编辑 / VIEWER 只读）
CREATE TABLE IF NOT EXISTS visual_dashboard_collaborator (
    id           VARCHAR(32) PRIMARY KEY,
    dashboard_id VARCHAR(32) NOT NULL COMMENT '仪表板ID',
    user_id      VARCHAR(64) NOT NULL COMMENT '用户ID',
    username     VARCHAR(100) COMMENT '用户名快照',
    role         VARCHAR(20) DEFAULT 'VIEWER' COMMENT 'EDITOR/VIEWER',
    create_by    VARCHAR(64),
    create_time  DATETIME DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uk_dash_collab_user (dashboard_id, user_id),
    INDEX idx_dash_collab (dashboard_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='仪表板协作成员表';
