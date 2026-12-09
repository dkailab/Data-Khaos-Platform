package com.datakhaos.gov.entity;

import com.baomidou.mybatisplus.annotation.TableField;
import com.baomidou.mybatisplus.annotation.TableName;
import com.baomidou.mybatisplus.annotation.FieldFill;
import com.datakhaos.common.entity.BaseEntity;
import lombok.Data;
import lombok.EqualsAndHashCode;

import java.time.LocalDateTime;

/** 跨域共享授权：项目对指标的访问，apply_id 回查共享池申请来源。 */
@Data
@EqualsAndHashCode(callSuper = true)
@TableName("gov_shared_access")
public class GovSharedAccess extends BaseEntity {

    private String metricCode;
    private String projectGroupId;
    private String applicantId;
    private String zoneCode;
    private String permission;

    /** ACTIVE / REVOKED */
    private String status;

    /** app_apply.id */
    private String applyId;

    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updateTime;
}
