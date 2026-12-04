-- ============================================================
-- BI 独立 schema 迁移（data_khaos_bi）
--
-- 用途：
--   1. 为 BI 版（visual 服务独立部署）提供自有的管理库，与 PaaS 库 data_khaos 解耦；
--   2. 补齐项目关联 ID（project_id），供后续按项目隔离看板/数据集；
--   3. 只做 DDL，不搬数据：数据搬迁走 scripts/bi-cutover.sh（含备份与写入边界）。
--
-- 幂等：全部 CREATE TABLE IF NOT EXISTS + 存储过程补列，可重复执行。
-- 阶段：bi（仅 BI 发行执行；PaaS 默认 apply 不会跑到本阶段）
-- ============================================================

CREATE DATABASE IF NOT EXISTS data_khaos_bi
  DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
-- 存储过程里的 DATABASE() 依赖默认库；独立执行本文件时先切到 BI 库
USE data_khaos_bi;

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

-- ==================== 1. 仪表板 / 组件 / 版本 ====================
CREATE TABLE IF NOT EXISTS visual_dashboard (
    id               VARCHAR(32) PRIMARY KEY COMMENT '主键ID',
    name             VARCHAR(200) NOT NULL COMMENT '仪表板名称',
    description      VARCHAR(500) COMMENT '描述',
    layout           TEXT COMMENT '布局配置(JSON)',
    refresh_interval INT DEFAULT 60 COMMENT '刷新间隔(秒)',
    status           TINYINT DEFAULT 1 COMMENT '状态 0:停用 1:草稿 2:已上线',
    create_by        VARCHAR(32) COMMENT '创建人',
    create_time      DATETIME DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    update_time      DATETIME DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
    version          INT DEFAULT 0 COMMENT '当前版本号',
    canvas_width     INT DEFAULT 1920 COMMENT '画布宽度(像素)',
    canvas_height    INT DEFAULT 1080 COMMENT '画布高度(像素)',
    canvas_bg        VARCHAR(50) DEFAULT '#f5f7fa' COMMENT '画布背景色',
    grid_enabled     TINYINT DEFAULT 1 COMMENT '显示网格',
    grid_size        INT DEFAULT 20 COMMENT '网格大小(px)',
    ruler_enabled    TINYINT DEFAULT 0 COMMENT '显示标尺'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='仪表板表';

-- 项目关联：BI-03 起看板归属项目；存量行为空，由管理端补录或按默认项目回写
CALL dk_add_col('visual_dashboard','project_id','`project_id` VARCHAR(32) COMMENT ''所属项目ID''');
CALL dk_add_idx('visual_dashboard','idx_dashboard_project','project_id');

CREATE TABLE IF NOT EXISTS visual_dashboard_version (
    id               VARCHAR(32) PRIMARY KEY COMMENT '主键ID',
    dashboard_id     VARCHAR(32) NOT NULL COMMENT '仪表板ID',
    version          INT DEFAULT 1 COMMENT '版本号',
    name             VARCHAR(200) COMMENT '仪表板名称快照',
    description      VARCHAR(500) COMMENT '描述快照',
    layout           TEXT COMMENT '布局快照(JSON)',
    refresh_interval INT DEFAULT 60 COMMENT '刷新间隔快照',
    items_json       LONGTEXT COMMENT '组件快照(JSON数组)',
    boards_json      LONGTEXT COMMENT '分析板快照(JSON数组)',
    pages_json       LONGTEXT COMMENT '页面快照(JSON数组)',
    remark           VARCHAR(500) COMMENT '发布说明',
    create_by        VARCHAR(32) COMMENT '发布人',
    create_time      DATETIME DEFAULT CURRENT_TIMESTAMP COMMENT '发布时间',
    INDEX idx_dv_dashboard (dashboard_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='仪表板版本快照表';

CREATE TABLE IF NOT EXISTS visual_dashboard_item (
    id            VARCHAR(32) PRIMARY KEY COMMENT '主键ID',
    dashboard_id  VARCHAR(32) NOT NULL COMMENT '仪表板ID',
    board_id      VARCHAR(32) COMMENT '分析板ID',
    title         VARCHAR(200) COMMENT '组件标题',
    chart_type    VARCHAR(50) DEFAULT 'TABLE' COMMENT '图表类型',
    datasource_id VARCHAR(32) COMMENT '数据源ID',
    query_sql     TEXT COMMENT '查询SQL',
    drill_sql     TEXT COMMENT '下钻明细SQL(可选)',
    config        TEXT COMMENT '组件配置(JSON)',
    pos_x         INT DEFAULT 0,
    pos_y         INT DEFAULT 0,
    width         INT DEFAULT 4,
    height        INT DEFAULT 4,
    create_time   DATETIME DEFAULT CURRENT_TIMESTAMP,
    update_time   DATETIME DEFAULT CURRENT_TIMESTAMP,
    data_config   TEXT COMMENT '数据配置(JSON): 数据集+维度+指标+过滤',
    style_config  TEXT COMMENT '样式配置(JSON)',
    z_index       INT DEFAULT 1 COMMENT '层级',
    bg_color      VARCHAR(50) COMMENT '背景色',
    border_radius INT DEFAULT 6,
    border_width  INT DEFAULT 1,
    border_color  VARCHAR(50),
    locked        TINYINT DEFAULT 0,
    visible       TINYINT DEFAULT 1,
    page_id       VARCHAR(32) COMMENT '所属页面ID(多页面模式)',
    INDEX idx_item_board (board_id),
    INDEX idx_item_dashboard (dashboard_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='仪表板组件表';

-- ==================== 2. 分析板（两套并存，保持与 PaaS 侧一致） ====================
CREATE TABLE IF NOT EXISTS visual_board (
    id               VARCHAR(32) PRIMARY KEY COMMENT '主键ID',
    dashboard_id     VARCHAR(32) NOT NULL COMMENT '仪表板ID',
    board_name       VARCHAR(200) NOT NULL COMMENT '分析板标题',
    subtitle         VARCHAR(500) COMMENT '副标题',
    icon             VARCHAR(100) COMMENT '图标',
    board_type       VARCHAR(50) DEFAULT 'ANALYSIS' COMMENT '类型 ANALYSIS/CUSTOM',
    layout           TEXT COMMENT '板块样式与布局配置(JSON)',
    filters          TEXT COMMENT '分析板独立筛选配置(JSON)',
    link_global      TINYINT DEFAULT 1 COMMENT '是否联动全局筛选',
    refresh_interval INT DEFAULT 60 COMMENT '自动刷新周期(秒)',
    collapse         TINYINT DEFAULT 0,
    locked           TINYINT DEFAULT 0,
    sort_order       INT DEFAULT 0,
    status           TINYINT DEFAULT 1,
    create_time      DATETIME DEFAULT CURRENT_TIMESTAMP,
    update_time      DATETIME DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_board_dashboard (dashboard_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='分析板表（仪表板内嵌套子业务模块）';

CREATE TABLE IF NOT EXISTS visual_dashboard_board (
    id            VARCHAR(32) PRIMARY KEY,
    dashboard_id  VARCHAR(32) NOT NULL COMMENT '所属仪表板',
    name          VARCHAR(200) NOT NULL COMMENT '分析板名称',
    icon          VARCHAR(50) COMMENT '图标',
    layout_mode   VARCHAR(20) DEFAULT 'CANVAS' COMMENT 'CANVAS / GRID',
    canvas_width  INT DEFAULT 1920,
    canvas_height INT DEFAULT 1080,
    canvas_bg     VARCHAR(50) DEFAULT '#f5f7fa',
    grid_config   VARCHAR(500) COMMENT '网格配置(JSON)',
    filters       TEXT COMMENT '分析板级筛选器(JSON)',
    sort_order    INT DEFAULT 0,
    status        TINYINT DEFAULT 1,
    create_time   DATETIME DEFAULT CURRENT_TIMESTAMP,
    update_time   DATETIME DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_dashboard_dashboard (dashboard_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='仪表板分析板表（多Tab）';

-- ==================== 3. 数据集 / 模板 / 联动 ====================
CREATE TABLE IF NOT EXISTS visual_dataset (
    id              VARCHAR(32) PRIMARY KEY,
    name            VARCHAR(200) NOT NULL COMMENT '数据集名称',
    code            VARCHAR(100) COMMENT '数据集编码',
    description     VARCHAR(500) COMMENT '描述',
    dataset_type    VARCHAR(20) NOT NULL COMMENT 'SQL / MODEL',
    datasource_id   VARCHAR(32) COMMENT 'SQL模式-数据源ID',
    query_sql       TEXT COMMENT 'SQL模式-查询SQL',
    model_id        VARCHAR(32) COMMENT 'MODEL模式-模型ID',
    fields_json     TEXT COMMENT '字段定义(JSON数组)',
    variables_json  TEXT COMMENT '变量定义(JSON数组)',
    refresh_interval INT DEFAULT 0 COMMENT '刷新间隔(秒)',
    owner_id        VARCHAR(32) COMMENT '所有者ID',
    org_id          VARCHAR(32) COMMENT '组织ID',
    visibility      VARCHAR(20) DEFAULT 'PRIVATE' COMMENT 'PRIVATE/ORG/PUBLIC',
    status          VARCHAR(20) DEFAULT 'DRAFT' COMMENT 'DRAFT/PUBLISHED/OFFLINE',
    version         INT DEFAULT 1 COMMENT '版本号',
    deleted         TINYINT DEFAULT 0,
    create_time     DATETIME DEFAULT CURRENT_TIMESTAMP,
    update_time     DATETIME DEFAULT CURRENT_TIMESTAMP,
    create_by       VARCHAR(32),
    update_by       VARCHAR(32),
    canvas_width    INT DEFAULT 1920,
    canvas_height   INT DEFAULT 1080,
    canvas_bg        VARCHAR(50) DEFAULT '#f5f7fa',
    INDEX idx_dataset_org (org_id),
    INDEX idx_dataset_status (status),
    INDEX idx_dataset_type (dataset_type)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='数据集定义表';

CALL dk_add_col('visual_dataset','project_id','`project_id` VARCHAR(32) COMMENT ''所属项目ID''');
CALL dk_add_idx('visual_dataset','idx_dataset_project','project_id');

CREATE TABLE IF NOT EXISTS visual_item_linkage (
    id              VARCHAR(32) PRIMARY KEY,
    dashboard_id    VARCHAR(32) NOT NULL COMMENT '仪表板ID',
    source_item_id  VARCHAR(32) NOT NULL COMMENT '源组件ID',
    target_item_id  VARCHAR(32) NOT NULL COMMENT '目标组件ID',
    link_type       VARCHAR(50) DEFAULT 'FILTER' COMMENT 'FILTER/HIGHLIGHT/DRILL',
    link_config     TEXT COMMENT '联动配置(JSON)',
    status          TINYINT DEFAULT 1,
    create_time     DATETIME DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_linkage_dashboard (dashboard_id),
    INDEX idx_linkage_source (source_item_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='组件联动配置表';

CREATE TABLE IF NOT EXISTS visual_dashboard_template (
    id              VARCHAR(32) PRIMARY KEY,
    template_name   VARCHAR(200) NOT NULL COMMENT '模板名称',
    template_code   VARCHAR(100) NOT NULL UNIQUE COMMENT '模板编码',
    category        VARCHAR(50) DEFAULT 'COMMON' COMMENT '分类',
    thumbnail       VARCHAR(500) COMMENT '缩略图URL',
    description     VARCHAR(500) COMMENT '描述',
    canvas_width    INT DEFAULT 1920,
    canvas_height   INT DEFAULT 1080,
    canvas_config   TEXT COMMENT '画布配置(JSON)',
    items_json      LONGTEXT COMMENT '组件配置快照(JSON)',
    boards_json     LONGTEXT COMMENT '分析板配置快照(JSON)',
    tags            VARCHAR(300) COMMENT '标签',
    usage_count     INT DEFAULT 0 COMMENT '使用次数',
    status          TINYINT DEFAULT 1,
    create_by       VARCHAR(32),
    create_time     DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='仪表板模板表';

-- ==================== 4. 即席查询 ====================
CREATE TABLE IF NOT EXISTS visual_adhoc_query (
    id            VARCHAR(32) PRIMARY KEY,
    name          VARCHAR(200) NOT NULL,
    datasource_id VARCHAR(32),
    sql_text      TEXT COMMENT '查询SQL（支持 ${param} 占位符）',
    params_json   TEXT COMMENT '默认参数(JSON)',
    folder        VARCHAR(100) COMMENT '分组/文件夹',
    create_by     VARCHAR(32) COMMENT '创建人',
    create_time   DATETIME DEFAULT CURRENT_TIMESTAMP,
    update_time   DATETIME DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_ahq_user (create_by)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='即席查询收藏表';

CREATE TABLE IF NOT EXISTS visual_adhoc_history (
    id            VARCHAR(32) PRIMARY KEY,
    adhoc_id      VARCHAR(32) COMMENT '关联收藏查询ID',
    user_id       VARCHAR(32) COMMENT '执行用户ID',
    datasource_id VARCHAR(32) COMMENT '数据源ID',
    sql_text      TEXT COMMENT '实际执行SQL',
    status        TINYINT DEFAULT 1 COMMENT '1:成功 0:失败',
    cost_ms       BIGINT DEFAULT 0,
    row_count     INT DEFAULT 0,
    error_message VARCHAR(1000),
    create_time   DATETIME DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_ahh_user (user_id),
    INDEX idx_ahh_adhoc (adhoc_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='即席查询执行历史表';

-- ==================== 5. 用户画像（visual 服务运行时依赖，随 BI 版一起迁移） ====================
CREATE TABLE IF NOT EXISTS portrait_tag_category (
    id          VARCHAR(32) PRIMARY KEY COMMENT '主键ID',
    name        VARCHAR(100) NOT NULL COMMENT '分类名称',
    code        VARCHAR(100) COMMENT '分类编码',
    sort_order  INT DEFAULT 0,
    status      TINYINT DEFAULT 1,
    deleted     TINYINT DEFAULT 0,
    create_time DATETIME DEFAULT CURRENT_TIMESTAMP,
    update_time DATETIME DEFAULT CURRENT_TIMESTAMP,
    create_by   VARCHAR(64),
    update_by   VARCHAR(64),
    UNIQUE KEY uk_code (code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户画像标签分类表';

CREATE TABLE IF NOT EXISTS portrait_tag (
    id           VARCHAR(32) PRIMARY KEY COMMENT '主键ID',
    category_id  VARCHAR(32) NOT NULL COMMENT '所属分类ID',
    name         VARCHAR(100) NOT NULL COMMENT '标签名称',
    code         VARCHAR(100) COMMENT '标签编码',
    tag_type     VARCHAR(20) DEFAULT 'STR' COMMENT 'BOOL/NUMBER/STR/ENUM',
    unit         VARCHAR(20) COMMENT '单位(数值类型)',
    enum_options TEXT COMMENT '枚举可选值(JSON数组)',
    description  VARCHAR(500),
    status       TINYINT DEFAULT 1,
    deleted      TINYINT DEFAULT 0,
    create_time  DATETIME DEFAULT CURRENT_TIMESTAMP,
    update_time  DATETIME DEFAULT CURRENT_TIMESTAMP,
    create_by    VARCHAR(64),
    update_by    VARCHAR(64),
    UNIQUE KEY uk_tag_code (category_id, code),
    INDEX idx_category (category_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户画像标签定义表';

CREATE TABLE IF NOT EXISTS portrait_user_tag (
    id          VARCHAR(32) PRIMARY KEY COMMENT '主键ID',
    user_key    VARCHAR(100) NOT NULL COMMENT '用户唯一标识(业务用户ID)',
    user_name   VARCHAR(100) COMMENT '用户名称(冗余展示)',
    tag_id      VARCHAR(32) NOT NULL COMMENT '标签ID',
    tag_value   VARCHAR(200) COMMENT '标签值',
    tag_time    DATETIME DEFAULT CURRENT_TIMESTAMP,
    create_time DATETIME DEFAULT CURRENT_TIMESTAMP,
    update_time DATETIME DEFAULT CURRENT_TIMESTAMP,
    create_by   VARCHAR(64),
    UNIQUE KEY uk_user_tag (user_key, tag_id),
    INDEX idx_tag (tag_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户画像标签值表';

DROP PROCEDURE IF EXISTS dk_add_col;
DROP PROCEDURE IF EXISTS dk_add_idx;
