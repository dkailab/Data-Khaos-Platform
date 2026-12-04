package com.datakhaos.chat.provider;

import java.util.Set;

/**
 * 契约调用失败，status 为问数侧状态：NO_DATA / NO_PERMISSION / UPSTREAM_ERROR。
 */
public class MetricProviderException extends RuntimeException {

    /** 允许映射到问数状态的上游业务码 */
    private static final Set<Integer> NO_DATA_CODES = Set.of(404, 5001);
    private static final Set<Integer> NO_PERMISSION_CODES = Set.of(403, 4010, 4011);

    private final String status;
    private final Integer upstreamCode;

    public MetricProviderException(String status, String message) {
        this(status, message, null, null);
    }

    public MetricProviderException(String status, String message, Integer upstreamCode, Throwable cause) {
        super(message, cause);
        this.status = status;
        this.upstreamCode = upstreamCode;
    }

    public String getStatus() {
        return status;
    }

    public Integer getUpstreamCode() {
        return upstreamCode;
    }

    public static String mapBusinessCode(int code) {
        return mapBusinessFailure(code, null);
    }

    /**
     * 结合上游业务码与消息判定问数状态。
     * 订单契约用 404 + 「资产发布不可见」表达权限不足导致的不可见，需与「未产出」区分。
     */
    public static String mapBusinessFailure(int code, String message) {
        if (code == 404 && message != null && message.contains("不可见")) {
            return "NO_PERMISSION";
        }
        if (NO_DATA_CODES.contains(code)) {
            return "NO_DATA";
        }
        if (NO_PERMISSION_CODES.contains(code)) {
            return "NO_PERMISSION";
        }
        return "UPSTREAM_ERROR";
    }
}
