package com.datakhaos.workflow.mapper;

import com.datakhaos.workflow.api.model.FlinkAlertEvent.Type;
import com.datakhaos.workflow.flink.FlinkOperationsView.NotificationStatus;
import com.datakhaos.workflow.flink.FlinkOperationsView.OpenAlert;
import com.datakhaos.workflow.flink.FlinkOperationsView.Reading;
import com.datakhaos.workflow.flink.FlinkOperationsView.RunCounts;
import lombok.RequiredArgsConstructor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.List;

@Repository
@RequiredArgsConstructor
public class FlinkOperationsRepository {
    private static final long SAMPLE_WINDOW_SECONDS = 120;
    private static final RowMapper<Reading> READING =
            (rs, row) -> new Reading(rs.getObject("metric_value", Long.class), rs.getLong("reporting_runs"));

    private final JdbcTemplate jdbc;

    public RunCounts runCounts(String project, Instant observedAt) {
        var observed = LocalDateTime.ofInstant(observedAt, ZoneId.systemDefault());
        return jdbc.queryForObject("""
                SELECT COUNT(CASE WHEN active_asset_id IS NOT NULL THEN 1 END) AS active_count,
                       COUNT(CASE WHEN active_asset_id IS NOT NULL AND engine_state = 'RUNNING' THEN 1 END) AS running_count,
                       COUNT(CASE WHEN active_asset_id IS NOT NULL AND state IN ('PREPARING', 'SUBMITTING') THEN 1 END) AS submitting_count,
                       COUNT(CASE WHEN active_asset_id IS NOT NULL AND state = 'RECONCILING' THEN 1 END) AS reconciling_count,
                       COUNT(CASE WHEN state = 'FAILED' AND update_time BETWEEN ? AND ? THEN 1 END) AS failed_count
                FROM flink_deployment
                WHERE project_id = ?
                """, (rs, row) -> new RunCounts(rs.getLong("active_count"), rs.getLong("running_count"),
                rs.getLong("submitting_count"), rs.getLong("reconciling_count"), rs.getLong("failed_count")),
                observed.minusHours(24), observed, project);
    }

    public Reading kafkaLag(String project, Instant observedAt) {
        return jdbc.queryForObject("""
                SELECT MAX(w.last_lag) AS metric_value, COUNT(*) AS reporting_runs
                FROM flink_deployment r
                JOIN flink_kafka_watch w ON w.run_id = r.id
                WHERE r.project_id = ? AND r.active_asset_id IS NOT NULL AND w.enabled = TRUE
                  AND w.sampled_at_ms BETWEEN ? AND ? AND w.last_lag IS NOT NULL
                """, READING, project, observedAt.minusSeconds(SAMPLE_WINDOW_SECONDS).toEpochMilli(), observedAt.toEpochMilli());
    }

    public Reading watermarkLag(String project, Instant observedAt) {
        return jdbc.queryForObject("""
                SELECT MAX(CASE WHEN p.sampled_at_ms >= p.watermark_ms THEN p.sampled_at_ms - p.watermark_ms ELSE 0 END) AS metric_value,
                       COUNT(*) AS reporting_runs
                FROM flink_deployment r
                JOIN flink_event_time_watch w ON w.run_id = r.id
                JOIN flink_event_time_point p ON p.run_id = w.run_id
                    AND p.vertex_id = w.vertex_id AND p.sampled_at_ms = w.sampled_at_ms
                WHERE r.project_id = ? AND r.active_asset_id IS NOT NULL AND w.enabled = TRUE
                  AND w.sampled_at_ms BETWEEN ? AND ? AND w.baseline_json IS NOT NULL AND p.watermark_ms IS NOT NULL
                """, READING, project, observedAt.minusSeconds(SAMPLE_WINDOW_SECONDS).toEpochMilli(), observedAt.toEpochMilli());
    }

    public List<OpenAlert> openAlerts(String project, Type type, boolean notificationsConfigured, int limit) {
        String table = switch (type) {
            case OPEN -> "flink_checkpoint_alert";
            case PRESSURE_OPEN -> "flink_pressure_alert";
            case KAFKA_OPEN -> "flink_kafka_alert";
            case WMARK_OPEN -> "flink_event_time_alert";
            default -> throw new IllegalArgumentException("Expected an opening alert type");
        };
        String notificationStatus = notificationsConfigured
                ? "CASE WHEN n.id IS NULL THEN 'NO_RECORD' WHEN n.delivered_at IS NULL THEN 'PENDING' ELSE 'DELIVERED' END"
                : "'NOT_CONFIGURED'";
        String outboxJoin = notificationsConfigured ? """
                LEFT JOIN flink_alert_outbox n ON n.alert_id = a.id AND n.run_id = r.id AND n.event_type = ?
                """ : "";
        Object[] parameters = notificationsConfigured
                ? new Object[]{type.name(), project, limit}
                : new Object[]{project, limit};
        return jdbc.query("""
                SELECT a.id, r.asset_id, COALESCE(f.name, r.asset_id) AS asset_name, r.id AS run_id, a.opened_at,
                       %s AS notification_status
                FROM flink_deployment r
                JOIN %s a ON a.run_id = r.id AND a.status = 'OPEN'
                LEFT JOIN flink_asset f ON f.id = r.asset_id AND f.project_id = r.project_id
                %s
                WHERE r.project_id = ? AND r.active_asset_id IS NOT NULL
                ORDER BY a.opened_at DESC, a.id DESC
                LIMIT ?
                """.formatted(notificationStatus, table, outboxJoin),
                (rs, row) -> new OpenAlert(rs.getString("id"), type, rs.getString("asset_id"), rs.getString("asset_name"),
                        rs.getString("run_id"), rs.getObject("opened_at", LocalDateTime.class)
                                .atZone(ZoneId.systemDefault()).toInstant(),
                        NotificationStatus.valueOf(rs.getString("notification_status"))),
                parameters);
    }
}
