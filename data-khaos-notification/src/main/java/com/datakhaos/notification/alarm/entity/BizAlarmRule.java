package com.datakhaos.notification.alarm.entity;

import com.baomidou.mybatisplus.annotation.TableField;
import com.baomidou.mybatisplus.annotation.TableName;
import com.baomidou.mybatisplus.annotation.FieldFill;
import com.datakhaos.common.entity.BaseEntity;
import lombok.Data;
import lombok.EqualsAndHashCode;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/**
 * 业务告警规则。
 */
@Data
@EqualsAndHashCode(callSuper = true)
@TableName("biz_alarm_rule")
public class BizAlarmRule extends BaseEntity {

    private String ruleCode;
    private String ruleName;

    /** LATENCY / ERROR_RATE / FRESHNESS */
    private String metricType;

    private Integer windowMinutes;
    private BigDecimal threshold;
    private Integer enabled;
    private Integer cooldownMinutes;
    private String description;

    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updateTime;
}
