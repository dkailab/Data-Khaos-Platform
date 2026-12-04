package com.datakhaos.chat.provider;

import java.math.BigDecimal;
import java.util.List;

/**
 * 已登记契约返回的原始结果。汇总金额由服务层用完整 rows 计算，保持确定性。
 */
public record MetricResult(
        BigDecimal amount,
        boolean truncated,
        String publicationId,
        String qualitySnapshotId,
        String publishedAt,
        List<RegionRow> rows) {

    public record RegionRow(String region, BigDecimal amount) {
    }
}
