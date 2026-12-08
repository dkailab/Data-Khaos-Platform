package com.datakhaos.query.dto;

import com.fasterxml.jackson.annotation.JsonFormat;

import java.time.LocalDate;

public record QueryUsageDay(@JsonFormat(shape = JsonFormat.Shape.STRING) LocalDate submittedOn,
                            long succeeded, long failed, long cancelled, long active,
                            long timedSuccesses, long executionSeconds, String projectId) {
    public static QueryUsageDay empty(LocalDate day) {
        return new QueryUsageDay(day, 0, 0, 0, 0, 0, 0, null);
    }

    public QueryUsageDay withProjectId(String value) {
        return new QueryUsageDay(submittedOn, succeeded, failed, cancelled, active,
                timedSuccesses, executionSeconds, value);
    }
}
