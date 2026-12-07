package com.datakhaos.notification.alarm.service;

import com.datakhaos.notification.alarm.entity.BizAlarmRule;
import lombok.Data;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

import java.math.BigDecimal;
import java.util.List;

/**
 * 业务指标采集：延迟、失败率、新鲜度。
 */
@Component
public class AlarmMetrics {

    private final JdbcTemplate jdbc;

    public AlarmMetrics(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public record MetricSample(boolean breached, BigDecimal actual, String context) {
    }

    public MetricSample evaluate(BizAlarmRule rule) {
        return switch (rule.getMetricType()) {
            case "LATENCY" -> latency(rule);
            case "ERROR_RATE" -> errorRate(rule);
            case "FAILURE_COUNT" -> failureCount(rule);
            case "FRESHNESS" -> freshness(rule);
            default -> new MetricSample(false, null, "未知指标类型: " + rule.getMetricType());
        };
    }

    /** 订单契约查询 p95（近似：窗口内 cost_ms 排序取 95% 位）。 */
    private MetricSample latency(BizAlarmRule rule) {
        List<BigDecimal> costs = jdbc.queryForList(
                "SELECT cost_ms FROM query_history WHERE status = 1 AND cost_ms IS NOT NULL "
                        + "AND create_time >= DATE_SUB(NOW(), INTERVAL ? MINUTE) ORDER BY cost_ms",
                BigDecimal.class, window(rule));
        if (costs.size() < 5) {
            return new MetricSample(false, null, "样本不足（" + costs.size() + "）");
        }
        int idx = Math.min(costs.size() - 1, (int) Math.ceil(0.95 * costs.size()) - 1);
        BigDecimal p95 = costs.get(idx);
        boolean breached = p95.compareTo(rule.getThreshold()) > 0;
        return new MetricSample(breached, p95,
                "窗口=" + window(rule) + "min，样本=" + costs.size() + "，p95=" + p95.toPlainString() + "ms");
    }

    /** 订单契约失败占比（status=0 / 总数）。 */
    private MetricSample errorRate(BizAlarmRule rule) {
        Integer total = jdbc.queryForObject(
                "SELECT COUNT(*) FROM query_history WHERE create_time >= DATE_SUB(NOW(), INTERVAL ? MINUTE)",
                Integer.class, window(rule));
        Integer failed = jdbc.queryForObject(
                "SELECT COUNT(*) FROM query_history WHERE status = 0 "
                        + "AND create_time >= DATE_SUB(NOW(), INTERVAL ? MINUTE)",
                Integer.class, window(rule));
        if (total == null || total == 0) {
            return new MetricSample(false, null, "窗口内无调用记录");
        }
        BigDecimal rate = BigDecimal.valueOf(failed == null ? 0 : failed)
                .multiply(BigDecimal.valueOf(100))
                .divide(BigDecimal.valueOf(total), 2, java.math.RoundingMode.HALF_UP);
        boolean breached = rate.compareTo(rule.getThreshold()) > 0;
        return new MetricSample(breached, rate,
                "窗口=" + window(rule) + "min，总数=" + total + "，失败=" + (failed == null ? 0 : failed)
                        + "，失败率=" + rate.toPlainString() + "%");
    }

    /** 窗口内失败次数（不按比例，避免背景成功率稀释）。 */
    private MetricSample failureCount(BizAlarmRule rule) {
        Integer failed = jdbc.queryForObject(
                "SELECT COUNT(*) FROM query_history WHERE status = 0 "
                        + "AND create_time >= DATE_SUB(NOW(), INTERVAL ? MINUTE)",
                Integer.class, window(rule));
        long count = failed == null ? 0 : failed;
        boolean breached = count > rule.getThreshold().longValue();
        return new MetricSample(breached, BigDecimal.valueOf(count),
                "窗口=" + window(rule) + "min，失败次数=" + count);
    }

    /** 已发布分区最新发布时间的滞后（分钟）。 */
    private MetricSample freshness(BizAlarmRule rule) {
        java.time.LocalDateTime latest = jdbc.queryForObject(
                "SELECT MAX(published_at) FROM pipeline_partition_publication WHERE published_at IS NOT NULL",
                java.time.LocalDateTime.class);
        if (latest == null) {
            return new MetricSample(false, null, "暂无已发布分区");
        }
        long lagMinutes = java.time.Duration.between(latest, java.time.LocalDateTime.now()).toMinutes();
        boolean breached = lagMinutes > rule.getThreshold().longValue();
        return new MetricSample(breached, BigDecimal.valueOf(lagMinutes),
                "最新发布=" + latest + "，滞后=" + lagMinutes + "min");
    }

    private int window(BizAlarmRule rule) {
        Integer w = rule.getWindowMinutes();
        return w == null || w <= 0 ? 10 : w;
    }
}
