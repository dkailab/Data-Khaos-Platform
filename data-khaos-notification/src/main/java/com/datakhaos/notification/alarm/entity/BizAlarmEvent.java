package com.datakhaos.notification.alarm.entity;

import com.baomidou.mybatisplus.annotation.TableName;
import com.datakhaos.common.entity.BaseEntity;
import lombok.Data;
import lombok.EqualsAndHashCode;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/**
 * 业务告警事件。
 */
@Data
@EqualsAndHashCode(callSuper = true)
@TableName("biz_alarm_event")
public class BizAlarmEvent extends BaseEntity {

    private String ruleCode;

    /** CRITICAL / WARN */
    private String severity;

    /** OPEN / RECOVERED */
    private String status;

    private BigDecimal actualValue;
    private BigDecimal threshold;
    private String context;

    private LocalDateTime openedAt;
    private LocalDateTime recoveredAt;
    private LocalDateTime acknowledgedAt;
    private String acknowledgedBy;
}
