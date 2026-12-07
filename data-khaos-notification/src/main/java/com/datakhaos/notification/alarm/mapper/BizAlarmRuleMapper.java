package com.datakhaos.notification.alarm.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.datakhaos.notification.alarm.entity.BizAlarmRule;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Select;

import java.util.List;

@Mapper
public interface BizAlarmRuleMapper extends BaseMapper<BizAlarmRule> {

    @Select("SELECT * FROM biz_alarm_rule WHERE enabled = 1 ORDER BY id")
    List<BizAlarmRule> enabledRules();
}
