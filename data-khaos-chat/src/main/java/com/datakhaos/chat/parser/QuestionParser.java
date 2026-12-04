package com.datakhaos.chat.parser;

import com.datakhaos.chat.dto.ParsedQuestion;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * 规则式问数解析器。
 *
 * <p>只负责把自然语言收敛成「已登记指标 + 业务日 + 维度」；不做同义词扩展之外的猜测：
 * 缺日期、缺年份、多日期、非法日期、未登记维度、未识别指标都会进入 issues，由服务层追问。</p>
 */
public final class QuestionParser {

    /** 指标问法 -> 指标编码（与 mart_metric.metric_code / 问数登记一致） */
    private static final String[][] METRIC_PHRASES = {
            {"订单成交额", "region_gmv"},
            {"成交额", "region_gmv"},
            {"gmv", "region_gmv"}
    };

    private static final Pattern CN_DATE =
            Pattern.compile("(\\d{4})\\s*年\\s*(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*[日号]?");
    private static final Pattern ISO_DATE =
            Pattern.compile("(\\d{4})\\s*[-/.]\\s*(\\d{1,2})\\s*[-/.]\\s*(\\d{1,2})");
    // 只匹配「X月X日」，且前面不能是数字（避免截取长数字的一部分）
    private static final Pattern NO_YEAR_DATE =
            Pattern.compile("(?<!\\d)(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*[日号]");

    private static final List<String[]> DIMENSION_PHRASES = List.of(
            new String[]{"按地区", "pr2_region"},
            new String[]{"分地区", "pr2_region"},
            new String[]{"各地区", "pr2_region"},
            new String[]{"地区", "pr2_region"},
            new String[]{"按类别", "UNSUPPORTED"},
            new String[]{"分类别", "UNSUPPORTED"},
            new String[]{"按品类", "UNSUPPORTED"},
            new String[]{"按渠道", "UNSUPPORTED"}
    );

    public ParsedQuestion parse(String question) {
        ParsedQuestion.Builder builder = ParsedQuestion.builder(question == null ? "" : question.trim());
        String text = questionText(question);
        matchMetric(builder, text);
        DateExtraction extraction = extractDates(text);
        builder.candidateDates(extraction.dates);
        if (extraction.missingYear) {
            builder.issue(ParsedQuestion.QuestionIssue.MISSING_YEAR);
        } else if (extraction.invalid) {
            builder.issue(ParsedQuestion.QuestionIssue.INVALID_DATE);
        } else if (extraction.dates.size() > 1) {
            builder.issue(ParsedQuestion.QuestionIssue.MULTIPLE_DATES);
        } else if (extraction.dates.size() == 1) {
            builder.date(extraction.dates.get(0));
        } else {
            builder.issue(ParsedQuestion.QuestionIssue.MISSING_DATE);
        }
        matchDimension(builder, text);
        return builder.build();
    }

    private String questionText(String question) {
        return question == null ? "" : question.toLowerCase(Locale.ROOT);
    }

    private void matchMetric(ParsedQuestion.Builder builder, String text) {
        for (String[] phrase : METRIC_PHRASES) {
            if (text.contains(phrase[0].toLowerCase(Locale.ROOT))) {
                builder.metric(phrase[1], phrase[0]);
                return;
            }
        }
        builder.issue(ParsedQuestion.QuestionIssue.UNKNOWN_METRIC);
    }

    private void matchDimension(ParsedQuestion.Builder builder, String text) {
        for (String[] phrase : DIMENSION_PHRASES) {
            if (text.contains(phrase[0])) {
                if ("UNSUPPORTED".equals(phrase[1])) {
                    builder.issue(ParsedQuestion.QuestionIssue.UNSUPPORTED_DIMENSION);
                } else {
                    builder.dimension(phrase[1]);
                }
                return;
            }
        }
    }

    /**
     * 抽取业务日。带年份的格式优先；只有「X月X日」时标记缺少年份（按当前年解析会掩盖歧义）。
     */
    private DateExtraction extractDates(String text) {
        Set<LocalDate> result = new LinkedHashSet<>();
        boolean invalid = false;

        Matcher m = CN_DATE.matcher(text);
        while (m.find()) {
            LocalDate d = toDate(parseInt(m.group(1)), parseInt(m.group(2)), parseInt(m.group(3)));
            if (d == null) {
                invalid = true;
            } else {
                result.add(d);
            }
        }
        if (!result.isEmpty() || invalid) {
            return new DateExtraction(new ArrayList<>(result), false, invalid);
        }

        m = ISO_DATE.matcher(text);
        while (m.find()) {
            LocalDate d = toDate(parseInt(m.group(1)), parseInt(m.group(2)), parseInt(m.group(3)));
            if (d == null) {
                invalid = true;
            } else {
                result.add(d);
            }
        }
        if (!result.isEmpty() || invalid) {
            return new DateExtraction(new ArrayList<>(result), false, invalid);
        }

        m = NO_YEAR_DATE.matcher(text);
        boolean missingYear = m.find();
        return new DateExtraction(List.of(), missingYear, false);
    }

    private LocalDate toDate(int year, int month, int day) {
        try {
            return LocalDate.of(year, month, day);
        } catch (Exception e) {
            return null;
        }
    }

    private record DateExtraction(List<LocalDate> dates, boolean missingYear, boolean invalid) {
    }

    private int parseInt(String s) {
        try {
            return Integer.parseInt(s.trim());
        } catch (NumberFormatException e) {
            return -1;
        }
    }
}
