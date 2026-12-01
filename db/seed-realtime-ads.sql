-- ============================================================
-- PR D · 实时 ADS 契约验证种子
--
-- 用途：在没有 Flink/Kafka 实验环境时，用它复现实时契约所需的表形态与数据，
--       让「观测时间 + 时效状态 + 业务日推进信号 + 批侧对账」可以在真实服务上验证。
-- 前置：migrate-warehouse-api-realtime.sql 已执行。
--
-- 与 examples/realtime-orders 的关系：字段与语义完全一致，
--       作业侧写入的是 ads_region_day / _progress / _events，这里落在 rt_ 前缀表上，
--       避免与实验环境的库表互相覆盖。
--
-- 可重复执行：按业务日先清后插；资产按主键 upsert。
--
-- 双时钟来源：结果行的 observed_at 是「数据观测时刻」（事件时钟，数据新不新）；
-- 推进表的 advanced_at 是「作业处理时刻」（处理时钟，链路堵没堵）。两者独立暴露，勿合并。
-- 静默窗口：API 版本可配置 quiet_seconds>0，作业刚推进不足该窗口时，结果判为 IN_PROGRESS。
-- ============================================================

USE data_khaos;

-- 结果表：gmv 以分存储，observed_at 由作业按契约时区（Asia/Shanghai）落库
CREATE TABLE IF NOT EXISTS rt_ads_region_day (
    biz_date DATE NOT NULL,
    region VARCHAR(32) NOT NULL,
    paid_order_count BIGINT NOT NULL,
    gmv_cents DECIMAL(38,0) NOT NULL,
    observed_at DATETIME(3) NOT NULL,
    PRIMARY KEY (biz_date, region)
) ENGINE=InnoDB;

-- 作业推进信号：按业务日记录已消费事件，独立于「是否成交」
CREATE TABLE IF NOT EXISTS rt_ads_region_day_events (
    biz_date DATE NOT NULL PRIMARY KEY,
    advanced_at DATETIME(3) NOT NULL,
    event_count BIGINT NOT NULL,
    max_event_time DATETIME(3)
) ENGINE=InnoDB;

-- 对账基线：批 ADS，结构与实时一致，各自带观测时间
CREATE TABLE IF NOT EXISTS rt_ads_region_day_batch LIKE rt_ads_region_day;

DELETE FROM rt_ads_region_day WHERE biz_date = '2026-11-17';
DELETE FROM rt_ads_region_day_events WHERE biz_date = '2026-11-17';
DELETE FROM rt_ads_region_day_batch WHERE biz_date = '2026-11-17';

-- 观测时间取当下，使实时契约返回 FRESH；UTC 加 8 小时得到契约时区墙钟
SET @observed = DATE_ADD(UTC_TIMESTAMP(), INTERVAL 8 HOUR);

INSERT INTO rt_ads_region_day VALUES
    ('2026-11-17', 'east', 2, 10000, @observed),
    ('2026-11-17', 'west', 1, 12500, @observed);

-- 3 条已支付订单事件：east 2 笔 100.00，west 1 笔 125.00
INSERT INTO rt_ads_region_day_events VALUES
    ('2026-11-17', @observed, 3, '2026-11-17 00:02:02');

-- 批侧与实时一致，用于验证 matched=true
INSERT INTO rt_ads_region_day_batch VALUES
    ('2026-11-17', 'east', 2, 10000, @observed),
    ('2026-11-17', 'west', 1, 12500, @observed);

-- 资产登记：实时契约通过 metadata 资产解析目标库表
INSERT IGNORE INTO meta_database (id, datasource_id, database_name, description, sync_time, create_time)
VALUES ('md_pr2_dw', 'ds_dw', 'data_khaos', '数仓库（实时与批 ADS）', NULL, NOW());

INSERT INTO meta_table (id, database_id, table_name, table_type, description, row_count, table_size,
                        sync_time, create_time, update_time)
VALUES ('mt_rt_ads_region_day', 'md_pr2_dw', 'rt_ads_region_day', 'TABLE',
        '实时 ADS 地区成交额（PR D 契约验证）', 2, 0, NULL, NOW(), NOW()),
       ('mt_rt_ads_region_day_batch', 'md_pr2_dw', 'rt_ads_region_day_batch', 'TABLE',
        '批 ADS 地区成交额（PR D 对账基线）', 2, 0, NULL, NOW(), NOW())
ON DUPLICATE KEY UPDATE table_name = VALUES(table_name), database_id = VALUES(database_id),
                        description = VALUES(description), update_time = NOW();

-- API-02 uses different column names, amounts already in yuan and a separate progress table.
CREATE TABLE IF NOT EXISTS rt_ads_city_sales (
    sale_day DATE NOT NULL,
    city_name VARCHAR(32) NOT NULL,
    turnover_yuan DECIMAL(18,2) NOT NULL,
    settled_orders BIGINT NOT NULL,
    seen_ts DATETIME(3) NOT NULL,
    PRIMARY KEY (sale_day, city_name)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS rt_ads_city_sales_batch LIKE rt_ads_city_sales;

CREATE TABLE IF NOT EXISTS rt_city_sales_progress (
    source_day DATE NOT NULL PRIMARY KEY,
    processed_ts DATETIME(3) NOT NULL,
    event_total BIGINT NOT NULL,
    last_event_ts DATETIME(3) NOT NULL
) ENGINE=InnoDB;

START TRANSACTION;
DELETE FROM rt_ads_city_sales WHERE sale_day BETWEEN '2026-11-17' AND '2026-11-20';
DELETE FROM rt_ads_city_sales_batch WHERE sale_day BETWEEN '2026-11-17' AND '2026-11-20';
DELETE FROM rt_city_sales_progress WHERE source_day BETWEEN '2026-11-17' AND '2026-11-20';

-- zeta has the newest observation and sorts beyond LIMIT 2 when maxRows is 1.
INSERT INTO rt_ads_city_sales VALUES
    ('2026-11-17', 'alpha', 100.00, 2, @observed - INTERVAL 2 DAY),
    ('2026-11-17', 'bravo', 45.25, 1, @observed - INTERVAL 1 DAY),
    ('2026-11-17', 'zeta', 230.50, 3, @observed - INTERVAL 60 SECOND),
    ('2026-11-20', 'alpha', 25.00, 1, @observed);

INSERT INTO rt_ads_city_sales_batch VALUES
    ('2026-11-17', 'alpha', 100.00, 2, @observed - INTERVAL 3 DAY),
    ('2026-11-17', 'bravo', 45.25, 1, @observed - INTERVAL 3 DAY),
    ('2026-11-17', 'zeta', 220.50, 3, @observed - INTERVAL 2 DAY);

-- 17: produced. 18: processed without sales. 19: no progress. 20: inside the quiet window.
INSERT INTO rt_city_sales_progress VALUES
    ('2026-11-17', @observed - INTERVAL 1 HOUR, 6, '2026-11-17 10:00:00.123'),
    ('2026-11-18', @observed - INTERVAL 1 HOUR, 4, '2026-11-18 10:00:00'),
    ('2026-11-20', @observed, 1, '2026-11-20 10:00:00');
COMMIT;

INSERT INTO meta_table (id, database_id, table_name, table_type, description, row_count, table_size,
                        sync_time, create_time, update_time)
VALUES ('mt_rt_city_sales', 'md_pr2_dw', 'rt_ads_city_sales', 'TABLE',
        '实时城市销售额（API-02 自定义列映射）', 4, 0, NULL, NOW(), NOW()),
       ('mt_rt_city_sales_batch', 'md_pr2_dw', 'rt_ads_city_sales_batch', 'TABLE',
        '批城市销售额（API-02 对账基线）', 3, 0, NULL, NOW(), NOW())
ON DUPLICATE KEY UPDATE table_name = VALUES(table_name), database_id = VALUES(database_id),
                        description = VALUES(description), update_time = NOW();
