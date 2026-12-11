package com.datakhaos.visual.entity;

import com.baomidou.mybatisplus.annotation.FieldFill;
import com.baomidou.mybatisplus.annotation.TableField;
import com.baomidou.mybatisplus.annotation.TableName;
import com.datakhaos.common.entity.BaseEntity;
import lombok.Data;
import lombok.EqualsAndHashCode;

import java.time.LocalDateTime;

/**
 * 仪表板组件表
 */
@Data
@EqualsAndHashCode(callSuper = true)
@TableName("visual_dashboard_item")
public class VisualDashboardItem extends BaseEntity {

    /** 仪表板ID */
    private String dashboardId;

    /** 分析板ID */
    private String boardId;

    /** 组件标题 */
    private String title;

    /** BAR / LINE / PIE / TABLE / NUMBER */
    private String chartType;

    /** 数据源ID */
    private String datasourceId;

    /** 查询SQL */
    private String querySql;

    /** 下钻明细SQL（可选，配置后点击图表用该SQL下钻） */
    private String drillSql;

    /** 组件配置（JSON） */
    private String config;

    /** X坐标 */
    private Integer posX;

    /** Y坐标 */
    private Integer posY;

    /** 宽度 */
    private Integer width;

    /** 高度 */
    private Integer height;

    /** 数据配置（JSON）：图表工作台保存的数据集聚合请求 */
    private String dataConfig;
    /** 样式配置（JSON） */
    private String styleConfig;
    /** 层级 */
    private Integer zIndex;
    /** 背景色 */
    private String bgColor;
    /** 圆角 */
    private Integer borderRadius;
    /** 边框宽度 */
    private Integer borderWidth;
    /** 边框颜色 */
    private String borderColor;
    /** 锁定 */
    private Integer locked;
    /** 显示 */
    private Integer visible;
    /** 多页面ID */
    private String pageId;

    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updateTime;
}
