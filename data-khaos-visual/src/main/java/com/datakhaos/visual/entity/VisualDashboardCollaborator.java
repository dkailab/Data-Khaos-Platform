package com.datakhaos.visual.entity;

import com.baomidou.mybatisplus.annotation.TableName;
import com.datakhaos.common.entity.BaseEntity;
import lombok.Data;
import lombok.EqualsAndHashCode;

/** 看板协作成员（EDITOR 可编辑 / VIEWER 只读）。 */
@Data
@EqualsAndHashCode(callSuper = true)
@TableName("visual_dashboard_collaborator")
public class VisualDashboardCollaborator extends BaseEntity {
    private String dashboardId;
    private String userId;
    private String username;
    private String role;
}
