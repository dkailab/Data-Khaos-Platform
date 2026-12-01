SET 'pipeline.name' = 'Orders refund details';
SET 'parallelism.default' = '1';
SET 'execution.checkpointing.interval' = '2 s';
SET 'table.dml-sync' = 'false';

CREATE TABLE ods_order_refunds (
  `before` ROW<refund_id BIGINT, order_id BIGINT, amount_cents BIGINT, reason STRING, change_version BIGINT>,
  `after` ROW<refund_id BIGINT, order_id BIGINT, amount_cents BIGINT, reason STRING, change_version BIGINT>,
  op STRING
) WITH (
  'connector' = 'kafka',
  'topic' = 'order-refunds.ods.v1',
  'properties.bootstrap.servers' = 'kafka:9092',
  'properties.group.id' = 'order-refunds-warehouse-v1',
  'properties.isolation.level' = 'read_committed',
  'scan.startup.mode' = 'earliest-offset',
  'format' = 'json'
);

CREATE TABLE dwd_order_refunds (
  refund_id BIGINT,
  order_id BIGINT,
  amount_cents BIGINT,
  reason STRING,
  change_version BIGINT,
  PRIMARY KEY (refund_id) NOT ENFORCED
) WITH (
  'connector' = 'jdbc',
  'url' = 'jdbc:mysql://mysql:3306/orders_serving?allowPublicKeyRetrieval=true&useSSL=false&serverTimezone=UTC',
  'table-name' = 'dwd_order_refunds',
  'username' = 'ads_writer',
  'password' = 'local-orders-ads',
  'sink.buffer-flush.interval' = '1 s'
);

CREATE TEMPORARY VIEW normalized_refunds AS
SELECT COALESCE(`after`.refund_id, `before`.refund_id) AS refund_id,
       COALESCE(`after`.order_id, `before`.order_id) AS order_id,
       COALESCE(`after`.amount_cents, `before`.amount_cents) AS amount_cents,
       COALESCE(`after`.reason, `before`.reason) AS reason,
       COALESCE(`after`.change_version, `before`.change_version) AS change_version,
       CASE WHEN op = 'd' THEN 1 ELSE 0 END AS is_deleted
FROM ods_order_refunds
WHERE op IN ('r', 'c', 'u', 'd');

INSERT INTO dwd_order_refunds
SELECT refund_id, order_id, amount_cents, reason, change_version
FROM (
  SELECT *, ROW_NUMBER() OVER (
    PARTITION BY refund_id ORDER BY change_version DESC, is_deleted DESC
  ) AS rn
  FROM normalized_refunds
)
WHERE rn = 1 AND is_deleted = 0;
