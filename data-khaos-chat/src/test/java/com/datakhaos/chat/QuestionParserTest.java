package com.datakhaos.chat;

import com.datakhaos.chat.dto.ParsedQuestion;
import com.datakhaos.chat.parser.QuestionParser;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class QuestionParserTest {

    private final QuestionParser parser = new QuestionParser();

    @Test
    void canonicalQuestionWithChineseDate() {
        ParsedQuestion q = parser.parse("2026年11月18日订单成交额是多少，按地区展示");
        assertEquals("region_gmv", q.metricCode());
        assertEquals(LocalDate.of(2026, 11, 18), q.bizDate());
        assertEquals("pr2_region", q.dimension());
        assertFalse(q.needClarify());
    }

    @Test
    void isoDateAndGmvAlias() {
        ParsedQuestion q = parser.parse("查一下 2026-11-17 的 GMV，分地区");
        assertEquals(LocalDate.of(2026, 11, 17), q.bizDate());
        assertEquals("region_gmv", q.metricCode());
        assertEquals("pr2_region", q.dimension());
    }

    @Test
    void missingDateNeedsClarify() {
        ParsedQuestion q = parser.parse("订单成交额是多少？");
        assertTrue(q.needClarify());
        assertTrue(q.issues().contains(ParsedQuestion.QuestionIssue.MISSING_DATE));
        assertEquals("region_gmv", q.metricCode());
    }

    @Test
    void dateWithoutYearNeedsClarify() {
        ParsedQuestion q = parser.parse("11月18日的订单成交额");
        assertTrue(q.issues().contains(ParsedQuestion.QuestionIssue.MISSING_YEAR));
    }

    @Test
    void multipleDatesNeedClarify() {
        ParsedQuestion q = parser.parse("对比 2026-11-17 和 2026-11-18 的订单成交额");
        assertTrue(q.issues().contains(ParsedQuestion.QuestionIssue.MULTIPLE_DATES));
        assertEquals(2, q.candidateDates().size());
    }

    @Test
    void invalidDateNeedsClarify() {
        ParsedQuestion q = parser.parse("2026-02-30 的订单成交额");
        assertTrue(q.issues().contains(ParsedQuestion.QuestionIssue.INVALID_DATE));
    }

    @Test
    void unsupportedDimensionNeedsClarify() {
        ParsedQuestion q = parser.parse("2026年11月18日订单成交额，按类别看");
        assertTrue(q.issues().contains(ParsedQuestion.QuestionIssue.UNSUPPORTED_DIMENSION));
    }

    @Test
    void unknownMetricNeedsClarify() {
        ParsedQuestion q = parser.parse("2026年11月18日订单量是多少");
        assertTrue(q.issues().contains(ParsedQuestion.QuestionIssue.UNKNOWN_METRIC));
    }
}
