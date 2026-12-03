-- ============================================================
-- 修复历史乱码：UTF-8 被按 latin1 读入后再以 UTF-8 存储（双重编码）
--
-- 现象：中文显示为 "PR2C-è®¢å•†..."、"åœ°åŒº" 这类字符。
-- 成因：早期用 latin1 连接的客户端导入 SQL，或脚本按 latin1 解码后回写。
-- 修复：先还原成原始字节，再按 utf8mb4 解码；WHERE 只命中双重编码值，
--       正常中文不含这些字符，重复执行安全。
--
-- 注意：执行前请备份。混合编码（正常中文+乱码）不在本脚本处理范围。
-- ============================================================

USE data_khaos;
SET NAMES utf8mb4;


UPDATE `dquality_rule` SET `rule_name` = CONVERT(BINARY(CONVERT(`rule_name` USING latin1)) USING utf8mb4)
WHERE `rule_name` REGEXP '[ÃÂåæèéç]';

UPDATE `dquality_task` SET `task_name` = CONVERT(BINARY(CONVERT(`task_name` USING latin1)) USING utf8mb4)
WHERE `task_name` REGEXP '[ÃÂåæèéç]';

UPDATE `mart_dimension` SET `dim_name` = CONVERT(BINARY(CONVERT(`dim_name` USING latin1)) USING utf8mb4)
WHERE `dim_name` REGEXP '[ÃÂåæèéç]';

UPDATE `mart_dimension` SET `description` = CONVERT(BINARY(CONVERT(`description` USING latin1)) USING utf8mb4)
WHERE `description` REGEXP '[ÃÂåæèéç]';

UPDATE `mart_warehouse_layer` SET `layer_name` = CONVERT(BINARY(CONVERT(`layer_name` USING latin1)) USING utf8mb4)
WHERE `layer_name` REGEXP '[ÃÂåæèéç]';

UPDATE `mart_warehouse_layer` SET `layer_desc` = CONVERT(BINARY(CONVERT(`layer_desc` USING latin1)) USING utf8mb4)
WHERE `layer_desc` REGEXP '[ÃÂåæèéç]';

UPDATE `meta_column` SET `description` = CONVERT(BINARY(CONVERT(`description` USING latin1)) USING utf8mb4)
WHERE `description` REGEXP '[ÃÂåæèéç]';

UPDATE `meta_datasource` SET `ds_name` = CONVERT(BINARY(CONVERT(`ds_name` USING latin1)) USING utf8mb4)
WHERE `ds_name` REGEXP '[ÃÂåæèéç]';

UPDATE `meta_table` SET `description` = CONVERT(BINARY(CONVERT(`description` USING latin1)) USING utf8mb4)
WHERE `description` REGEXP '[ÃÂåæèéç]';

UPDATE `module_display_config` SET `module_name` = CONVERT(BINARY(CONVERT(`module_name` USING latin1)) USING utf8mb4)
WHERE `module_name` REGEXP '[ÃÂåæèéç]';

UPDATE `module_display_config` SET `category_name` = CONVERT(BINARY(CONVERT(`category_name` USING latin1)) USING utf8mb4)
WHERE `category_name` REGEXP '[ÃÂåæèéç]';

UPDATE `pipeline_task` SET `task_name` = CONVERT(BINARY(CONVERT(`task_name` USING latin1)) USING utf8mb4)
WHERE `task_name` REGEXP '[ÃÂåæèéç]';

UPDATE `pr1_dst_orders` SET `region` = CONVERT(BINARY(CONVERT(`region` USING latin1)) USING utf8mb4)
WHERE `region` REGEXP '[ÃÂåæèéç]';

UPDATE `pr1_src_orders` SET `region` = CONVERT(BINARY(CONVERT(`region` USING latin1)) USING utf8mb4)
WHERE `region` REGEXP '[ÃÂåæèéç]';

UPDATE `pr2_ads_region_gmv` SET `region` = CONVERT(BINARY(CONVERT(`region` USING latin1)) USING utf8mb4)
WHERE `region` REGEXP '[ÃÂåæèéç]';

UPDATE `pr2_dwd_orders` SET `region` = CONVERT(BINARY(CONVERT(`region` USING latin1)) USING utf8mb4)
WHERE `region` REGEXP '[ÃÂåæèéç]';

UPDATE `pr2_dws_region_daily` SET `region` = CONVERT(BINARY(CONVERT(`region` USING latin1)) USING utf8mb4)
WHERE `region` REGEXP '[ÃÂåæèéç]';

UPDATE `pr2_ods_orders` SET `region` = CONVERT(BINARY(CONVERT(`region` USING latin1)) USING utf8mb4)
WHERE `region` REGEXP '[ÃÂåæèéç]';

UPDATE `pr2_orders_src` SET `region` = CONVERT(BINARY(CONVERT(`region` USING latin1)) USING utf8mb4)
WHERE `region` REGEXP '[ÃÂåæèéç]';

UPDATE `schedule_job` SET `job_name` = CONVERT(BINARY(CONVERT(`job_name` USING latin1)) USING utf8mb4)
WHERE `job_name` REGEXP '[ÃÂåæèéç]';

UPDATE `sg_project_group` SET `project_name` = CONVERT(BINARY(CONVERT(`project_name` USING latin1)) USING utf8mb4)
WHERE `project_name` REGEXP '[ÃÂåæèéç]';

UPDATE `sg_project_role` SET `role_name` = CONVERT(BINARY(CONVERT(`role_name` USING latin1)) USING utf8mb4)
WHERE `role_name` REGEXP '[ÃÂåæèéç]';

UPDATE `sys_column_policy` SET `policy_name` = CONVERT(BINARY(CONVERT(`policy_name` USING latin1)) USING utf8mb4)
WHERE `policy_name` REGEXP '[ÃÂåæèéç]';

UPDATE `sys_row_policy` SET `policy_name` = CONVERT(BINARY(CONVERT(`policy_name` USING latin1)) USING utf8mb4)
WHERE `policy_name` REGEXP '[ÃÂåæèéç]';

UPDATE `sys_row_policy` SET `expression` = CONVERT(BINARY(CONVERT(`expression` USING latin1)) USING utf8mb4)
WHERE `expression` REGEXP '[ÃÂåæèéç]';

UPDATE `sys_user` SET `real_name` = CONVERT(BINARY(CONVERT(`real_name` USING latin1)) USING utf8mb4)
WHERE `real_name` REGEXP '[ÃÂåæèéç]';

UPDATE `visual_board` SET `board_name` = CONVERT(BINARY(CONVERT(`board_name` USING latin1)) USING utf8mb4)
WHERE `board_name` REGEXP '[ÃÂåæèéç]';

UPDATE `workflow_def` SET `name` = CONVERT(BINARY(CONVERT(`name` USING latin1)) USING utf8mb4)
WHERE `name` REGEXP '[ÃÂåæèéç]';

UPDATE `workflow_def` SET `description` = CONVERT(BINARY(CONVERT(`description` USING latin1)) USING utf8mb4)
WHERE `description` REGEXP '[ÃÂåæèéç]';

UPDATE `workflow_node` SET `node_name` = CONVERT(BINARY(CONVERT(`node_name` USING latin1)) USING utf8mb4)
WHERE `node_name` REGEXP '[ÃÂåæèéç]';

UPDATE `workflow_node_run` SET `node_name` = CONVERT(BINARY(CONVERT(`node_name` USING latin1)) USING utf8mb4)
WHERE `node_name` REGEXP '[ÃÂåæèéç]';

UPDATE `workflow_run` SET `wf_name` = CONVERT(BINARY(CONVERT(`wf_name` USING latin1)) USING utf8mb4)
WHERE `wf_name` REGEXP '[ÃÂåæèéç]';

UPDATE `workflow_run` SET `error_message` = CONVERT(BINARY(CONVERT(`error_message` USING latin1)) USING utf8mb4)
WHERE `error_message` REGEXP '[ÃÂåæèéç]';
