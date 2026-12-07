package com.datakhaos.notification.alarm.controller;

import com.datakhaos.common.model.R;
import com.datakhaos.notification.alarm.entity.BizAlarmEvent;
import com.datakhaos.notification.alarm.entity.BizAlarmRule;
import com.datakhaos.notification.alarm.service.AlarmService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.Map;

@Tag(name = "业务告警")
@RestController
@RequestMapping("/api/alarm")
@RequiredArgsConstructor
public class AlarmController {

    private final AlarmService alarms;

    @Operation(summary = "告警规则")
    @GetMapping("/rules")
    public R<List<BizAlarmRule>> rules() {
        return R.ok(alarms.rules());
    }

    @Operation(summary = "告警事件")
    @GetMapping("/events")
    public R<List<BizAlarmEvent>> events(@RequestParam(defaultValue = "false") boolean openOnly,
                                         @RequestParam(defaultValue = "1") long current,
                                         @RequestParam(defaultValue = "20") long size) {
        return R.ok(alarms.events(openOnly, current, size));
    }

    @Operation(summary = "立即执行一轮评估（调度器同款）")
    @PostMapping("/evaluate")
    public R<Map<String, Object>> evaluate() {
        return R.ok(alarms.evaluateAll());
    }

    @Operation(summary = "确认告警")
    @PostMapping("/events/{id}/ack")
    public R<BizAlarmEvent> ack(@PathVariable String id, HttpServletRequest request) {
        String userId = request.getHeader("X-User-Id");
        return R.ok(alarms.acknowledge(id, userId == null || userId.isBlank() ? "unknown" : userId));
    }
}
