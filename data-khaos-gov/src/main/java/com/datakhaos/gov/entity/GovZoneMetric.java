package com.datakhaos.gov.entity;

import com.baomidou.mybatisplus.annotation.TableField;
import com.baomidou.mybatisplus.annotation.TableName;
import com.baomidou.mybatisplus.annotation.FieldFill;
import com.datakhaos.common.entity.BaseEntity;
import lombok.Data;
import lombok.EqualsAndHashCode;

import java.time.LocalDateTime;

/** 分区指标注册：同一编码在不同区独立管理名称、口径与默认权限。 */
@Data
@EqualsAndHashCode(callSuper = true)
@TableName("gov_zone_metric")
public class GovZoneMetric extends BaseEntity {

    public static final String ZONE_CORE = "CORE";
    public static final String ZONE_SECRET = "SECRET";
    public static final String ZONE_DEV = "DEV";

    private String zoneCode;
    private String metricCode;
    private String metricName;
    private String definition;
    private String defaultPermission;

    /** PUBLISHED / DRAFT（DRAFT 为未发布口径） */
    private String status;

    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updateTime;
}
