package com.datakhaos.chat.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/**
 * 问数请求。
 */
public record ChatQueryRequest(
        @NotBlank(message = "问题不能为空")
        @Size(max = 500, message = "问题最长 500 字")
        String question,

        /** 可选：指定项目范围（当前用于审计，不参与契约路由） */
        String projectId) {
}
