package com.datakhaos.mart.entity;

import com.baomidou.mybatisplus.annotation.TableField;
import com.baomidou.mybatisplus.annotation.TableName;
import com.baomidou.mybatisplus.annotation.FieldFill;
import com.datakhaos.common.entity.BaseEntity;
import lombok.Data;
import lombok.EqualsAndHashCode;

import java.time.LocalDateTime;

/**
 * 问数登记查询（只读白名单）。
 */
@Data
@EqualsAndHashCode(callSuper = true)
@TableName("mart_chat_query")
public class MartChatQuery extends BaseEntity {

    private String metricCode;
    private String metricName;
    private String queryName;
    private String contractPath;
    private String dimensions;
    private String defaultDimension;
    private String unit;
    private Integer status;
    private String description;

    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updateTime;
}
