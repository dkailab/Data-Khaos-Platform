-- BI 看板回收站：软删除标记与索引（幂等）

SET @col_exists := (
    SELECT COUNT(1) FROM information_schema.columns
    WHERE table_schema = DATABASE() AND table_name = 'visual_dashboard' AND column_name = 'deleted'
);
SET @ddl := IF(@col_exists = 0,
    'ALTER TABLE visual_dashboard ADD COLUMN deleted TINYINT DEFAULT 0 COMMENT ''0:正常 1:回收站''',
    'SELECT 1');
PREPARE dk_stmt FROM @ddl; EXECUTE dk_stmt; DEALLOCATE PREPARE dk_stmt;

SET @idx_exists := (
    SELECT COUNT(1) FROM information_schema.statistics
    WHERE table_schema = DATABASE() AND table_name = 'visual_dashboard' AND index_name = 'idx_visual_dashboard_deleted'
);
SET @ddl := IF(@idx_exists = 0,
    'ALTER TABLE visual_dashboard ADD INDEX idx_visual_dashboard_deleted (deleted, create_by)',
    'SELECT 1');
PREPARE dk_stmt FROM @ddl; EXECUTE dk_stmt; DEALLOCATE PREPARE dk_stmt;
