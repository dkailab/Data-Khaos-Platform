USE data_khaos;

UPDATE flink_table_lineage SET run_id = '' WHERE run_id IS NULL;

SET @ddl = IF(
    EXISTS (SELECT 1 FROM information_schema.statistics WHERE table_schema = DATABASE()
            AND table_name = 'flink_table_lineage' AND index_name = 'uk_flink_lineage'),
    'ALTER TABLE flink_table_lineage MODIFY run_id VARCHAR(32) NOT NULL DEFAULT '''', DROP INDEX uk_flink_lineage, ADD UNIQUE KEY uk_flink_lineage_snapshot (asset_id, asset_version, run_id, source_name, target_name)',
    'DO 0'
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
