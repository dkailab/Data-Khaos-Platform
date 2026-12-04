package com.datakhaos.chat.dto;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/**
 * 自然语言解析结果。
 *
 * <p>issues 取值：{@link QuestionIssue#MISSING_DATE}、{@link QuestionIssue#MISSING_YEAR}、
 * {@link QuestionIssue#MULTIPLE_DATES}、{@link QuestionIssue#INVALID_DATE}、
 * {@link QuestionIssue#UNSUPPORTED_DIMENSION}、{@link QuestionIssue#UNKNOWN_METRIC}。</p>
 */
public record ParsedQuestion(
        String rawQuestion,
        String metricCode,
        String metricPhrase,
        LocalDate bizDate,
        List<LocalDate> candidateDates,
        String dimension,
        List<QuestionIssue> issues) {

    public enum QuestionIssue {
        MISSING_DATE,
        MISSING_YEAR,
        MULTIPLE_DATES,
        INVALID_DATE,
        UNSUPPORTED_DIMENSION,
        UNKNOWN_METRIC
    }

    public boolean needClarify() {
        return issues != null && !issues.isEmpty();
    }

    public static Builder builder(String question) {
        return new Builder(question);
    }

    public static final class Builder {
        private final String rawQuestion;
        private String metricCode;
        private String metricPhrase;
        private LocalDate bizDate;
        private final List<LocalDate> candidateDates = new ArrayList<>();
        private String dimension;
        private final List<QuestionIssue> issues = new ArrayList<>();

        private Builder(String question) {
            this.rawQuestion = question;
        }

        public Builder metric(String code, String phrase) {
            this.metricCode = code;
            this.metricPhrase = phrase;
            return this;
        }

        public Builder date(LocalDate date) {
            this.bizDate = date;
            return this;
        }

        public Builder candidateDates(List<LocalDate> dates) {
            this.candidateDates.clear();
            this.candidateDates.addAll(dates);
            return this;
        }

        public Builder dimension(String dimension) {
            this.dimension = dimension;
            return this;
        }

        public Builder issue(QuestionIssue issue) {
            if (!issues.contains(issue)) {
                issues.add(issue);
            }
            return this;
        }

        public ParsedQuestion build() {
            return new ParsedQuestion(rawQuestion, metricCode, metricPhrase, bizDate,
                    List.copyOf(candidateDates), dimension, List.copyOf(issues));
        }
    }
}
