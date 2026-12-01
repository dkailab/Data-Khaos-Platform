package com.datakhaos.workflow.service;

import com.datakhaos.common.exception.BusinessException;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.common.security.AuthUser;
import com.datakhaos.common.security.MetadataHolder;
import com.datakhaos.workflow.api.model.FlinkAlertEvent.Type;
import com.datakhaos.workflow.flink.FlinkOperationsView.NotificationStatus;
import com.datakhaos.workflow.flink.FlinkOperationsView.Reading;
import com.datakhaos.workflow.flink.FlinkOperationsView.RunCounts;
import com.datakhaos.workflow.mapper.FlinkOperationsRepository;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;

import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Instant;
import java.time.LocalDateTime;
import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;

class FlinkOperationsServiceTest {
    private final WorkflowProjectAccess access = new WorkflowProjectAccess(null, null) {
        @Override
        public void requireAction(String project, String capability) {
            assertEquals("task:develop", capability);
            if (!"retail".equals(project)) {
                throw new BusinessException(ResultCode.FORBIDDEN);
            }
        }
    };
    private JdbcTemplate jdbc;
    private FlinkOperationsRepository repository;

    @BeforeEach
    void prepare() throws Exception {
        var database = new JdbcDataSource();
        database.setURL("jdbc:h2:mem:" + UUID.randomUUID() + ";MODE=MySQL;DB_CLOSE_DELAY=-1");
        jdbc = new JdbcTemplate(database);
        repository = new FlinkOperationsRepository(jdbc);
        migrate("flink-studio", "flink-deployment");
        MetadataHolder.set(AuthUser.builder().id("operator").build());
    }

    @AfterEach
    void clearIdentity() {
        MetadataHolder.clear();
    }

    @Test
    void countsCurrentProjectAndDoesNotReadDisabledMonitorTables() {
        LocalDateTime now = LocalDateTime.now();
        run("live", "retail", "SUBMITTED", "RUNNING", true, now);
        run("starting", "retail", "PREPARING", null, true, now);
        run("checking", "retail", "RECONCILING", null, true, now);
        run("failed", "retail", "FAILED", "FAILED", false, now.minusHours(1));
        run("old", "retail", "FAILED", "FAILED", false, now.minusHours(25));
        run("elsewhere", "sales", "SUBMITTED", "RUNNING", true, now);
        run("elsewhere-failed", "sales", "FAILED", "FAILED", false, now.minusHours(1));

        var service = new FlinkOperationsService(access, repository, false, false, false, false, "");
        var snapshot = service.overview("retail");
        assertEquals(new RunCounts(3, 1, 1, 1, 1), snapshot.runs());
        assertNull(snapshot.kafkaLag());
        assertNull(snapshot.watermarkLag());
        assertEquals(List.of(), snapshot.enabledMonitors());
        assertEquals(List.of(), snapshot.openAlerts());
    }

    @Test
    void readsCurrentSamplesAndLinksOnlyOpenAlertsToTheirOwnNotifications() throws Exception {
        migrate("flink-checkpoint-alert", "flink-pressure-alert", "flink-kafka-alert",
                "flink-event-time-alert", "flink-alert-notification");
        LocalDateTime now = LocalDateTime.now().minusSeconds(5);
        long sampledAt = Instant.now().minusSeconds(10).toEpochMilli();
        run("live", "retail", "SUBMITTED", "RUNNING", true, now);
        run("stale", "retail", "SUBMITTED", "RUNNING", true, now);
        run("ended", "retail", "FINISHED", "FINISHED", false, now);
        run("elsewhere", "sales", "SUBMITTED", "RUNNING", true, now);
        kafka("live", sampledAt, 0);
        kafka("stale", sampledAt - 120_000, 88);
        kafka("ended", sampledAt, 99);
        kafka("elsewhere", sampledAt, 100);

        jdbc.update("""
                INSERT INTO flink_event_time_watch (run_id, revision_id, vertex_id, enabled, sampled_at_ms, baseline_json)
                VALUES ('live', 'revision', 'vertex', TRUE, ?, '{}')
                """, sampledAt);
        jdbc.update("""
                INSERT INTO flink_event_time_point (run_id, slot, vertex_id, sampled_at_ms, watermark_ms, diagnosis)
                VALUES ('live', 0, 'vertex', ?, ?, 'BASELINE'), ('live', 1, 'vertex', ?, ?, 'STALLED')
                """, sampledAt - 30_000, sampledAt - 80_000, sampledAt, sampledAt - 4_000);

        jdbc.update("""
                INSERT INTO flink_checkpoint_alert (id, run_id, first_failed_checkpoint_id, last_failed_checkpoint_id, status, opened_at)
                VALUES ('checkpoint', 'live', 2, 4, 'OPEN', ?), ('ended-alert', 'ended', 2, 4, 'OPEN', ?),
                       ('other-alert', 'elsewhere', 2, 4, 'OPEN', ?)
                """, now.minusSeconds(2), now, now);
        jdbc.update("""
                INSERT INTO flink_pressure_alert (id, run_id, vertex_id, peak_percent, status, opened_at)
                VALUES ('recovered', 'live', 'vertex', 50, 'RECOVERED', ?)
                """, now);
        jdbc.update("""
                INSERT INTO flink_kafka_alert (id, run_id, vertex_id, vertex_name, peak_lag, status, opened_at)
                VALUES ('kafka', 'live', 'vertex', 'Source', 200, 'OPEN', ?)
                """, now.minusSeconds(1));
        jdbc.update("""
                INSERT INTO flink_event_time_alert (id, run_id, vertex_id, stalled_watermark_ms, status, opened_at)
                VALUES ('watermark', 'live', 'vertex', ?, 'OPEN', ?)
                """, sampledAt - 4_000, now);
        jdbc.update("""
                INSERT INTO flink_alert_outbox (id, alert_id, run_id, receiver_id, event_type, next_attempt_at, delivered_at)
                VALUES ('wm-msg', 'watermark', 'live', 'operator', 'WMARK_OPEN', ?, ?),
                       ('kafka-msg', 'kafka', 'live', 'operator', 'KAFKA_OPEN', ?, NULL),
                       ('ck-msg', 'checkpoint', 'elsewhere', 'operator', 'OPEN', ?, ?)
                """, now, now, now, now, now);

        var service = new FlinkOperationsService(access, repository, true, true, true, true, "test-notification");
        var snapshot = service.overview("retail");
        assertEquals(new Reading(0L, 1), snapshot.kafkaLag());
        assertEquals(new Reading(4_000L, 1), snapshot.watermarkLag());
        var alerts = snapshot.openAlerts();
        assertEquals(List.of(Type.WMARK_OPEN, Type.KAFKA_OPEN, Type.OPEN), alerts.stream().map(a -> a.type()).toList());
        assertEquals(List.of(NotificationStatus.DELIVERED, NotificationStatus.PENDING, NotificationStatus.NO_RECORD),
                alerts.stream().map(a -> a.notification()).toList());
        assertEquals("live", alerts.get(0).runId());
        assertEquals("作业 live", alerts.get(0).assetName());

        jdbc.update("UPDATE flink_kafka_watch SET last_lag = NULL WHERE run_id = 'live'");
        jdbc.update("UPDATE flink_event_time_watch SET baseline_json = NULL WHERE run_id = 'live'");
        assertEquals(new Reading(null, 0), service.overview("retail").kafkaLag());
        assertEquals(new Reading(null, 0), service.overview("retail").watermarkLag());
    }

    @Test
    void checksIdentityAndProjectPermissionBeforeQuerying() {
        var service = new FlinkOperationsService(access, null, false, false, false, false, "");
        assertEquals(403, assertThrows(BusinessException.class, () -> service.overview("sales")).getCode());
        MetadataHolder.clear();
        assertEquals(401, assertThrows(BusinessException.class, () -> service.overview("retail")).getCode());
    }

    private void migrate(String... names) throws Exception {
        for (String name : names) {
            String migration = Files.readString(Path.of("..", "db", "migrate-" + name + ".sql"))
                    .replace("USE data_khaos;", "").replace(" ENGINE=InnoDB", "");
            for (String statement : migration.split(";")) {
                if (!statement.isBlank()) jdbc.execute(statement);
            }
        }
    }

    private void run(String id, String project, String state, String engine, boolean active, LocalDateTime at) {
        String assetId = "asset-" + id;
        jdbc.update("""
                INSERT INTO flink_asset (id, project_id, kind, code, name, current_version, create_time, update_time)
                VALUES (?, ?, 'JOB', ?, ?, 1, ?, ?)
                """, assetId, project, id, "作业 " + id, at, at);
        jdbc.update("""
                INSERT INTO flink_deployment (id, project_id, asset_id, version_number, request_id, operator_id,
                    cluster_key, state, engine_state, active_asset_id, create_time, update_time)
                VALUES (?, ?, ?, 1, ?, 'operator', 'cluster', ?, ?, ?, ?, ?)
                """, id, project, assetId, UUID.randomUUID().toString(), state, engine, active ? assetId : null, at, at);
    }

    private void kafka(String run, long sampledAt, long lag) {
        jdbc.update("""
                INSERT INTO flink_kafka_watch (run_id, revision_id, vertex_id, vertex_name, high_threshold,
                    low_threshold, enabled, sampled_at_ms, last_lag)
                VALUES (?, 'revision', 'vertex', 'Source', 100, 5, TRUE, ?, ?)
                """, run, sampledAt, lag);
    }
}
