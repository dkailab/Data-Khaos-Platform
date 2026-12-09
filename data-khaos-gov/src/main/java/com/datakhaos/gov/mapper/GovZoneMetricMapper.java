package com.datakhaos.gov.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.datakhaos.gov.entity.GovZoneMetric;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;

import java.util.List;

@Mapper
public interface GovZoneMetricMapper extends BaseMapper<GovZoneMetric> {

    @Select("SELECT * FROM gov_zone_metric WHERE metric_code = #{code} ORDER BY "
            + "FIELD(zone_code, 'CORE', 'SECRET', 'DEV'), id")
    List<GovZoneMetric> byCode(@Param("code") String code);
}
