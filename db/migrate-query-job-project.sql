-- ============================================================
-- SQL-01：查询任务归项目与身份
--
-- query_job 增加 project_id（可选）：任务同时归属用户与项目组；
-- 提交时校验当前用户在该项目组内，列表/用量可按项目过滤。
-- 幂等：存储过程补列 + 索引。阶段：schema
-- ============================================================

DROP PROCEDURE IF EXISTS dk_add_col;
DROP PROCEDURE IF EXISTS dk_add_idx;
DELIMITER ;;
CREATE PROCEDURE dk_add_col(IN t VARCHAR(64), IN c VARCHAR(64), IN ddl TEXT)
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns
                 WHERE table_schema = DATABASE() AND table_name = t AND column_name = c) THEN
    SET @s = CONCAT('ALTER TABLE `', t, '` ADD COLUMN ', ddl);
    PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
  END IF;
END ;;
CREATE PROCEDURE dk_add_idx(IN t VARCHAR(64), i VARCHAR(64), cols VARCHAR(255))
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.statistics
                 WHERE table_schema = DATABASE() AND table_name = t AND index_name = i) THEN
    SET @s = CONCAT('ALTER TABLE `', t, '` ADD INDEX `', i, '` (', cols, ')');
    PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
  END IF;
END ;;
DELIMITER ;

CALL dk_add_col('query_job','project_id','`project_id` VARCHAR(32) COMMENT ''所属项目组ID''');
CALL dk_add_idx('query_job','idx_query_job_project','project_id');

DROP PROCEDURE IF EXISTS dk_add_col;
DROP PROCEDURE IF EXISTS dk_add_idx;
