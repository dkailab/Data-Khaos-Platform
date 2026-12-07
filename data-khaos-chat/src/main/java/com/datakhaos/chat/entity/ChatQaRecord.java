package com.datakhaos.chat.entity;

import com.baomidou.mybatisplus.annotation.TableName;
import com.datakhaos.common.entity.BaseEntity;
import lombok.Data;
import lombok.EqualsAndHashCode;

import java.math.BigDecimal;

/**
 * 问数留痕：把「谁、问了什么、解析成什么口径、命中哪个发布批次」串起来。
 */
@Data
@EqualsAndHashCode(callSuper = true)
@TableName("chat_qa_record")
public class ChatQaRecord extends BaseEntity {

    /** 问数请求 ID（可关联网关审计） */
    private String requestId;

    /** 提问用户 */
    private String userId;

    /** 原始问题 */
    private String question;

    /** OK / CLARIFY / NOT_REGISTERED / NO_DATA / NO_PERMISSION / UPSTREAM_ERROR */
    private String status;

    /** 解析出的指标编码 */
    private String metricCode;

    /** 业务日 */
    private String bizDate;

    /** 汇总金额（原始数值，不格式化） */
    private BigDecimal amount;

    /** PaaS 版本（与 requestId、业务日、发布证据构成可追溯链） */
    private String paasVersion;

    /** 命中发布批次 */
    private String publicationId;

    /** 质量快照 */
    private String qualitySnapshotId;

    /** 展示用回答 */
    private String answerText;

    /** 实际调用的契约路径 */
    private String contractPath;

    /** 上游业务码（失败时） */
    private Integer upstreamCode;

    /** 耗时(ms) */
    private Long costMs;

    /** 失败原因 */
    private String errorMessage;
}
