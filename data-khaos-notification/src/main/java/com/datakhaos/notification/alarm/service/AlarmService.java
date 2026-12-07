package com.datakhaos.notification.alarm.service;

import com.baomidou.mybatisplus.core.toolkit.IdWorker;
import com.datakhaos.common.constant.CommonConstants;
import com.datakhaos.notification.alarm.entity.BizAlarmEvent;
import com.datakhaos.notification.alarm.entity.BizAlarmRule;
import com.datakhaos.notification.alarm.mapper.BizAlarmEventMapper;
import com.datakhaos.notification.alarm.mapper.BizAlarmRuleMapper;
import com.datakhaos.notification.service.NotificationService;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.Duration;
import java.time.LocalDateTime;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 常驻阈值告警：评估 -> 开/恢复事件 -> 站内通知（含定位与处置入口）。
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class AlarmService {

    private final BizAlarmRuleMapper ruleMapper;
    private final BizAlarmEventMapper eventMapper;
    private final AlarmMetrics metrics;
    private final NotificationService notifications;

    public List<BizAlarmRule> rules() {
        return ruleMapper.selectList(null);
    }

    public List<BizAlarmEvent> events(boolean openOnly, long current, long size) {
        if (current < 1 || size < 1 || size > 100) {
            size = Math.min(Math.max(size, 1), 100);
            current = Math.max(current, 1);
        }
        List<BizAlarmEvent> all = openOnly
                ? eventMapper.selectList(new com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper<BizAlarmEvent>()
                        .eq(BizAlarmEvent::getStatus, "OPEN").orderByDesc(BizAlarmEvent::getOpenedAt))
                : eventMapper.selectList(new com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper<BizAlarmEvent>()
                        .orderByDesc(BizAlarmEvent::getOpenedAt));
        int from = (int) Math.min((current - 1) * size, all.size());
        int to = (int) Math.min(from + size, all.size());
        return all.subList(from, to);
    }

    public BizAlarmEvent acknowledge(String alertId, String userId) {
        BizAlarmEvent event = eventMapper.selectById(alertId);
        if (event == null) {
            throw new com.datakhaos.common.exception.BusinessException(
                    com.datakhaos.common.model.ResultCode.NOT_FOUND, "告警不存在");
        }
        eventMapper.acknowledge(alertId, LocalDateTime.now(), userId);
        event.setAcknowledgedAt(LocalDateTime.now());
        event.setAcknowledgedBy(userId);
        return event;
    }

    /** 立即执行一轮规则评估（调度器与手工触发共用）。 */
    @Transactional
    public Map<String, Object> evaluateAll() {
        int opened = 0;
        int recovered = 0;
        for (BizAlarmRule rule : ruleMapper.enabledRules()) {
            AlarmMetrics.MetricSample sample = metrics.evaluate(rule);
            log.info("[alarm] 评估 rule={}, type={}, breached={}, actual={}, context={}",
                    rule.getRuleCode(), rule.getMetricType(), sample.breached(),
                    sample.actual(), sample.context());
            try {
                if (sample.breached()) {
                    if (open(rule, sample)) {
                        opened++;
                    }
                } else {
                    BizAlarmEvent open = eventMapper.findOpen(rule.getRuleCode());
                    if (open != null && close(open, sample)) {
                        recovered++;
                    }
                }
            } catch (RuntimeException e) {
                log.warn("[alarm] 规则评估失败 rule={}, error={}", rule.getRuleCode(), e.getMessage());
            }
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("opened", opened);
        result.put("recovered", recovered);
        result.put("evaluatedAt", LocalDateTime.now().toString());
        return result;
    }

    private boolean open(BizAlarmRule rule, AlarmMetrics.MetricSample sample) {
        BizAlarmEvent open = eventMapper.findOpen(rule.getRuleCode());
        if (open != null) {
            return false;
        }
        BizAlarmEvent lastRecovered = eventMapper.findLastRecovered(rule.getRuleCode());
        if (lastRecovered != null && lastRecovered.getRecoveredAt() != null) {
            long since = Duration.between(lastRecovered.getRecoveredAt(), LocalDateTime.now()).toMinutes();
            if (since < cooldown(rule)) {
                return false;
            }
        }
        BizAlarmEvent event = new BizAlarmEvent();
        event.setId(IdWorker.getIdStr());
        event.setRuleCode(rule.getRuleCode());
        event.setSeverity("ERROR_RATE".equals(rule.getMetricType()) ? "CRITICAL" : "WARN");
        event.setStatus("OPEN");
        event.setActualValue(sample.actual());
        event.setThreshold(rule.getThreshold());
        event.setContext(sample.context());
        event.setOpenedAt(LocalDateTime.now());
        eventMapper.insert(event);

        notifications.recordSiteMessage(CommonConstants.DEFAULT_ADMIN_ID,
                "业务告警 · " + rule.getRuleName(),
                sample.context() + "；阈值 " + rule.getThreshold().toPlainString()
                        + "。告警 ID " + event.getId()
                        + "，可在告警中心确认；恢复后会自动补发恢复通知。");
        return true;
    }

    private boolean close(BizAlarmEvent open, AlarmMetrics.MetricSample sample) {
        eventMapper.markRecovered(open.getId(), LocalDateTime.now());
        BizAlarmRule rule = ruleMapper.selectOne(new com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper<BizAlarmRule>()
                .eq(BizAlarmRule::getRuleCode, open.getRuleCode()));
        BigDecimal threshold = rule == null ? open.getThreshold() : rule.getThreshold();
        notifications.recordSiteMessage(CommonConstants.DEFAULT_ADMIN_ID,
                "业务恢复 · " + (rule == null ? open.getRuleCode() : rule.getRuleName()),
                "指标已回到阈值内（当前 " + (sample.actual() == null ? "-" : sample.actual().toPlainString())
                        + "，阈值 " + threshold.toPlainString() + "）。告警 ID " + open.getId());
        return true;
    }

    private int cooldown(BizAlarmRule rule) {
        Integer c = rule.getCooldownMinutes();
        return c == null || c <= 0 ? 15 : c;
    }
}
