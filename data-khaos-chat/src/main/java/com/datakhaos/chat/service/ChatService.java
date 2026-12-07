package com.datakhaos.chat.service;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.extension.plugins.pagination.Page;
import com.datakhaos.chat.dto.ChatAnswer;
import com.datakhaos.chat.dto.ChatQueryRequest;
import com.datakhaos.chat.dto.ParsedQuestion;
import com.datakhaos.chat.dto.RegisteredQuery;
import com.datakhaos.chat.entity.ChatQaRecord;
import com.datakhaos.chat.mapper.ChatQaRecordMapper;
import com.datakhaos.chat.parser.QuestionParser;
import com.datakhaos.chat.provider.MetricProvider;
import com.datakhaos.chat.provider.MetricProviderException;
import com.datakhaos.chat.provider.MetricResult;
import com.datakhaos.chat.registry.ChatQueryRegistry;
import com.datakhaos.common.model.PageResult;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.math.BigDecimal;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.UUID;

/**
 * 问数编排：解析 -> 追问 -> 登记校验 -> 取数 -> 证据链 -> 留痕。
 */
@Slf4j
@Service
public class ChatService {

    private static final DateTimeFormatter BIZ_DATE = DateTimeFormatter.ofPattern("yyyy-MM-dd");
    private static final String STATUS_OK = "OK";

    private final QuestionParser parser = new QuestionParser();
    private final ChatQueryRegistry registry;
    private final MetricProvider provider;
    private final ChatQaRecordMapper recordMapper;
    private final String webBaseUrl;
    private final String regionDashboardId;
    private final String paasVersion;

    public ChatService(ChatQueryRegistry registry,
                       MetricProvider provider,
                       ChatQaRecordMapper recordMapper,
                       @Value("${data-khaos.chat.web-base-url:http://localhost:5173}") String webBaseUrl,
                       @Value("${data-khaos.chat.region-dashboard-id:dash_pr2_region_gmv}") String regionDashboardId,
                       @Value("${data-khaos.chat.paas-version:1.0.0}") String paasVersion) {
        this.registry = registry;
        this.provider = provider;
        this.recordMapper = recordMapper;
        this.webBaseUrl = webBaseUrl;
        this.regionDashboardId = regionDashboardId;
        this.paasVersion = paasVersion;
    }

    public ChatAnswer ask(ChatQueryRequest request, String userId, String authorization) {
        return ask(request, userId, authorization, true);
    }

    /** 回归测试入口：不落库，纯解析+取数。 */
    public ChatAnswer askWithoutRecord(ChatQueryRequest request, String authorization) {
        return ask(request, "test-user", authorization, false);
    }

    private ChatAnswer ask(ChatQueryRequest request, String userId, String authorization, boolean persist) {
        long start = System.currentTimeMillis();
        String requestId = UUID.randomUUID().toString();
        ParsedQuestion parsed = parser.parse(request.question());
        try {
            if (parsed.needClarify()) {
                return clarify(requestId, userId, parsed, persist);
            }
            RegisteredQuery query = registry.require(parsed.metricCode(), authorization);
            MetricResult result;
            try {
                result = provider.fetch(query, parsed.bizDate().format(BIZ_DATE), authorization);
            } catch (MetricProviderException e) {
                log.warn("[chat] 取数失败: metric={}, bizDate={}, status={}", parsed.metricCode(),
                        parsed.bizDate(), e.getStatus());
                return fail(requestId, userId, e.getStatus(), e.getMessage(), parsed, query,
                        System.currentTimeMillis() - start, persist);
            }
            return ok(requestId, userId, parsed, query, result, System.currentTimeMillis() - start, persist);
        } catch (MetricProviderException e) {
            return fail(requestId, userId, e.getStatus(), e.getMessage(), parsed, null,
                    System.currentTimeMillis() - start, persist);
        } catch (Exception e) {
            log.error("[chat] 问数异常: question={}", request.question(), e);
            return fail(requestId, userId, "UPSTREAM_ERROR", "问数服务暂不可用，请稍后重试", parsed, null,
                    System.currentTimeMillis() - start, persist);
        }
    }

    private ChatAnswer ok(String requestId, String userId, ParsedQuestion parsed, RegisteredQuery query,
                          MetricResult result, long costMs, boolean persist) {
        String bizDate = parsed.bizDate().format(BIZ_DATE);
        String evidenceUrl = webBaseUrl + "/visual/dashboard/view/" + regionDashboardId + "?bizDate=" + bizDate;
        String answerText = buildAnswerText(parsed, query, result, bizDate, evidenceUrl);
        ChatAnswer answer = new ChatAnswer(
                requestId, STATUS_OK, "已按已发布口径回答",
                answerText, result.amount(), query.unit(), bizDate,
                query.metricCode(), query.metricName(), metricDefinition(query), paasVersion,
                result.publicationId(), result.qualitySnapshotId(), result.publishedAt(),
                evidenceUrl, !result.truncated(),
                result.rows().stream()
                        .map(r -> new ChatAnswer.RegionRow(r.region(), r.amount()))
                        .toList());
        if (persist) {
            saveRecord(answer, userId, parsed, query, costMs, null, null);
        }
        return answer;
    }

    private ChatAnswer clarify(String requestId, String userId, ParsedQuestion parsed, boolean persist) {
        ParsedQuestion.QuestionIssue issue = parsed.issues().get(0);
        String message = switch (issue) {
            case MISSING_DATE, MISSING_YEAR -> "请补充业务日期（例如 2026-11-18）。";
            case MULTIPLE_DATES -> "问题里出现了多个日期，请指定一个业务日。";
            case INVALID_DATE -> "日期无法解析，请按 yyyy-MM-dd 或「YYYY年M月D日」提供。";
            case UNSUPPORTED_DIMENSION -> "该维度暂未开放，当前支持按地区查看。";
            default -> "未识别到支持的指标，请换个问法。";
        };
        ChatAnswer answer = new ChatAnswer(requestId, "CLARIFY", message, null, null, null, null,
                parsed.metricCode(), null, null, paasVersion, null, null, null, null, true, List.of());
        if (persist) {
            saveRecord(answer, userId, parsed, null, 0, null, message);
        }
        return answer;
    }

    private ChatAnswer fail(String requestId, String userId, String status, String message,
                            ParsedQuestion parsed, RegisteredQuery query, long costMs, boolean persist) {
        Integer upstreamCode = null;
        if (status == null) {
            status = "UPSTREAM_ERROR";
        }
        ChatAnswer answer = new ChatAnswer(requestId, status, message, null, null, null,
                parsed.bizDate() == null ? null : parsed.bizDate().format(BIZ_DATE),
                parsed.metricCode(), query == null ? null : query.metricName(),
                query == null ? null : metricDefinition(query), paasVersion,
                null, null, null, null, false, List.of());
        if (persist) {
            saveRecord(answer, userId, parsed, query, costMs, upstreamCode, message);
        }
        return answer;
    }

    private void saveRecord(ChatAnswer answer, String userId, ParsedQuestion parsed, RegisteredQuery query,
                            long costMs, Integer upstreamCode, String errorMessage) {
        ChatQaRecord record = new ChatQaRecord();
        record.setRequestId(answer.requestId());
        record.setUserId(userId);
        record.setQuestion(parsed.rawQuestion());
        record.setStatus(answer.status());
        record.setMetricCode(parsed.metricCode());
        record.setBizDate(answer.bizDate());
        record.setAmount(answer.amount());
        record.setPaasVersion(answer.paasVersion());
        record.setPublicationId(answer.publicationId());
        record.setQualitySnapshotId(answer.qualitySnapshotId());
        record.setAnswerText(answer.answerText());
        record.setContractPath(query == null ? null : query.contractPath());
        record.setUpstreamCode(upstreamCode);
        record.setCostMs(costMs);
        record.setErrorMessage(errorMessage);
        recordMapper.insert(record);
    }

    private String buildAnswerText(ParsedQuestion parsed, RegisteredQuery query, MetricResult result,
                                   String bizDate, String evidenceUrl) {
        StringBuilder sb = new StringBuilder();
        sb.append(bizDateChinese(parsed.bizDate())).append(query.metricName()).append("为 ")
                .append(result.amount().setScale(2, java.math.RoundingMode.HALF_UP).toPlainString())
                .append(' ').append(query.unit() == null ? "" : query.unit());
        if (!result.rows().isEmpty()) {
            sb.append("（按").append(displayDimension(parsed.dimension())).append("：");
            for (int i = 0; i < result.rows().size(); i++) {
                MetricResult.RegionRow row = result.rows().get(i);
                if (i > 0) {
                    sb.append('、');
                }
                sb.append(row.region()).append(' ')
                        .append(row.amount().setScale(2, java.math.RoundingMode.HALF_UP).toPlainString());
            }
            sb.append('）');
        }
        sb.append("。指标口径 ").append(metricDefinition(query));
        sb.append("；发布时间 ").append(result.publishedAt() == null ? "未知" : result.publishedAt());
        sb.append("；发布批次 ").append(result.publicationId());
        sb.append("；质量快照 ").append(result.qualitySnapshotId()).append('。');
        if (result.truncated()) {
            sb.append("注意：上游结果已截断，以上仅基于返回范围内的数据汇总，完整口径请查看发布证据。");
        }
        sb.append(' ').append(evidenceUrl);
        return sb.toString();
    }

    private String metricDefinition(RegisteredQuery query) {
        if (query.description() == null || query.description().isBlank()) {
            return query.metricName() + "/" + query.metricCode();
        }
        return query.description();
    }

    private String displayDimension(String dimension) {
        return "pr2_region".equals(dimension) ? "地区" : "地区";
    }

    private String bizDateChinese(java.time.LocalDate date) {
        return date.getYear() + "年" + date.getMonthValue() + "月" + date.getDayOfMonth() + "日";
    }

    public PageResult<ChatQaRecord> records(String userId, long current, long size) {
        Page<ChatQaRecord> page = recordMapper.selectPage(Page.of(current, size),
                new LambdaQueryWrapper<ChatQaRecord>()
                        .eq(ChatQaRecord::getUserId, userId)
                        .orderByDesc(ChatQaRecord::getCreateTime));
        return PageResult.of(current, size, page.getTotal(), page.getRecords());
    }
}
