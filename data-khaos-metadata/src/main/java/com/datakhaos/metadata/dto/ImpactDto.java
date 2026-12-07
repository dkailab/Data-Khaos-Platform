package com.datakhaos.metadata.dto;

import java.time.LocalDateTime;
import java.util.List;

/**
 * 故障影响分析：由一张资产表回查下游表、指标、问数口径与看板。
 */
public record ImpactDto(
        AssetTable asset,
        List<AssetTable> downstreamTables,
        List<MetricRef> metrics,
        List<ChatQueryRef> chatQueries,
        List<DashboardRef> dashboards,
        List<RealtimeJobRef> realtimeJobs,
        String scopeNote) {

    public record MetricRef(String metricCode, String metricName, String modelId, String unit) {
    }

    public record ChatQueryRef(String id, String queryName, String contractPath, String unit) {
    }

    public record DashboardRef(String id, String name, String dashboardId) {
    }

    /** 实时血缘关联：Flink 资产/运行 */
    public record RealtimeJobRef(String assetId, String projectId, String runId, String relationType,
                                 String targetName, String state, String engineJobId,
                                 java.time.LocalDateTime updatedAt) {
    }
}
