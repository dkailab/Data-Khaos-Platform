-- ============================================================
-- BICHAT-02：问数留痕补充 PaaS 版本
--
-- 目的：requestId -> PaaS 版本 + 业务日 + 发布证据 可追溯
-- 幂等：存储过程补列。阶段：schema（主库）/ chat（独立库）。
-- ============================================================

DROP PROCEDURE IF EXISTS dk_add_col;
DELIMITER ;;
CREATE PROCEDURE dk_add_col(IN t VARCHAR(64), IN c VARCHAR(64), IN ddl TEXT)
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns
                 WHERE table_schema = DATABASE() AND table_name = t AND column_name = c) THEN
    SET @s = CONCAT('ALTER TABLE `', t, '` ADD COLUMN ', ddl);
    PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
  END IF;
END ;;
DELIMITER ;

CALL dk_add_col('chat_qa_record','paas_version',
  '`paas_version` VARCHAR(32) COMMENT ''PaaS 版本（用于按 requestId 关联证据链）''');

DROP PROCEDURE IF EXISTS dk_add_col;
