-- ============================================================
-- 修复历史种子数据的中文双层编码
--
-- 背景：scripts/db-migrate.sh 早期用 mysql 客户端默认字符集（latin1）导入
-- UTF-8 的 SQL 文件，中文的 UTF-8 字节被当成 latin1 字符再存进 utf8mb4 列，
-- 读出来是「PR2 è®¢å•åœ°åŒºæˆäº¤é¢」这类乱码，影响看板标题、项目名、
-- 元数据描述、用户姓名等展示。
--
-- 处理：MySQL 的 latin1 实际是 cp1252，把乱码串按 latin1 还原成原始字节，
-- 再按 utf8mb4 解码即可复原。仅当字段含 latin1 重音字符（Ã Â å æ ç è é ä）
-- 时执行，正确的中文/英文不会命中这些字符。
-- 幂等：还原后特征消失，重复执行无副作用。
-- ============================================================

UPDATE `mart_dimension`
SET `dim_name` = CONVERT(BINARY(CONVERT(`dim_name` USING latin1)) USING utf8mb4)
WHERE INSTR(`dim_name`,'Ã')>0 OR INSTR(`dim_name`,'Â')>0 OR INSTR(`dim_name`,'å')>0 OR INSTR(`dim_name`,'æ')>0 OR INSTR(`dim_name`,'ç')>0 OR INSTR(`dim_name`,'è')>0 OR INSTR(`dim_name`,'é')>0 OR INSTR(`dim_name`,'ä')>0;

UPDATE `mart_metric`
SET `metric_name` = CONVERT(BINARY(CONVERT(`metric_name` USING latin1)) USING utf8mb4)
WHERE INSTR(`metric_name`,'Ã')>0 OR INSTR(`metric_name`,'Â')>0 OR INSTR(`metric_name`,'å')>0 OR INSTR(`metric_name`,'æ')>0 OR INSTR(`metric_name`,'ç')>0 OR INSTR(`metric_name`,'è')>0 OR INSTR(`metric_name`,'é')>0 OR INSTR(`metric_name`,'ä')>0;

UPDATE `mart_metric`
SET `unit` = CONVERT(BINARY(CONVERT(`unit` USING latin1)) USING utf8mb4)
WHERE INSTR(`unit`,'Ã')>0 OR INSTR(`unit`,'Â')>0 OR INSTR(`unit`,'å')>0 OR INSTR(`unit`,'æ')>0 OR INSTR(`unit`,'ç')>0 OR INSTR(`unit`,'è')>0 OR INSTR(`unit`,'é')>0 OR INSTR(`unit`,'ä')>0;

UPDATE `mart_model`
SET `model_name` = CONVERT(BINARY(CONVERT(`model_name` USING latin1)) USING utf8mb4)
WHERE INSTR(`model_name`,'Ã')>0 OR INSTR(`model_name`,'Â')>0 OR INSTR(`model_name`,'å')>0 OR INSTR(`model_name`,'æ')>0 OR INSTR(`model_name`,'ç')>0 OR INSTR(`model_name`,'è')>0 OR INSTR(`model_name`,'é')>0 OR INSTR(`model_name`,'ä')>0;

UPDATE `mart_warehouse_layer`
SET `layer_name` = CONVERT(BINARY(CONVERT(`layer_name` USING latin1)) USING utf8mb4)
WHERE INSTR(`layer_name`,'Ã')>0 OR INSTR(`layer_name`,'Â')>0 OR INSTR(`layer_name`,'å')>0 OR INSTR(`layer_name`,'æ')>0 OR INSTR(`layer_name`,'ç')>0 OR INSTR(`layer_name`,'è')>0 OR INSTR(`layer_name`,'é')>0 OR INSTR(`layer_name`,'ä')>0;

UPDATE `mart_warehouse_layer`
SET `layer_desc` = CONVERT(BINARY(CONVERT(`layer_desc` USING latin1)) USING utf8mb4)
WHERE INSTR(`layer_desc`,'Ã')>0 OR INSTR(`layer_desc`,'Â')>0 OR INSTR(`layer_desc`,'å')>0 OR INSTR(`layer_desc`,'æ')>0 OR INSTR(`layer_desc`,'ç')>0 OR INSTR(`layer_desc`,'è')>0 OR INSTR(`layer_desc`,'é')>0 OR INSTR(`layer_desc`,'ä')>0;

UPDATE `meta_column`
SET `description` = CONVERT(BINARY(CONVERT(`description` USING latin1)) USING utf8mb4)
WHERE INSTR(`description`,'Ã')>0 OR INSTR(`description`,'Â')>0 OR INSTR(`description`,'å')>0 OR INSTR(`description`,'æ')>0 OR INSTR(`description`,'ç')>0 OR INSTR(`description`,'è')>0 OR INSTR(`description`,'é')>0 OR INSTR(`description`,'ä')>0;

UPDATE `meta_column`
SET `biz_name` = CONVERT(BINARY(CONVERT(`biz_name` USING latin1)) USING utf8mb4)
WHERE INSTR(`biz_name`,'Ã')>0 OR INSTR(`biz_name`,'Â')>0 OR INSTR(`biz_name`,'å')>0 OR INSTR(`biz_name`,'æ')>0 OR INSTR(`biz_name`,'ç')>0 OR INSTR(`biz_name`,'è')>0 OR INSTR(`biz_name`,'é')>0 OR INSTR(`biz_name`,'ä')>0;

UPDATE `meta_datasource`
SET `ds_name` = CONVERT(BINARY(CONVERT(`ds_name` USING latin1)) USING utf8mb4)
WHERE INSTR(`ds_name`,'Ã')>0 OR INSTR(`ds_name`,'Â')>0 OR INSTR(`ds_name`,'å')>0 OR INSTR(`ds_name`,'æ')>0 OR INSTR(`ds_name`,'ç')>0 OR INSTR(`ds_name`,'è')>0 OR INSTR(`ds_name`,'é')>0 OR INSTR(`ds_name`,'ä')>0;

UPDATE `meta_table`
SET `description` = CONVERT(BINARY(CONVERT(`description` USING latin1)) USING utf8mb4)
WHERE INSTR(`description`,'Ã')>0 OR INSTR(`description`,'Â')>0 OR INSTR(`description`,'å')>0 OR INSTR(`description`,'æ')>0 OR INSTR(`description`,'ç')>0 OR INSTR(`description`,'è')>0 OR INSTR(`description`,'é')>0 OR INSTR(`description`,'ä')>0;

UPDATE `sg_project_group`
SET `project_name` = CONVERT(BINARY(CONVERT(`project_name` USING latin1)) USING utf8mb4)
WHERE INSTR(`project_name`,'Ã')>0 OR INSTR(`project_name`,'Â')>0 OR INSTR(`project_name`,'å')>0 OR INSTR(`project_name`,'æ')>0 OR INSTR(`project_name`,'ç')>0 OR INSTR(`project_name`,'è')>0 OR INSTR(`project_name`,'é')>0 OR INSTR(`project_name`,'ä')>0;

UPDATE `sg_project_role`
SET `role_name` = CONVERT(BINARY(CONVERT(`role_name` USING latin1)) USING utf8mb4)
WHERE INSTR(`role_name`,'Ã')>0 OR INSTR(`role_name`,'Â')>0 OR INSTR(`role_name`,'å')>0 OR INSTR(`role_name`,'æ')>0 OR INSTR(`role_name`,'ç')>0 OR INSTR(`role_name`,'è')>0 OR INSTR(`role_name`,'é')>0 OR INSTR(`role_name`,'ä')>0;

UPDATE `sys_row_policy`
SET `policy_name` = CONVERT(BINARY(CONVERT(`policy_name` USING latin1)) USING utf8mb4)
WHERE INSTR(`policy_name`,'Ã')>0 OR INSTR(`policy_name`,'Â')>0 OR INSTR(`policy_name`,'å')>0 OR INSTR(`policy_name`,'æ')>0 OR INSTR(`policy_name`,'ç')>0 OR INSTR(`policy_name`,'è')>0 OR INSTR(`policy_name`,'é')>0 OR INSTR(`policy_name`,'ä')>0;

UPDATE `sys_user`
SET `real_name` = CONVERT(BINARY(CONVERT(`real_name` USING latin1)) USING utf8mb4)
WHERE INSTR(`real_name`,'Ã')>0 OR INSTR(`real_name`,'Â')>0 OR INSTR(`real_name`,'å')>0 OR INSTR(`real_name`,'æ')>0 OR INSTR(`real_name`,'ç')>0 OR INSTR(`real_name`,'è')>0 OR INSTR(`real_name`,'é')>0 OR INSTR(`real_name`,'ä')>0;

UPDATE `visual_board`
SET `board_name` = CONVERT(BINARY(CONVERT(`board_name` USING latin1)) USING utf8mb4)
WHERE INSTR(`board_name`,'Ã')>0 OR INSTR(`board_name`,'Â')>0 OR INSTR(`board_name`,'å')>0 OR INSTR(`board_name`,'æ')>0 OR INSTR(`board_name`,'ç')>0 OR INSTR(`board_name`,'è')>0 OR INSTR(`board_name`,'é')>0 OR INSTR(`board_name`,'ä')>0;

UPDATE `visual_dashboard`
SET `name` = CONVERT(BINARY(CONVERT(`name` USING latin1)) USING utf8mb4)
WHERE INSTR(`name`,'Ã')>0 OR INSTR(`name`,'Â')>0 OR INSTR(`name`,'å')>0 OR INSTR(`name`,'æ')>0 OR INSTR(`name`,'ç')>0 OR INSTR(`name`,'è')>0 OR INSTR(`name`,'é')>0 OR INSTR(`name`,'ä')>0;

UPDATE `visual_dashboard`
SET `description` = CONVERT(BINARY(CONVERT(`description` USING latin1)) USING utf8mb4)
WHERE INSTR(`description`,'Ã')>0 OR INSTR(`description`,'Â')>0 OR INSTR(`description`,'å')>0 OR INSTR(`description`,'æ')>0 OR INSTR(`description`,'ç')>0 OR INSTR(`description`,'è')>0 OR INSTR(`description`,'é')>0 OR INSTR(`description`,'ä')>0;

UPDATE `visual_dashboard_item`
SET `title` = CONVERT(BINARY(CONVERT(`title` USING latin1)) USING utf8mb4)
WHERE INSTR(`title`,'Ã')>0 OR INSTR(`title`,'Â')>0 OR INSTR(`title`,'å')>0 OR INSTR(`title`,'æ')>0 OR INSTR(`title`,'ç')>0 OR INSTR(`title`,'è')>0 OR INSTR(`title`,'é')>0 OR INSTR(`title`,'ä')>0;

UPDATE `visual_dashboard_item`
SET `config` = CONVERT(BINARY(CONVERT(`config` USING latin1)) USING utf8mb4)
WHERE INSTR(`config`,'Ã')>0 OR INSTR(`config`,'Â')>0 OR INSTR(`config`,'å')>0 OR INSTR(`config`,'æ')>0 OR INSTR(`config`,'ç')>0 OR INSTR(`config`,'è')>0 OR INSTR(`config`,'é')>0 OR INSTR(`config`,'ä')>0;

UPDATE `visual_dashboard_template`
SET `template_name` = CONVERT(BINARY(CONVERT(`template_name` USING latin1)) USING utf8mb4)
WHERE INSTR(`template_name`,'Ã')>0 OR INSTR(`template_name`,'Â')>0 OR INSTR(`template_name`,'å')>0 OR INSTR(`template_name`,'æ')>0 OR INSTR(`template_name`,'ç')>0 OR INSTR(`template_name`,'è')>0 OR INSTR(`template_name`,'é')>0 OR INSTR(`template_name`,'ä')>0;

UPDATE `visual_dashboard_template`
SET `description` = CONVERT(BINARY(CONVERT(`description` USING latin1)) USING utf8mb4)
WHERE INSTR(`description`,'Ã')>0 OR INSTR(`description`,'Â')>0 OR INSTR(`description`,'å')>0 OR INSTR(`description`,'æ')>0 OR INSTR(`description`,'ç')>0 OR INSTR(`description`,'è')>0 OR INSTR(`description`,'é')>0 OR INSTR(`description`,'ä')>0;

UPDATE `visual_dashboard_template`
SET `tags` = CONVERT(BINARY(CONVERT(`tags` USING latin1)) USING utf8mb4)
WHERE INSTR(`tags`,'Ã')>0 OR INSTR(`tags`,'Â')>0 OR INSTR(`tags`,'å')>0 OR INSTR(`tags`,'æ')>0 OR INSTR(`tags`,'ç')>0 OR INSTR(`tags`,'è')>0 OR INSTR(`tags`,'é')>0 OR INSTR(`tags`,'ä')>0;
