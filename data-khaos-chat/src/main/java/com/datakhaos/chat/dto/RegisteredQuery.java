package com.datakhaos.chat.dto;

/**
 * 已登记的可执行只读查询（来自 PaaS 语义集市的问数登记）。
 */
public record RegisteredQuery(
        String id,
        String metricCode,
        String metricName,
        String queryName,
        String contractPath,
        String dimensions,
        String defaultDimension,
        String unit,
        Integer status,
        String description) {

    public boolean enabled() {
        return status != null && status == 1;
    }

    /** 契约路径必须是相对路径，避免被用来打任意地址 */
    public boolean pathSafe() {
        return contractPath != null && contractPath.startsWith("/") && !contractPath.contains("..");
    }
}
