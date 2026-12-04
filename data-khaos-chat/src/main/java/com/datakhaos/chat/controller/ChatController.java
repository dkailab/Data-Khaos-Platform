package com.datakhaos.chat.controller;

import com.datakhaos.chat.dto.ChatAnswer;
import com.datakhaos.chat.dto.ChatQueryRequest;
import com.datakhaos.chat.dto.RegisteredQuery;
import com.datakhaos.chat.entity.ChatQaRecord;
import com.datakhaos.chat.provider.MetricProviderException;
import com.datakhaos.chat.registry.ChatQueryRegistry;
import com.datakhaos.chat.service.ChatService;
import com.datakhaos.common.model.PageResult;
import com.datakhaos.common.model.R;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@Tag(name = "只读问数")
@RestController
@RequestMapping("/api/chat")
@RequiredArgsConstructor
public class ChatController {

    private final ChatService chatService;
    private final ChatQueryRegistry registry;

    @Operation(summary = "自然语言问数（只读，仅调用登记契约）")
    @PostMapping("/query")
    public R<ChatAnswer> query(@Valid @RequestBody ChatQueryRequest request, HttpServletRequest http) {
        String authorization = authorization(http);
        if (authorization == null) {
            return R.fail(401, "缺少登录令牌");
        }
        return R.ok(chatService.ask(request, userId(http), authorization));
    }

    @Operation(summary = "已登记的问数口径")
    @GetMapping("/queries")
    public R<List<RegisteredQuery>> queries(HttpServletRequest http) {
        String authorization = authorization(http);
        if (authorization == null) {
            return R.fail(401, "缺少登录令牌");
        }
        try {
            return R.ok(registry.list(authorization));
        } catch (MetricProviderException e) {
            return R.fail(e.getStatus().equals("UPSTREAM_ERROR") ? 5000 : 500, e.getMessage());
        }
    }

    @Operation(summary = "我的问数留痕")
    @GetMapping("/records")
    public R<PageResult<ChatQaRecord>> records(@RequestParam(defaultValue = "1") long current,
                                              @RequestParam(defaultValue = "20") long size,
                                              HttpServletRequest http) {
        String userId = userId(http);
        if (userId == null) {
            return R.fail(401, "缺少用户身份");
        }
        return R.ok(chatService.records(userId, current, size));
    }

    private String authorization(HttpServletRequest request) {
        String value = request.getHeader("Authorization");
        return value != null && value.startsWith("Bearer ") ? value : null;
    }

    private String userId(HttpServletRequest request) {
        String id = request.getHeader("X-User-Id");
        if (id == null || id.isBlank()) {
            id = request.getHeader("X-Username");
        }
        return id == null || id.isBlank() ? null : id;
    }
}
