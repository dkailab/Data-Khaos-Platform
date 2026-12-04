package com.datakhaos.chat;

import com.datakhaos.chat.dto.RegisteredQuery;
import com.datakhaos.chat.provider.MetricProvider;
import com.datakhaos.chat.provider.MetricProviderException;
import com.datakhaos.chat.provider.MetricResult;

import java.math.BigDecimal;
import java.util.List;

/**
 * 确定性测试替身：固定返回订单两日夹具，不触网、不落库。
 */
public class FixedMetricProvider implements MetricProvider {

    public static final String PUBLICATION_18 = "pub-2026-11-18";
    public static final String SNAPSHOT_18 = "qsn-2026-11-18";

    private MetricResult result;
    private MetricProviderException failure;

    public static FixedMetricProvider ok() {
        FixedMetricProvider provider = new FixedMetricProvider();
        provider.result = new MetricResult(
                new BigDecimal("648.00"), false, PUBLICATION_18, SNAPSHOT_18,
                "2026-11-18T10:00:00",
                List.of(new MetricResult.RegionRow("华南", new BigDecimal("410.00")),
                        new MetricResult.RegionRow("华东", new BigDecimal("238.00"))));
        return provider;
    }

    public FixedMetricProvider withFailure(MetricProviderException failure) {
        this.failure = failure;
        return this;
    }

    public FixedMetricProvider withTruncated(boolean truncated) {
        this.result = new MetricResult(result.amount(), truncated, result.publicationId(),
                result.qualitySnapshotId(), result.publishedAt(), result.rows());
        return this;
    }

    @Override
    public MetricResult fetch(RegisteredQuery query, String bizDate, String authorization) {
        if (failure != null) {
            throw failure;
        }
        return result;
    }
}
