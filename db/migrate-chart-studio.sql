-- ============================================================
-- 图表工作台（指标维度市场）入口
-- 阶段：schema
-- ============================================================

INSERT INTO module_display_config
    (module_key, module_name, category, category_name, icon, path, mandatory, visible, sort_order)
VALUES
    ('svc_chart_studio', '图表工作台', 'service', '数据服务', 'DataAnalysis', '/visual/chart-studio', 0, 1, 9)
ON DUPLICATE KEY UPDATE
    module_name = VALUES(module_name), category_name = VALUES(category_name),
    icon = VALUES(icon), path = VALUES(path), visible = VALUES(visible), sort_order = VALUES(sort_order);
