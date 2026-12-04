-- ============================================================
-- BICHAT-02 组合展示：问数模块入口
-- 复用 module_display_config，按产品配置决定是否展示「只读问数」页面
-- 阶段：schema
-- ============================================================

INSERT INTO module_display_config
    (module_key, module_name, category, category_name, icon, path, mandatory, visible, sort_order)
VALUES
    ('svc_chat', '只读问数', 'service', '数据服务', 'ChatDotRound', '/chat/qa', 0, 1, 8)
ON DUPLICATE KEY UPDATE
    module_name = VALUES(module_name),
    category_name = VALUES(category_name),
    icon = VALUES(icon),
    path = VALUES(path),
    visible = VALUES(visible),
    sort_order = VALUES(sort_order);
