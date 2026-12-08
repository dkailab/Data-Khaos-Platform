package com.datakhaos.query.dto;

import com.fasterxml.jackson.annotation.JsonFormat;

import java.time.LocalDate;

/** 用量聚合行（不含项目维度，由服务层按需补齐）。 */
public record QueryUsageRow(@JsonFormat(shape = JsonFormat.Shape.STRING) LocalDate submittedOn,
                            long succeeded, long failed, long cancelled, long active,
                            long timedSuccesses, long executionSeconds) {
}
