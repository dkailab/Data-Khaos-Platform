package com.datakhaos.metadata.service;

import com.datakhaos.common.exception.BusinessException;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.metadata.dto.AssetTable;
import com.datakhaos.metadata.dto.ImpactDto;
import com.datakhaos.metadata.entity.MetaTableLineage;
import lombok.RequiredArgsConstructor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

import java.time.LocalDateTime;
import java.util.List;

/**
 * 影响分析：由资产（表）回查下游表、指标、问数口径与看板。
 *
 * <p>只读聚合，不做权限放宽：先经数据地图可见性校验取到资产，再沿血缘、指标定义、
 * 问数登记和 BI 组件引用做关联；跨库边界（BI 独立 schema）时对应分块为空并说明。</p>
 */
@Service
@RequiredArgsConstructor
public class ImpactService {

    private final AssetCatalogService assets;
    private final MetadataService metadata;
    private final JdbcTemplate jdbc;

    public ImpactDto impact(String assetId) {
        if (assetId == null || assetId.isBlank()) {
            throw new BusinessException(ResultCode.VALIDATE_FAILED);
        }
        AssetCatalogService.Detail detail = assets.detail(assetId);
        AssetTable asset = detail.table();

        List<MetaTableLineage> edges = metadata.lineage(assetId);
        List<String> downstreamIds = edges.stream()
                .filter(edge -> assetId.equals(edge.getSourceTableId()))
                .map(MetaTableLineage::getTargetTableId)
                .distinct().toList();
        List<AssetTable> downstream = downstreamIds.isEmpty() ? List.of()
                : listTables(downstreamIds);

        List<ImpactDto.MetricRef> metrics = metrics(asset);
        List<ImpactDto.ChatQueryRef> chatQueries = chatQueries(metrics);
        List<ImpactDto.DashboardRef> dashboards = dashboards(asset);
        List<ImpactDto.RealtimeJobRef> realtimeJobs = realtimeJobs(asset);

        return new ImpactDto(asset, downstream, metrics, chatQueries, dashboards, realtimeJobs,
                dashboards.isEmpty() && tableExists("visual_dashboard_item")
                        ? "当前库存在 BI 组件表但未匹配到该数据源" : "组合部署含 BI 组件与实时血缘；独立库需另行聚合");
    }

    private List<AssetTable> listTables(List<String> ids) {
        return jdbc.query(
                "SELECT t.id, t.database_id AS datasourceId, d.database_name AS databaseName, "
                        + "t.table_name AS tableName, t.table_type AS tableType, t.description, t.sync_time AS syncTime "
                        + "FROM meta_table t LEFT JOIN meta_database d ON d.id = t.database_id "
                        + "WHERE t.id IN (" + placeholders(ids.size()) + ")",
                (rs, i) -> {
                    AssetTable row = new AssetTable();
                    row.setId(rs.getString("id"));
                    row.setDatasourceId(rs.getString("datasourceId"));
                    row.setDatabaseName(rs.getString("databaseName"));
                    row.setTableName(rs.getString("tableName"));
                    row.setTableType(rs.getString("tableType"));
                    row.setDescription(rs.getString("description"));
                    row.setSyncTime(rs.getObject("syncTime", java.time.LocalDateTime.class));
                    return row;
                }, ids.toArray());
    }

    private List<ImpactDto.MetricRef> metrics(AssetTable asset) {
        return jdbc.query(
                "SELECT metric_code, metric_name, model_id, unit FROM mart_metric "
                        + "WHERE expression LIKE CONCAT('%', ?, '%') "
                        + "OR model_id IN (SELECT id FROM mart_model WHERE fact_table = ? OR datasource_id = ?)",
                (rs, i) -> new ImpactDto.MetricRef(rs.getString("metric_code"), rs.getString("metric_name"),
                        rs.getString("model_id"), rs.getString("unit")),
                asset.getTableName(), asset.getTableName(), asset.getDatasourceId());
    }

    private List<ImpactDto.ChatQueryRef> chatQueries(List<ImpactDto.MetricRef> metrics) {
        if (metrics.isEmpty()) {
            return List.of();
        }
        StringBuilder sql = new StringBuilder("SELECT id, query_name, contract_path, unit FROM mart_chat_query WHERE metric_code IN (");
        sql.append(placeholders(metrics.size())).append(")");
        return jdbc.query(sql.toString(),
                (rs, i) -> new ImpactDto.ChatQueryRef(rs.getString("id"), rs.getString("query_name"),
                        rs.getString("contract_path"), rs.getString("unit")),
                metrics.stream().map(ImpactDto.MetricRef::metricCode).toArray());
    }

    private List<ImpactDto.DashboardRef> dashboards(AssetTable asset) {
        if (!tableExists("visual_dashboard_item") || asset.getDatasourceId() == null) {
            return List.of();
        }
        return jdbc.query(
                "SELECT DISTINCT d.id, d.name, i.dashboard_id AS dashboardId "
                        + "FROM visual_dashboard_item i JOIN visual_dashboard d ON d.id = i.dashboard_id "
                        + "WHERE i.datasource_id = ? ORDER BY d.id LIMIT 50",
                (rs, i) -> new ImpactDto.DashboardRef(rs.getString("id"), rs.getString("name"),
                        rs.getString("dashboardId")),
                asset.getDatasourceId());
    }

    /** 实时血缘：写入该表的 Flink 资产及其最近运行（依赖 RT-02 的运行关联）。 */
    private List<ImpactDto.RealtimeJobRef> realtimeJobs(AssetTable asset) {
        if (!tableExists("flink_table_lineage") || !tableExists("flink_deployment")) {
            return List.of();
        }
        return jdbc.query(
                "SELECT l.asset_id AS assetId, l.project_id AS projectId, l.run_id AS runId, "
                        + "l.relation_type AS relationType, l.target_name AS targetName, "
                        + "d.state AS state, d.engine_job_id AS engineJobId, d.update_time AS updatedAt "
                        + "FROM flink_table_lineage l LEFT JOIN flink_deployment d ON d.id = l.run_id "
                        + "WHERE l.target_asset_id = ? OR l.source_asset_id = ? "
                        + "ORDER BY l.create_time DESC LIMIT 20",
                (rs, i) -> new ImpactDto.RealtimeJobRef(rs.getString("assetId"), rs.getString("projectId"),
                        rs.getString("runId"), rs.getString("relationType"), rs.getString("targetName"),
                        rs.getString("state"), rs.getString("engineJobId"),
                        rs.getObject("updatedAt", LocalDateTime.class)),
                asset.getId(), asset.getId());
    }

    private boolean tableExists(String name) {
        Integer count = jdbc.queryForObject(
                "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE() AND table_name = ?",
                Integer.class, name);
        return count != null && count > 0;
    }

    private static String placeholders(int n) {
        return String.join(",", java.util.Collections.nCopies(Math.max(n, 1), "?"));
    }
}
