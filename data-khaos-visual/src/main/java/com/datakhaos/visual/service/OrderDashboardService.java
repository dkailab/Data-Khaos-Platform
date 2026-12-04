package com.datakhaos.visual.service;

import com.datakhaos.common.exception.BusinessException;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.datasource.api.model.ColumnInfo;
import com.datakhaos.datasource.api.model.QueryResult;
import com.datakhaos.query.api.model.OrderRegionGmv;
import com.datakhaos.visual.dto.DrillRequest;
import com.datakhaos.visual.entity.VisualDashboardItem;
import org.springframework.stereotype.Service;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** Adapts the seeded order dashboard to the verified warehouse publication. */
@Service
class OrderDashboardService {
    private static final LocalDate DEFAULT_BIZ_DATE = LocalDate.of(2026, 11, 18);
    private static final Map<String, View> VIEWS = Map.of(
            "it_pr2_01", View.TOTAL, "it_pr2_02", View.REGIONS, "it_pr2_03", View.TREND,
            "it_pr2_04", View.PUBLICATION, "it_pr2_05", View.QUALITY);
    private static final List<String> EVIDENCE_COLUMNS = List.of(
            "stat_date", "publication_id", "quality_snapshot_id", "published_at");

    private final BiGatewayClient gateway;

    OrderDashboardService(BiGatewayClient gateway) {
        this.gateway = gateway;
    }

    boolean supports(VisualDashboardItem item) {
        return "dash_pr2_region_gmv".equals(item.getDashboardId()) && VIEWS.containsKey(item.getId());
    }

    QueryResult execute(VisualDashboardItem item, String requestedDate) {
        LocalDate date = requestedDate == null ? DEFAULT_BIZ_DATE : parseDate(requestedDate);
        OrderRegionGmv publication = read(date);
        return switch (VIEWS.get(item.getId())) {
            case TOTAL -> result(List.of("gmv"), List.of(row(publication, Map.of("gmv", total(publication)))));
            case REGIONS, PUBLICATION -> result(List.of("region", "gmv"), regions(publication));
            case TREND -> trend(date, publication);
            case QUALITY -> result(List.of("conclusion"), List.of(row(publication, Map.of("conclusion", "PASS"))));
        };
    }

    QueryResult drill(DrillRequest drill) {
        LocalDate date = parseDate(drill.getBizDate());
        String published = drill.getPublicationId();
        if (published == null || published.isBlank() || drill.getValue() == null
                || (!"region".equals(drill.getColumn()) && !"stat_date".equals(drill.getColumn()))) {
            throw new BusinessException(ResultCode.VALIDATE_FAILED, "请从已发布数据的业务日或地区下钻");
        }
        OrderRegionGmv publication = read(date);
        if (!publication.publicationId().equals(published)) {
            throw new BusinessException("该业务日已重新发布，请刷新看板后重试");
        }
        List<Map<String, Object>> selected = regions(publication).stream()
                .filter(row -> drill.getValue().equals(row.get(drill.getColumn())))
                .toList();
        return result(List.of("region", "gmv"), selected);
    }

    private QueryResult trend(LocalDate date, OrderRegionGmv current) {
        List<Map<String, Object>> points = new ArrayList<>();
        if (date.getYear() > 1000 || date.getDayOfYear() > 1) {
            try {
                OrderRegionGmv previous = read(date.minusDays(1));
                points.add(row(previous, Map.of("gmv", total(previous))));
            } catch (BusinessException e) {
                if (e.getCode() != ResultCode.NOT_FOUND.getCode()) {
                    throw e;
                }
            }
        }
        points.add(row(current, Map.of("gmv", total(current))));
        return result(List.of("gmv"), points);
    }

    private OrderRegionGmv read(LocalDate date) {
        OrderRegionGmv publication = gateway.orderRegionGmv(date.toString());
        if (publication.truncated()) {
            throw new BusinessException("该业务日的地区结果超出看板可展示范围");
        }
        return publication;
    }

    private static BigDecimal total(OrderRegionGmv publication) {
        return publication.rows().stream().map(amount -> new BigDecimal(amount.gmv()))
                .reduce(new BigDecimal("0.00"), BigDecimal::add);
    }

    private static List<Map<String, Object>> regions(OrderRegionGmv publication) {
        return publication.rows().stream()
                .map(amount -> row(publication, Map.of("region", amount.region(), "gmv", new BigDecimal(amount.gmv()))))
                .toList();
    }

    private static Map<String, Object> row(OrderRegionGmv publication, Map<String, Object> values) {
        var row = new LinkedHashMap<>(values);
        row.put("stat_date", publication.bizDate());
        row.put("publication_id", publication.publicationId());
        row.put("quality_snapshot_id", publication.qualitySnapshotId());
        row.put("published_at", publication.publishedAt());
        return row;
    }

    private static QueryResult result(List<String> fields, List<Map<String, Object>> rows) {
        List<String> names = new ArrayList<>(fields);
        names.addAll(EVIDENCE_COLUMNS);
        var result = new QueryResult();
        result.setColumns(names.stream().map(name -> {
            var column = new ColumnInfo();
            column.setColumnName(name);
            column.setColumnType("gmv".equals(name) ? "DECIMAL" : "VARCHAR");
            return column;
        }).toList());
        result.setRows(rows);
        result.setRowCount(rows.size());
        return result;
    }

    private static LocalDate parseDate(String input) {
        if (input != null && input.length() == 10) {
            try {
                LocalDate date = LocalDate.parse(input);
                if (date.getYear() >= 1000) {
                    return date;
                }
            } catch (DateTimeParseException ignored) {
                // Invalid dates use the same business error.
            }
        }
        throw new BusinessException(ResultCode.VALIDATE_FAILED, "请选择 YYYY-MM-DD 格式的业务日期");
    }

    private enum View { TOTAL, REGIONS, TREND, PUBLICATION, QUALITY }
}
