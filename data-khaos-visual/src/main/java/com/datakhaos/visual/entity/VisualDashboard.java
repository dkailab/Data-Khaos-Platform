package com.datakhaos.visual.entity;

import com.baomidou.mybatisplus.annotation.FieldFill;
import com.baomidou.mybatisplus.annotation.TableField;
import com.baomidou.mybatisplus.annotation.TableName;
import com.datakhaos.common.entity.BaseEntity;
import lombok.Data;
import lombok.EqualsAndHashCode;

import java.time.LocalDateTime;

/**
 * 仪表板表
 */
@Data
@EqualsAndHashCode(callSuper = true)
@TableName("visual_dashboard")
public class VisualDashboard extends BaseEntity {

    /** 仪表板名称 */
    private String name;

    /** 描述 */
    private String description;

    /** 布局配置（JSON） */
    private String layout;

    /** 刷新间隔（秒） */
    private Integer refreshInterval;

    /** 状态 0:停用 1:草稿 2:已上线 */
    /** 所属项目组ID（BI-03 迁移新增） */
    private String projectId;

    // ===== 列表展示用的瞬时字段 =====
    @com.baomidou.mybatisplus.annotation.TableField(exist = false)
    private String adminName;
    @com.baomidou.mybatisplus.annotation.TableField(exist = false)
    private String createByName;
    @com.baomidou.mybatisplus.annotation.TableField(exist = false)
    private String projectName;
    @com.baomidou.mybatisplus.annotation.TableField(exist = false)
    private String lastEditor;
    @com.baomidou.mybatisplus.annotation.TableField(exist = false)
    private java.util.List<String> collaborators;
    @com.baomidou.mybatisplus.annotation.TableField(exist = false)
    private Integer collaboratorCount;
    /** 看板引用的数据集名称（列表展示用瞬时字段） */
    @com.baomidou.mybatisplus.annotation.TableField(exist = false)
    private java.util.List<String> datasets;
    /** 当前用户是否可编辑（瞬时字段） */
    @com.baomidou.mybatisplus.annotation.TableField(exist = false)
    private Boolean canEdit;
    /** 当前用户是否可管理（删除/发布/协作/分享，瞬时字段） */
    @com.baomidou.mybatisplus.annotation.TableField(exist = false)
    private Boolean canManage;
    private Integer status;

    /** 当前版本号 */
    private Integer version;

    /** 是否删除到回收站 0:正常 1:已删除 */
    private Integer deleted;

    /** 创建人 */
    private String createBy;

    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updateTime;
}
