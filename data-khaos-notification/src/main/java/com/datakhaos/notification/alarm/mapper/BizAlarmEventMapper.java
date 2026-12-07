package com.datakhaos.notification.alarm.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.datakhaos.notification.alarm.entity.BizAlarmEvent;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.time.LocalDateTime;

@Mapper
public interface BizAlarmEventMapper extends BaseMapper<BizAlarmEvent> {

    @Select("SELECT * FROM biz_alarm_event WHERE rule_code = #{ruleCode} AND status = 'OPEN' "
            + "ORDER BY opened_at DESC LIMIT 1")
    BizAlarmEvent findOpen(@Param("ruleCode") String ruleCode);

    @Select("SELECT * FROM biz_alarm_event WHERE rule_code = #{ruleCode} AND status = 'RECOVERED' "
            + "ORDER BY recovered_at DESC LIMIT 1")
    BizAlarmEvent findLastRecovered(@Param("ruleCode") String ruleCode);

    @Update("UPDATE biz_alarm_event SET status = 'RECOVERED', recovered_at = #{recoveredAt} "
            + "WHERE id = #{id} AND status = 'OPEN'")
    int markRecovered(@Param("id") String id, @Param("recoveredAt") LocalDateTime recoveredAt);

    @Update("UPDATE biz_alarm_event SET acknowledged_at = #{ackAt}, acknowledged_by = #{ackBy} "
            + "WHERE id = #{id}")
    int acknowledge(@Param("id") String id, @Param("ackAt") LocalDateTime ackAt, @Param("ackBy") String ackBy);
}
