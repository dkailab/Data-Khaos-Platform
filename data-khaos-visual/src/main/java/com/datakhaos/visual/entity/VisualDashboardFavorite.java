package com.datakhaos.visual.entity;

import com.baomidou.mybatisplus.annotation.TableName;
import com.datakhaos.common.entity.BaseEntity;
import lombok.Data;
import lombok.EqualsAndHashCode;

/**
 * 看板收藏。
 */
@Data
@EqualsAndHashCode(callSuper = true)
@TableName("visual_dashboard_favorite")
public class VisualDashboardFavorite extends BaseEntity {
    private String dashboardId;
    private String userId;
}
