package com.datakhaos.gov.dto;

import java.util.List;

/** 跨域治理视图对象。 */
public final class GovViews {

    private GovViews() {
    }

    /** 分区指标条目 */
    public record ZoneMetricView(String zoneCode, String metricCode, String metricName,
                                 String definition, String defaultPermission, String status) {
    }

    /** 共享授权来源（可回查申请单） */
    public record AccessSourceView(String id, String metricCode, String projectGroupId,
                                   String zoneCode, String permission, String status,
                                   String applicantId, String applyId, String applyType,
                                   String targetName, String reason) {
    }

    /** 口径解析结果 */
    public record ResolveResult(String metricCode, String metricName, String definition,
                                String sourceZone, String permission, String status,
                                boolean usable, String message,
                                List<String> availableZones, AccessSourceView access) {
    }
}
