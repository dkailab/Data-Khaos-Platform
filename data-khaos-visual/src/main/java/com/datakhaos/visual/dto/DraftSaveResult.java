package com.datakhaos.visual.dto;

import com.datakhaos.visual.entity.VisualBoard;
import com.datakhaos.visual.entity.VisualDashboardItem;
import lombok.Data;

import java.io.Serializable;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 草稿批量保存结果：服务端落库后的分析板/组件（含真实 ID）与临时 ID → 真实 ID 映射。
 */
@Data
public class DraftSaveResult implements Serializable {

    private static final long serialVersionUID = 1L;

    private List<VisualBoard> boards;

    private List<VisualDashboardItem> items;

    private Map<String, String> boardIdMap = new LinkedHashMap<>();

    private Map<String, String> itemIdMap = new LinkedHashMap<>();
}