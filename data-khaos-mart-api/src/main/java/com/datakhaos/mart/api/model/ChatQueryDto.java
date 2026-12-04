package com.datakhaos.mart.api.model;

import lombok.Data;

import java.io.Serializable;

/**
 * 问数登记查询（只读）。
 *
 * <p>BIChat 只允许调用这里登记的契约路径；未登记的指标一律拒绝执行。</p>
 */
@Data
public class ChatQueryDto implements Serializable {

    private static final long serialVersionUID = 1L;

    /** 登记项 ID */
    private String id;

    /** 指标编码，与 mart_metric.metric_code 对应 */
    private String metricCode;

    /** 指标名称 */
    private String metricName;

    /** 问法名称（用于追问提示） */
    private String queryName;

    /** 已登记的只读契约路径（相对网关） */
    private String contractPath;

    /** 允许的维度（逗号分隔），如 pr2_region */
    private String dimensions;

    /** 默认维度 */
    private String defaultDimension;

    /** 金额单位 */
    private String unit;

    /** 契约状态：1 可用 */
    private Integer status;

    /** 口径说明 */
    private String description;
}
