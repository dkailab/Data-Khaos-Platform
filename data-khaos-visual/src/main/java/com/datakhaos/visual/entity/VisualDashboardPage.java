package com.datakhaos.visual.entity;

import com.baomidou.mybatisplus.annotation.TableField;
import com.baomidou.mybatisplus.annotation.TableName;
import com.baomidou.mybatisplus.annotation.FieldFill;
import com.datakhaos.common.entity.BaseEntity;
import lombok.Data;
import lombok.EqualsAndHashCode;

import java.time.LocalDateTime;

/** 看板多标签页（默认至少保留一页）。 */
@Data
@EqualsAndHashCode(callSuper = true)
@TableName("visual_dashboard_page")
public class VisualDashboardPage extends BaseEntity {
    private String dashboardId;
    private String pageName;
    private String pageCode;
    private Integer sortOrder;
    private Integer canvasWidth;
    private Integer canvasHeight;
    private String canvasBg;
    private Integer status;

    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updateTime;
}
