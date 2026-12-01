package com.datakhaos.workflow.flink;

import com.datakhaos.workflow.api.model.FlinkAlertEvent.Type;

import java.time.Instant;
import java.util.List;

public record FlinkOperationsView(Instant observedAt, RunCounts runs, Reading kafkaLag, Reading watermarkLag,
                                  List<Type> enabledMonitors, List<OpenAlert> openAlerts) {
    public record RunCounts(long active, long running, long submitting, long reconciling, long failedLastDay) {}

    public record Reading(Long value, long reportingRuns) {}

    public record OpenAlert(String id, Type type, String assetId, String assetName, String runId,
                            Instant openedAt, NotificationStatus notification) {}

    public enum NotificationStatus { NOT_CONFIGURED, NO_RECORD, PENDING, DELIVERED }
}
