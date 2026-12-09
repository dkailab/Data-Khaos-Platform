package com.datakhaos.workflow.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.datakhaos.workflow.entity.FlinkDeployment;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Param;

@Mapper
public interface FlinkDeploymentMapper extends BaseMapper<FlinkDeployment> {

    @Select("""
            <script>
            SELECT d.asset_id AS assetId, d.state AS state, d.engine_job_id AS engineJobId
            FROM flink_deployment d
            JOIN (SELECT asset_id, MAX(id) AS id FROM flink_deployment GROUP BY asset_id) latest
              ON latest.id = d.id
            WHERE d.asset_id IN
            <foreach collection="ids" item="id" open="(" separator="," close=")">#{id}</foreach>
            </script>
            """)
    java.util.List<FlinkDeployment> recentStates(@Param("ids") java.util.Collection<String> ids);
}
