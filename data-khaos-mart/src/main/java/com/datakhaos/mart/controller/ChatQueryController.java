package com.datakhaos.mart.controller;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.datakhaos.common.model.R;
import com.datakhaos.mart.api.model.ChatQueryDto;
import com.datakhaos.mart.entity.MartChatQuery;
import com.datakhaos.mart.mapper.MartChatQueryMapper;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/**
 * 问数登记查询只读接口：BIChat 只允许调用这里登记的契约。
 */
@Tag(name = "问数登记")
@RestController
@RequestMapping("/api/mart/chat")
@RequiredArgsConstructor
public class ChatQueryController {

    private final MartChatQueryMapper mapper;

    @Operation(summary = "列出可用的问数口径")
    @GetMapping("/queries")
    public R<List<ChatQueryDto>> queries() {
        List<MartChatQuery> rows = mapper.selectList(new LambdaQueryWrapper<MartChatQuery>()
                .eq(MartChatQuery::getStatus, 1)
                .orderByAsc(MartChatQuery::getId));
        List<ChatQueryDto> result = rows.stream().map(entity -> {
            ChatQueryDto dto = new ChatQueryDto();
            dto.setId(entity.getId());
            dto.setMetricCode(entity.getMetricCode());
            dto.setMetricName(entity.getMetricName());
            dto.setQueryName(entity.getQueryName());
            dto.setContractPath(entity.getContractPath());
            dto.setDimensions(entity.getDimensions());
            dto.setDefaultDimension(entity.getDefaultDimension());
            dto.setUnit(entity.getUnit());
            dto.setStatus(entity.getStatus());
            dto.setDescription(entity.getDescription());
            return dto;
        }).toList();
        return R.ok(result);
    }
}
