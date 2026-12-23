package com.datakhaos.visual.dto;

import com.datakhaos.visual.entity.VisualBoard;
import com.datakhaos.visual.entity.VisualDashboard;
import com.datakhaos.visual.entity.VisualDashboardItem;
import com.datakhaos.visual.entity.VisualDashboardPage;
import lombok.Data;

import java.io.Serializable;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

/**
 * 看板查看态数据：查看端只读最新发布快照（或指定历史版本/草稿预览）。
 */
@Data
public class DashboardViewDto implements Serializable {

    private static final long serialVersionUID = 1L;

    /** PUBLISHED: 最新发布快照 / VERSION: 指定历史版本 / DRAFT: 草稿预览 / LEGACY: 无快照的存量已上线 / UNPUBLISHED: 尚未发布 */
    private String viewMode;

    private VisualDashboard dashboard;

    private List<VisualBoard> boards = new ArrayList<>();

    private List<VisualDashboardPage> pages = new ArrayList<>();

    private List<VisualDashboardItem> items = new ArrayList<>();

    /** 当前快照版本号 */
    private Integer publishedVersion;

    /** 当前快照发布时间 */
    private LocalDateTime publishedAt;

    /** 当前快照发布说明 */
    private String publishNote;

    /** 最新发布版本是否高于当前展示版本（草稿预览/历史版本查看时提示用） */
    private Integer latestVersion;

    /** 是否为分享链接只读访问 */
    private Boolean shared;
}