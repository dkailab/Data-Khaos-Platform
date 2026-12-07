package com.datakhaos.notification.alarm.service;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/**
 * 业务告警常驻评估：每 60s 执行一轮，指标回到阈值内自动恢复并补发通知。
 */
@Slf4j
@Component
@RequiredArgsConstructor
@ConditionalOnProperty(name = "data-khaos.alarm.enabled", havingValue = "true", matchIfMissing = true)
class AlarmScheduler {

    private final AlarmService alarms;

    @Scheduled(fixedDelay = 60_000, initialDelay = 20_000)
    void evaluate() {
        try {
            alarms.evaluateAll();
        } catch (RuntimeException e) {
            log.warn("[alarm] 定时评估失败: {}", e.getMessage());
        }
    }
}
