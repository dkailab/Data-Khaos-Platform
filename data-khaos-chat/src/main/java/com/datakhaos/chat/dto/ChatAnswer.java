package com.datakhaos.chat.dto;

import java.math.BigDecimal;
import java.util.List;

/**
 * 问数回答。金额一律使用 PaaS 返回的原始数值，展示层只负责格式化。
 *
 * @param status        OK / CLARIFY / NOT_REGISTERED / NO_DATA / NO_PERMISSION / UPSTREAM_ERROR
 * @param paasVersion   PaaS 版本（与 requestId、业务日、发布证据构成可追溯链）
 * @param complete      false 表示结果被契约截断，需要明确标识
 * @param evidenceUrl   发布证据链接（BI 看板 + bizDate）
 */
public record ChatAnswer(
        String requestId,
        String status,
        String message,
        String answerText,
        BigDecimal amount,
        String unit,
        String bizDate,
        String metricCode,
        String metricName,
        String metricDefinition,
        String paasVersion,
        String publicationId,
        String qualitySnapshotId,
        String publishedAt,
        String evidenceUrl,
        boolean complete,
        List<RegionRow> rows) {

    public record RegionRow(String region, BigDecimal amount) {
    }
}
