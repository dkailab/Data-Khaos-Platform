package com.datakhaos.gov.service;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.datakhaos.common.exception.BusinessException;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.gov.dto.GovViews.AccessSourceView;
import com.datakhaos.gov.dto.GovViews.ResolveResult;
import com.datakhaos.gov.dto.GovViews.ZoneMetricView;
import com.datakhaos.gov.entity.GovSharedAccess;
import com.datakhaos.gov.entity.GovZoneMetric;
import com.datakhaos.gov.mapper.GovSharedAccessMapper;
import com.datakhaos.gov.mapper.GovZoneMetricMapper;
import lombok.RequiredArgsConstructor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;

import java.util.List;

/**
 * 跨域指标解析：分区注册 -> 生效口径 -> 项目共享授权（可回查申请来源）。
 */
@Service
@RequiredArgsConstructor
public class CrossDomainService {

    private static final List<String> ZONES = List.of(
            GovZoneMetric.ZONE_CORE, GovZoneMetric.ZONE_SECRET, GovZoneMetric.ZONE_DEV);

    private final GovZoneMetricMapper zoneMetrics;
    private final GovSharedAccessMapper accessMapper;
    private final JdbcTemplate jdbc;

    public List<String> zones() {
        return ZONES;
    }

    public List<ZoneMetricView> metrics(String zone, boolean includeDraft) {
        boolean byZone = StringUtils.hasText(zone);
        return zoneMetrics.selectList(new LambdaQueryWrapper<GovZoneMetric>()
                        .eq(byZone, GovZoneMetric::getZoneCode, zone)
                        .ne(!includeDraft, GovZoneMetric::getStatus, "DRAFT")
                        .orderByAsc(GovZoneMetric::getMetricCode))
                .stream().map(this::view).toList();
    }

    public ResolveResult resolve(String code, String zone, String projectId) {
        if (!StringUtils.hasText(code)) {
            throw new BusinessException(ResultCode.VALIDATE_FAILED);
        }
        List<GovZoneMetric> candidates = zoneMetrics.byCode(code.trim());
        if (candidates.isEmpty()) {
            throw new BusinessException(ResultCode.NOT_FOUND, "指标未登记: " + code);
        }
        List<String> availableZones = candidates.stream().map(GovZoneMetric::getZoneCode).toList();

        GovZoneMetric selected;
        if (StringUtils.hasText(zone)) {
            selected = candidates.stream()
                    .filter(m -> zone.equalsIgnoreCase(m.getZoneCode()))
                    .findFirst()
                    .orElseThrow(() -> new BusinessException(ResultCode.NOT_FOUND,
                            "指标在分区 " + zone + " 未登记: " + code));
        } else {
            // 默认解析顺序即注册顺序：CORE > SECRET > DEV，仅取已发布口径
            selected = candidates.stream()
                    .filter(m -> "PUBLISHED".equals(m.getStatus()))
                    .findFirst()
                    .orElseThrow(() -> new BusinessException(ResultCode.NOT_FOUND,
                            "指标暂无已发布口径: " + code + "（存在未发布草稿）"));
        }

        boolean usable = "PUBLISHED".equals(selected.getStatus())
                && !"APPROVAL_REQUIRED".equals(selected.getDefaultPermission());
        String message = switch (selected.getStatus()) {
            case "DRAFT" -> "该分区口径尚未发布，仅供开发联调";
            default -> "APPROVAL_REQUIRED".equals(selected.getDefaultPermission())
                    ? "密级口径需审批后使用" : "可用";
        };

        boolean granted = true;
        AccessSourceView access = null;
        if (StringUtils.hasText(projectId)) {
            access = accessSources(null).stream()
                    .filter(a -> a.metricCode().equals(selected.getMetricCode())
                            && a.projectGroupId().equals(projectId)
                            && "ACTIVE".equals(a.status()))
                    .findFirst().orElse(null);
            granted = access != null;
            if (!granted) {
                message = message + "；当前项目无共享授权，请通过共享池申请";
            } else if (usable) {
                message = message + "；项目共享授权有效（申请单 " + access.applyId() + "）";
            }
        }

        boolean effectiveUsable = usable && granted;
        return new ResolveResult(selected.getMetricCode(), selected.getMetricName(),
                selected.getDefinition(), selected.getZoneCode(), selected.getDefaultPermission(),
                selected.getStatus(), effectiveUsable, message, availableZones, access);
    }

    /** 共享授权来源：授权行 + 原申请单信息（结果可追踪）。 */
    public List<AccessSourceView> accessSources(String metricCode) {
        String sql = """
                SELECT g.id, g.metric_code AS metricCode, g.project_group_id AS projectGroupId,
                       g.zone_code AS zoneCode, g.permission, g.status,
                       g.applicant_id AS applicantId, g.apply_id AS applyId,
                       a.apply_type AS applyType, a.target_name AS targetName, a.reason
                FROM gov_shared_access g LEFT JOIN app_apply a
                     ON a.id = g.apply_id COLLATE utf8mb4_general_ci
                WHERE (? IS NULL OR g.metric_code = ?)
                ORDER BY g.create_time DESC
                """;
        return jdbc.query(sql, (rs, i) -> new AccessSourceView(
                rs.getString("id"), rs.getString("metricCode"), rs.getString("projectGroupId"),
                rs.getString("zoneCode"), rs.getString("permission"), rs.getString("status"),
                rs.getString("applicantId"), rs.getString("applyId"),
                rs.getString("applyType"), rs.getString("targetName"), rs.getString("reason")),
                metricCode, metricCode);
    }

    private ZoneMetricView view(GovZoneMetric m) {
        return new ZoneMetricView(m.getZoneCode(), m.getMetricCode(), m.getMetricName(),
                m.getDefinition(), m.getDefaultPermission(), m.getStatus());
    }

    /** 供服务层校验使用：项目是否拥有某指标的有效共享授权。 */
    public boolean hasActiveAccess(String metricCode, String projectGroupId) {
        Integer count = jdbc.queryForObject(
                "SELECT COUNT(*) FROM gov_shared_access WHERE metric_code = ? AND project_group_id = ? "
                        + "AND status = 'ACTIVE'", Integer.class, metricCode, projectGroupId);
        return count != null && count > 0;
    }
}
