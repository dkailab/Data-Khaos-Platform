package com.datakhaos.visual.dto;

import com.datakhaos.visual.entity.VisualBoard;
import com.datakhaos.visual.entity.VisualDashboardItem;
import lombok.Data;

import java.io.Serializable;
import java.util.ArrayList;
import java.util.List;

/**
 * 看板草稿批量保存请求：一次请求在同一个事务内保存看板元信息、全部分析板与组件，并删除被移除项。
 */
@Data
public class DraftSaveRequest implements Serializable {

    private static final long serialVersionUID = 1L;

    private String name;

    private String description;

    private String layout;

    private Integer refreshInterval;

    private String projectId;

    private List<VisualBoard> boards = new ArrayList<>();

    private List<VisualDashboardItem> items = new ArrayList<>();

    private List<String> removedBoardIds = new ArrayList<>();

    private List<String> removedItemIds = new ArrayList<>();
}