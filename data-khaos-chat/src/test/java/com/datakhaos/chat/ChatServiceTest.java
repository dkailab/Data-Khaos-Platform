package com.datakhaos.chat;

import com.datakhaos.chat.dto.ChatAnswer;
import com.datakhaos.chat.dto.ChatQueryRequest;
import com.datakhaos.chat.dto.RegisteredQuery;
import com.datakhaos.chat.provider.MetricProviderException;
import com.datakhaos.chat.registry.ChatQueryRegistry;
import com.datakhaos.chat.service.ChatService;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class ChatServiceTest {

    private static final RegisteredQuery QUERY = new RegisteredQuery(
            "cq_pr2_region_gmv", "region_gmv", "订单成交额", "订单成交额（按地区）",
            "/api/data/v1/order-region-gmv", "pr2_region", "pr2_region", "元", 1,
            "PR2 示例：按业务日与地区汇总的订单成交额");

    private ChatService service(com.datakhaos.chat.provider.MetricProvider provider) {
        ChatQueryRegistry registry = new ChatQueryRegistry(null, "", "", 0) {
            @Override
            public RegisteredQuery require(String metricCode, String authorization) {
                return QUERY;
            }
        };
        return new ChatService(registry, provider, null, "", "dash_pr2_region_gmv", "1.0.0");
    }

    @Test
    void answersNovember18WithPublishedEvidence() {
        ChatAnswer answer = service(FixedMetricProvider.ok())
                .askWithoutRecord(new ChatQueryRequest("2026年11月18日订单成交额是多少，按地区展示", null),
                        "Bearer token");
        assertEquals("OK", answer.status());
        assertEquals(0, new java.math.BigDecimal("648.00").compareTo(answer.amount()));
        assertTrue(answer.answerText().contains("648.00"));
        assertTrue(answer.answerText().contains("华南 410.00"));
        assertEquals(FixedMetricProvider.PUBLICATION_18, answer.publicationId());
        assertEquals(FixedMetricProvider.SNAPSHOT_18, answer.qualitySnapshotId());
        assertTrue(answer.evidenceUrl().endsWith("/visual/dashboard/view/dash_pr2_region_gmv?bizDate=2026-11-18"));
        assertTrue(answer.complete());
    }

    @Test
    void truncatedResultIsMarkedIncomplete() {
        ChatAnswer answer = service(FixedMetricProvider.ok().withTruncated(true))
                .askWithoutRecord(new ChatQueryRequest("2026-11-17 订单成交额", null), "Bearer t");
        assertEquals("OK", answer.status());
        assertFalse(answer.complete());
        assertTrue(answer.answerText().contains("截断"));
    }

    @Test
    void missingDateReturnsClarify() {
        ChatAnswer answer = service(FixedMetricProvider.ok())
                .askWithoutRecord(new ChatQueryRequest("订单成交额是多少？", null), "Bearer t");
        assertEquals("CLARIFY", answer.status());
        assertTrue(answer.message().contains("日期"));
    }

    @Test
    void noDataIsReportedExplicitly() {
        ChatAnswer answer = service(FixedMetricProvider.ok()
                .withFailure(new MetricProviderException("NO_DATA", "该业务日没有可查询的发布")))
                .askWithoutRecord(new ChatQueryRequest("2026-11-20 订单成交额", null), "Bearer t");
        assertEquals("NO_DATA", answer.status());
        assertTrue(answer.message().contains("没有可查询的发布"));
    }

    @Test
    void permissionDeniedIsReportedExplicitly() {
        ChatAnswer answer = service(FixedMetricProvider.ok()
                .withFailure(new MetricProviderException("NO_PERMISSION", "没有该数据的查询权限")))
                .askWithoutRecord(new ChatQueryRequest("2026-11-18 订单成交额", null), "Bearer t");
        assertEquals("NO_PERMISSION", answer.status());
    }

    @Test
    void upstreamFailureIsReportedExplicitly() {
        ChatAnswer answer = service(FixedMetricProvider.ok()
                .withFailure(new MetricProviderException("UPSTREAM_ERROR", "问数上游暂不可用，请稍后重试")))
                .askWithoutRecord(new ChatQueryRequest("2026-11-18 订单成交额", null), "Bearer t");
        assertEquals("UPSTREAM_ERROR", answer.status());
    }
}
