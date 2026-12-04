-- ============================================================
-- 项目关联列（visual_dashboard / visual_dataset）
--
-- 背景：BI-03 把看板与数据集迁入独立库时补了 project_id；PaaS 源库补同一列，
--       保证双向同步（bi-cutover.sh --sync-back）列清单一致。
-- 幂等：存储过程补列 + 幂等索引。
-- 阶段：schema（主库与 BI 库都会执行；BI 库已有该列时自动跳过）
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
CREATE PROCEDURE dk_add_idx(IN t VARCHAR(64), IN i VARCHAR(64), IN cols VARCHAR(255))
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.statistics
                 WHERE table_schema = DATABASE() AND table_name = t AND index_name = i) THEN
    SET @s = CONCAT('ALTER TABLE `', t, '` ADD INDEX `', i, '` (', cols, ')');
    PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
  END IF;
END ;;
DELIMITER ;

CALL dk_add_col('visual_dashboard','project_id','`project_id` VARCHAR(32) COMMENT ''所属项目ID''');
CALL dk_add_col('visual_dataset','project_id','`project_id` VARCHAR(32) COMMENT ''所属项目ID''');
CALL dk_add_idx('visual_dashboard','idx_dashboard_project','project_id');
CALL dk_add_idx('visual_dataset','idx_dataset_project','project_id');

DROP PROCEDURE IF EXISTS dk_add_col;
DROP PROCEDURE IF EXISTS dk_add_idx;
