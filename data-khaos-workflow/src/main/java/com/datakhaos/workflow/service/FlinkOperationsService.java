package com.datakhaos.workflow.service;

import com.datakhaos.common.exception.BusinessException;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.common.security.MetadataHolder;
import com.datakhaos.workflow.api.model.FlinkAlertEvent.Type;
import com.datakhaos.workflow.flink.FlinkOperationsView;
import com.datakhaos.workflow.flink.FlinkOperationsView.OpenAlert;
import com.datakhaos.workflow.mapper.FlinkOperationsRepository;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;

@Service
public class FlinkOperationsService {
    private static final int ALERT_LIMIT = 20;

    private final WorkflowProjectAccess access;
    private final FlinkOperationsRepository repository;
    private final List<Type> enabledMonitors;
    private final boolean notificationsConfigured;

    public FlinkOperationsService(WorkflowProjectAccess access, FlinkOperationsRepository repository,
            @Value("${FLINK_CHECKPOINT_ALERT_ENABLED:false}") boolean checkpoints,
            @Value("${FLINK_PRESSURE_ALERT_ENABLED:false}") boolean pressure,
            @Value("${FLINK_KAFKA_ALERT_ENABLED:false}") boolean kafka,
            @Value("${FLINK_EVENT_TIME_ALERT_ENABLED:false}") boolean eventTime,
            @Value("${FLINK_ALERT_NOTIFICATION_TOKEN:}") String notificationToken) {
        this.access = access;
        this.repository = repository;
        var monitors = new ArrayList<Type>();
        if (checkpoints) monitors.add(Type.OPEN);
        if (pressure) monitors.add(Type.PRESSURE_OPEN);
        if (kafka) monitors.add(Type.KAFKA_OPEN);
        if (eventTime) monitors.add(Type.WMARK_OPEN);
        this.enabledMonitors = List.copyOf(monitors);
        this.notificationsConfigured = !notificationToken.isBlank();
    }

    public FlinkOperationsView overview(String project) {
        if (MetadataHolder.getUserId() == null || MetadataHolder.getUserId().isBlank()) {
            throw new BusinessException(ResultCode.UNAUTHORIZED);
        }
        if (project == null || !project.matches("[A-Za-z0-9_-]{1,32}")) {
            throw new BusinessException(ResultCode.VALIDATE_FAILED, "项目 ID 无效");
        }
        access.requireAction(project, "task:develop");
        Instant observedAt = Instant.now();
        var runs = repository.runCounts(project, observedAt);
        var kafkaLag = enabledMonitors.contains(Type.KAFKA_OPEN) ? repository.kafkaLag(project, observedAt) : null;
        var watermarkLag = enabledMonitors.contains(Type.WMARK_OPEN) ? repository.watermarkLag(project, observedAt) : null;
        var alerts = enabledMonitors.stream()
                .flatMap(type -> repository.openAlerts(project, type, notificationsConfigured, ALERT_LIMIT).stream())
                .sorted(Comparator.comparing(OpenAlert::openedAt).thenComparing(OpenAlert::id).reversed())
                .limit(ALERT_LIMIT)
                .toList();
        return new FlinkOperationsView(observedAt, runs, kafkaLag, watermarkLag, enabledMonitors, alerts);
    }
}
